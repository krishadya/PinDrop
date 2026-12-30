import Foundation
import IDevice

/// Talks to Apple's own location program on the iPhone, part of the developer support file.
/// It keeps a place, or finishes a route, after the cable is unplugged.
nonisolated struct LocationProgram {
    static let service = "com.apple.coredevice.locationservice"
    private static let feature = "com.apple.coredevice.feature.simulatelocation"

    struct Problem: Error { let message: String }

    private let line: Line

    init(stream: OpaquePointer) throws {
        line = try Line(stream: stream)
    }

    func set(_ latitude: Double, _ longitude: Double) throws {
        try ask("setsimulatedlocation", Self.point(latitude, longitude))
    }

    func clear() throws { try ask("clearsimulatedlocation", .dictionary([:])) }

    func follow(_ route: RoutePlan.File) throws {
        try ask("startlocationsimulation", .dictionary([
            "pacing": .dictionary(["interval": .dictionary(["_0": .double(route.interval)])]),
            "speed": .double(route.speed),
            "waypoints": .array(Self.thinned(route.waypoints).map { Self.point($0.latitude, $0.longitude) }),
        ]))
    }

    /// Very long routes get fewer points, because the biggest messages don't always arrive.
    /// The iPhone moves in a straight line, at the same speed, from one point to the next.
    static func thinned<T>(_ points: [T], most: Int = 3000) -> [T] {
        guard points.count > most, let last = points.last else { return points }
        let step = (points.count + most - 3) / (most - 1)
        return stride(from: 0, to: points.count - 1, by: step).map { points[$0] } + [last]
    }

    private static func point(_ latitude: Double, _ longitude: Double) -> XPCValue {
        .dictionary(["latitude": .double(latitude), "longitude": .double(longitude)])
    }

    private func ask(_ action: String, _ input: XPCValue) throws {
        let answer = try line.ask(.dictionary([
            "CoreDevice.CoreDeviceDDIProtocolVersion": .int(2),
            "CoreDevice.action": .dictionary([:]),
            "CoreDevice.actionIdentifier": .string("com.apple.coredevice.action.\(action)"),
            "CoreDevice.coreDeviceVersion": .dictionary([
                "components": .array([629, 3].map { .uint($0) }),
                "originalComponentsCount": .int(2),
                "stringValue": .string("629.3"),
            ]),
            "CoreDevice.deviceIdentifier": .string(UUID().uuidString),
            "CoreDevice.featureIdentifier": .string(Self.feature),
            "CoreDevice.input": input,
            "CoreDevice.invocationIdentifier": .string(UUID().uuidString),
        ]))
        guard case .dictionary(let fields) = answer, fields["CoreDevice.error"] == nil, fields["CoreDevice.output"] != nil else {
            throw Problem(message: "\(answer)")
        }
    }

    // MARK: Messages

    enum XPCValue: Equatable {
        case null, bool(Bool), int(Int64), uint(UInt64), double(Double), string(String), data(Data), other
        case array([XPCValue]), dictionary([String: XPCValue])

        var encoded: Data {
            var out = Data()
            func tag(_ type: UInt32) { out.append(little: type) }
            func sized(_ content: Data) { out.append(little: UInt32(content.count)); out.append(content) }
            switch self {
            case .null, .other: tag(0x1000)
            case .bool(let v): tag(0x2000); out.append(contentsOf: [v ? 1 : 0, 0, 0, 0])
            case .int(let v): tag(0x3000); out.append(little: v)
            case .uint(let v): tag(0x4000); out.append(little: v)
            case .double(let v): tag(0x5000); out.append(little: v.bitPattern)
            case .data(let v): tag(0x8000); out.append(little: UInt32(v.count)); out.append(v.padded)
            case .string(let v):
                tag(0x9000)
                let text = Data(v.utf8) + [0]
                out.append(little: UInt32(text.count)); out.append(text.padded)
            case .array(let items):
                tag(0xe000)
                var content = Data(); content.append(little: UInt32(items.count))
                items.forEach { content.append($0.encoded) }
                sized(content)
            case .dictionary(let fields):
                tag(0xf000)
                var content = Data(); content.append(little: UInt32(fields.count))
                for (key, value) in fields.sorted(by: { $0.key < $1.key }) {
                    content.append((Data(key.utf8) + [0]).padded); content.append(value.encoded)
                }
                sized(content)
            }
            return out
        }

        init(from reader: inout Reader) throws {
            switch try reader.number(UInt32.self) {
            case 0x1000: self = .null
            case 0x2000: self = .bool(try reader.take(4).first == 1)
            case 0x3000: self = .int(try reader.number())
            case 0x4000: self = .uint(try reader.number())
            case 0x5000: self = .double(Double(bitPattern: try reader.number()))
            case 0x7000: _ = try reader.take(8); self = .other
            case 0x8000: self = .data(try reader.padded(Int(try reader.number(UInt32.self))))
            case 0x9000: self = .string(String(decoding: try reader.padded(Int(try reader.number(UInt32.self))).dropLast(), as: UTF8.self))
            case 0xa000: _ = try reader.take(16); self = .other
            case 0xe000:
                _ = try reader.take(4)
                let count = try reader.number(UInt32.self)
                var items: [XPCValue] = []
                for _ in 0..<count { items.append(try XPCValue(from: &reader)) }
                self = .array(items)
            case 0xf000:
                _ = try reader.take(4)
                let count = try reader.number(UInt32.self)
                var fields: [String: XPCValue] = [:]
                for _ in 0..<count { let key = try reader.key(); fields[key] = try XPCValue(from: &reader) }
                self = .dictionary(fields)
            default: throw Problem(message: "Unknown answer.")
            }
        }
    }

    struct Reader {
        private var rest: Data
        init(_ data: Data) { rest = data }

        mutating func take(_ count: Int) throws -> Data {
            guard count >= 0, rest.count >= count else { throw Problem(message: "The answer was cut off.") }
            defer { rest = rest.dropFirst(count) }
            return Data(rest.prefix(count))
        }

        mutating func number<T: FixedWidthInteger>(_: T.Type = T.self) throws -> T {
            try take(MemoryLayout<T>.size).reversed().reduce(0) { $0 << 8 | T(truncatingIfNeeded: $1) }
        }

        mutating func padded(_ count: Int) throws -> Data {
            let data = try take(count)
            _ = try take(min(rest.count, (4 - count % 4) % 4))
            return data
        }

        mutating func key() throws -> String {
            guard let end = rest.firstIndex(of: 0) else { throw Problem(message: "The answer was cut off.") }
            return String(decoding: try padded(end - rest.startIndex + 1).dropLast(), as: UTF8.self)
        }
    }

    static func message(_ flags: UInt32, id: UInt64, _ value: XPCValue?) -> Data {
        var body = Data()
        if let value { body.append(little: UInt32(0x4213_3742)); body.append(little: UInt32(5)); body.append(value.encoded) }
        var out = Data()
        out.append(little: UInt32(0x29b0_0b92)); out.append(little: flags)
        out.append(little: UInt64(body.count)); out.append(little: id); out.append(body)
        return out
    }

    // MARK: The connection, a small part of HTTP/2

    private final class Line {
        private let stream: OpaquePointer
        private var received = Data(), channels: [UInt32: Data] = [:]
        private var room = 65535, channelRoom = 65535

        init(stream: OpaquePointer) throws {
            // The library hands back a box around its connection, and only sends and receives with what is inside.
            // This fits the exact build the package pins, so check it again when changing versions.
            guard let inner = UnsafeRawPointer(stream).load(as: OpaquePointer?.self) else { throw Problem(message: "No connection.") }
            self.stream = inner
            var hello = Data("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n".utf8)
            hello.append(Self.frame(4, 0, 0, Data([0, 3, 0, 0, 0, 100, 0, 4, 0, 0x10, 0, 0])))
            hello.append(Self.frame(8, 0, 0, Data([0, 0x0f, 0, 1])))
            hello.append(Self.frame(1, 4, 1))
            hello.append(Self.frame(0, 0, 1, LocationProgram.message(1, id: 1, .dictionary([:]))))
            hello.append(Self.frame(1, 4, 3))
            hello.append(Self.frame(0, 0, 3, LocationProgram.message(0x40_0001, id: 1, nil)))
            hello.append(Self.frame(0, 0, 1, LocationProgram.message(0x201, id: 1, nil)))
            try send(hello)
        }

        func ask(_ question: XPCValue) throws -> XPCValue {
            var rest = LocationProgram.message(0x1_0101, id: 1, question)
            room -= 200; channelRoom -= 200 // What the greeting used, rounded up.
            while !rest.isEmpty {
                let size = min(rest.count, 16384)
                while min(room, channelRoom) < size { try read() }
                try send(Self.frame(0, 0, 1, Data(rest.prefix(size))))
                room -= size; channelRoom -= size
                rest = Data(rest.dropFirst(size))
            }
            while true {
                for channel in channels.keys { if let answer = try next(on: channel) { return answer } }
                try read()
            }
        }

        /// The next message that says something. Greetings are empty.
        private func next(on channel: UInt32) throws -> XPCValue? {
            while let data = channels[channel], data.count >= 24 {
                var reader = Reader(data)
                guard try reader.number(UInt32.self) == 0x29b0_0b92 else { throw Problem(message: "Unknown answer.") }
                _ = try reader.take(4)
                let size = Int(clamping: try reader.number(UInt64.self))
                guard size < 1 << 24 else { throw Problem(message: "Unknown answer.") }
                guard data.count >= 24 + size else { return nil }
                channels[channel] = Data(data.dropFirst(24 + size))
                guard size > 8 else { continue }
                _ = try reader.take(16)
                let value = try XPCValue(from: &reader)
                if value != .dictionary([:]) { return value }
            }
            return nil
        }

        private func read() throws {
            while received.count < 9 || received.count < 9 + length {
                var buffer = [UInt8](repeating: 0, count: 4096), count = 0
                try Self.attempt(adapter_recv(stream, &buffer, &count, UInt(buffer.count)))
                guard count > 0 else { throw Problem(message: "The iPhone closed the connection.") }
                received.append(contentsOf: buffer.prefix(count))
            }
            let head = [UInt8](received.prefix(9)), body = Data(received.dropFirst(9).prefix(length))
            received = Data(received.dropFirst(9 + length))
            let channel = head[5...8].reduce(UInt32(0)) { $0 << 8 | UInt32($1) } & 0x7fff_ffff
            switch head[3] {
            case 0:
                channels[channel, default: Data()].append(body)
                guard !body.isEmpty else { return }
                let size = withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) }
                try send(Self.frame(8, 0, 0, size) + Self.frame(8, 0, channel, size))
            case 3, 7: throw Problem(message: "The iPhone closed the connection.")
            case 4 where head[4] & 1 == 0:
                for i in stride(from: 0, to: body.count - 5, by: 6) where body[i + 1] == 4 && body[i] == 0 {
                    channelRoom += Int(body[(i + 2)..<(i + 6)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }) - 65535
                }
                try send(Self.frame(4, 1, 0))
            case 8:
                let more = Int(body.reduce(UInt32(0)) { $0 << 8 | UInt32($1) })
                if channel == 0 { room += more } else if channel == 1 { channelRoom += more }
            default: break
            }
        }

        private var length: Int { received.prefix(3).reduce(0) { $0 << 8 | Int($1) } }

        private func send(_ data: Data) throws {
            // The library loses bigger pieces, and then the iPhone never answers.
            var rest = data[...]
            while !rest.isEmpty {
                try rest.prefix(1000).withUnsafeBytes { try Self.attempt(adapter_send(stream, $0.bindMemory(to: UInt8.self).baseAddress, UInt($0.count))) }
                rest = rest.dropFirst(1000)
            }
        }

        private static func frame(_ type: UInt8, _ flags: UInt8, _ channel: UInt32, _ body: Data = Data()) -> Data {
            var out = Data([UInt8(body.count >> 16 & 0xff), UInt8(body.count >> 8 & 0xff), UInt8(body.count & 0xff), type, flags])
            withUnsafeBytes(of: channel.bigEndian) { out.append(contentsOf: $0) }
            return out + body
        }

        private static func attempt(_ problem: UnsafeMutablePointer<IdeviceFfiError>?) throws {
            guard let problem else { return }
            defer { idevice_error_free(problem) }
            throw Problem(message: problem.pointee.message.map { String(cString: $0) } ?? "No connection.")
        }
    }
}

private extension Data {
    nonisolated mutating func append<T: FixedWidthInteger>(little value: T) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    nonisolated var padded: Data { self + Data(count: (4 - count % 4) % 4) }
}
