import Foundation

/// Asks macOS which iPhones and iPads are plugged in, and asks each one who it is.
/// This part of macOS is always there, with or without Xcode.
nonisolated enum Muxer {
    struct Device: Equatable, Sendable {
        /// Changes each time the device is plugged in.
        let connection: Int
        let udid: String
        var isTrusted = false
        var name: String?
        var family: String?
        var product: String?
        var version: String?
        var chip = 0, board = 0
        var uniqueChip: UInt64 = 0
    }

    struct Problem: Error {}

    /// Only devices on a cable.
    static func devices() throws -> [Device] {
        let list = try Socket().ask(["MessageType": "ListDevices"])["DeviceList"] as? [[String: Any]] ?? []
        return devices(in: list).map { device in
            var device = device
            device.isTrusted = (try? Socket().ask(["MessageType": "ReadPairRecord", "PairRecordID": device.udid]))?["PairRecordData"] != nil
            if let facts = try? facts(about: device) { device.read(facts) }
            return device
        }
    }

    static func devices(in list: [[String: Any]]) -> [Device] {
        list.compactMap { entry in
            guard let properties = entry["Properties"] as? [String: Any], properties["ConnectionType"] as? String == "USB",
                  let id = entry["DeviceID"] as? Int, let udid = properties["SerialNumber"] as? String else { return nil }
            return Device(connection: id, udid: udid)
        }
    }

    private static func facts(about device: Device) throws -> [String: Any] {
        let socket = try Socket()
        let lockdown = 62078
        let answer = try socket.ask(["MessageType": "Connect", "DeviceID": device.connection,
                                     "PortNumber": Int(UInt16(lockdown).bigEndian)])
        guard answer["Number"] as? Int == 0 else { throw Problem() }
        return try socket.askDevice(["Request": "GetValue", "Label": "PinDrop"])["Value"] as? [String: Any] ?? [:]
    }

    private final class Socket {
        private let handle: Int32

        init() throws {
            handle = socket(AF_UNIX, SOCK_STREAM, 0)
            guard handle >= 0 else { throw Problem() }
            var limit = timeval(tv_sec: 4, tv_usec: 0), on: Int32 = 1
            setsockopt(handle, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(handle, SOL_SOCKET, SO_SNDTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(handle, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: "/var/run/usbmuxd".utf8) }
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(handle, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            guard result == 0 else { close(handle); throw Problem() }
        }

        deinit { close(handle) }

        func ask(_ question: [String: Any]) throws -> [String: Any] {
            var question = question
            question["ProgName"] = "PinDrop"
            question["ClientVersionString"] = "PinDrop"
            question["kLibUSBMuxVersion"] = 3
            let body = try PropertyListSerialization.data(fromPropertyList: question, format: .xml, options: 0)
            // Length, version, "this is a property list", and a tag.
            let header = [UInt32(body.count + 16), 1, 8, 1].map(\.littleEndian)
            try send(header.withUnsafeBytes { Data($0) } + body)
            let length = try receive(16).withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
            return try decode(length < 16 ? 0 : Int(length) - 16)
        }

        func askDevice(_ question: [String: Any]) throws -> [String: Any] {
            let body = try PropertyListSerialization.data(fromPropertyList: question, format: .xml, options: 0)
            try send(withUnsafeBytes(of: UInt32(body.count).bigEndian) { Data($0) } + body)
            return try decode(Int(receive(4).withUnsafeBytes { UInt32(bigEndian: $0.loadUnaligned(as: UInt32.self)) }))
        }

        private func decode(_ length: Int) throws -> [String: Any] {
            guard length > 0, length < 4_000_000,
                  let answer = try PropertyListSerialization.propertyList(from: receive(length), format: nil) as? [String: Any] else { throw Problem() }
            return answer
        }

        private func send(_ data: Data) throws {
            var sent = 0
            while sent < data.count {
                let n = data.withUnsafeBytes { write(handle, $0.baseAddress! + sent, data.count - sent) }
                guard n > 0 else { throw Problem() }
                sent += n
            }
        }

        private func receive(_ count: Int) throws -> Data {
            var data = Data(count: count), got = 0
            while got < count {
                let n = data.withUnsafeMutableBytes { read(handle, $0.baseAddress! + got, count - got) }
                guard n > 0 else { throw Problem() }
                got += n
            }
            return data
        }
    }
}

nonisolated extension Muxer.Device {
    mutating func read(_ facts: [String: Any]) {
        name = facts["DeviceName"] as? String
        family = facts["DeviceClass"] as? String
        product = facts["ProductType"] as? String
        version = facts["ProductVersion"] as? String
        chip = facts["ChipID"] as? Int ?? 0
        board = facts["BoardId"] as? Int ?? 0
        uniqueChip = (facts["UniqueChipID"] as? NSNumber)?.uint64Value ?? 0
    }

    /// The way in that PinDrop uses came with iOS 17.4.
    var isNewEnough: Bool { (version ?? "").compare("17.4", options: .numeric) != .orderedAscending }
}
