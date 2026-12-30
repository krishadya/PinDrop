import Foundation
import IDevice

/// The helper's side: does one thing to one iPhone through the idevice library, answers, and ends.
nonisolated enum IPhoneHelper {
    static let flag = "--iphone-helper"
    static let isMoving = "moving"

    struct Check: Codable, Equatable { let isDeveloperModeOn, hasSupportFile: Bool }

    /// False when the device needs PinDrop to lead it along the route.
    struct RouteAnswer: Codable { let goesAlone: Bool }

    static let noAnswer = "Your device didn't answer."
    /// Closed at the end, so the iPhone knows PinDrop is done.
    nonisolated(unsafe) private static var tunnels: [OpaquePointer] = []

    private struct Problem: Error { let message: String }

    static func run(_ arguments: [String]) {
        var arguments = arguments
        var output: String?
        if let i = arguments.firstIndex(of: "--json-output"), i + 1 < arguments.count {
            output = arguments[i + 1]
            arguments.removeSubrange(i...(i + 1))
        }
        if let i = arguments.firstIndex(of: "--timeout"), i + 1 < arguments.count { arguments.removeSubrange(i...(i + 1)) }
        func answer(_ data: Data) { if let output { try? data.write(to: URL(filePath: output)) } }
        func refuse(_ message: String) {
            // The same shape as devicectl's answers, so both are read the same way.
            let reply = ["error": ["userInfo": ["NSLocalizedDescription": ["string": message]]]]
            answer((try? JSONSerialization.data(withJSONObject: reply)) ?? Data())
        }
        onSilence = { refuse(noAnswer) }
        do {
            answer(try perform(arguments))
            hangUp()
            exit(0)
        } catch {
            refuse((error as? Problem)?.message ?? "PinDrop couldn't talk to your device.")
            hangUp()
            exit(1)
        }
    }

    nonisolated(unsafe) private static var onSilence: () -> Void = {}

    /// An iPhone normally answers within a second. The library itself would wait forever.
    private static func limitTime() {
        Thread.detachNewThread {
            Thread.sleep(forTimeInterval: 10)
            onSilence()
            exit(1)
        }
    }

    private static func hangUp() {
        for tunnel in tunnels { idevice_error_free(adapter_close(tunnel)) }
        tunnels = []
    }

    private static func perform(_ arguments: [String]) throws -> Data {
        guard arguments.count >= 2 else { throw Problem(message: "Missing arguments.") }
        let device = try Connection(udid: arguments[1])
        switch arguments[0] {
        case "check":
            return try JSONEncoder().encode(device.check())
        case "show-developer-mode":
            try device.showDeveloperMode()
        case "load" where arguments.count == 5:
            guard let chip = UInt64(arguments[4]) else { throw Problem(message: "Missing arguments.") }
            try device.load(URL(filePath: arguments[3]), asCryptex: arguments[2] == SupportFile.Kind.cryptex.rawValue, chip: chip)
        case "set" where arguments.count == 4:
            guard let latitude = Double(arguments[2]), let longitude = Double(arguments[3]) else { throw Problem(message: "Missing arguments.") }
            limitTime()
            if let program = try device.program() { try program.set(latitude, longitude) } else { try device.location().set(latitude, longitude) }
        case "clear":
            limitTime()
            if let program = try device.program() { try program.clear() } else { try device.location().clear() }
        case "route" where arguments.count == 3:
            limitTime()
            let route = try JSONDecoder().decode(RoutePlan.File.self, from: Data(contentsOf: URL(filePath: arguments[2])))
            let program = try device.program()
            try program?.follow(route)
            return try JSONEncoder().encode(RouteAnswer(goesAlone: program != nil))
        case "follow" where arguments.count == 3:
            try follow(Data(contentsOf: URL(filePath: arguments[2])), with: device.location())
        default:
            throw Problem(message: "Missing arguments.")
        }
        return Data("{}".utf8)
    }

    /// Moves the iPhone along the route until the end, or until PinDrop goes away.
    private static func follow(_ file: Data, with location: Location) throws {
        let route = try JSONDecoder().decode(RoutePlan.File.self, from: file)
        guard let first = route.waypoints.first else { throw Problem(message: "The route is empty.") }
        Thread.detachNewThread {
            // PinDrop holds the other end of this pipe, so it closes when PinDrop does.
            while let data = try? FileHandle.standardInput.read(upToCount: 64), !data.isEmpty {}
            exit(0)
        }
        try location.set(first.latitude, first.longitude)
        print(isMoving)
        fflush(stdout)
        let start = ContinuousClock.now
        var last = 0
        while last < route.waypoints.count - 1 {
            Thread.sleep(forTimeInterval: 0.1)
            let now = min(route.waypoints.count - 1, Int(start.duration(to: .now) / .seconds(route.interval)))
            guard now > last else { continue }
            last = now
            try location.set(route.waypoints[now].latitude, route.waypoints[now].longitude)
        }
    }

    // MARK: The library

    /// Every call answers with nothing, or with a problem that has to be freed.
    private static func attempt(_ problem: UnsafeMutablePointer<IdeviceFfiError>?) throws {
        guard let problem else { return }
        defer { idevice_error_free(problem) }
        throw Problem(message: explain(problem.pointee.message.map { String(cString: $0) } ?? ""))
    }

    static func explain(_ message: String) -> String {
        let text = message.lowercased()
        if text.contains("passwordprotected") || text.contains("password protected") || text.contains("locked") { return "Unlock your device, then try again." }
        if text.contains("invalidhostid") || text.contains("invalid host") || text.contains("not paired") || text.contains("pairing") { return notTrusted }
        if text.contains("developer mode") { return "Turn on Developer Mode, then try again." }
        return "Your device didn't accept the change. Unplug it, plug it back in, and try again."
    }

    static let notTrusted = "Your device doesn't trust this Mac yet."

    private static func make(_ call: (UnsafeMutablePointer<OpaquePointer?>) -> UnsafeMutablePointer<IdeviceFfiError>?) throws -> OpaquePointer {
        var made: OpaquePointer?
        try attempt(call(&made))
        guard let made else { throw Problem(message: explain("")) }
        return made
    }

    // The helper ends right after its one job, so its memory is left for macOS to clean up.
    private struct Connection {
        let provider: OpaquePointer

        init(udid: String) throws {
            guard let device = try? Muxer.devices().first(where: { $0.udid == udid }) else { throw Problem(message: "Your device isn't plugged in.") }
            guard device.isNewEnough else { throw Problem(message: "This needs iOS 17.4 or later. For older versions, install Xcode.") }
            let address = try make { idevice_usbmuxd_default_addr_new($0) }
            provider = try make { usbmuxd_provider_new(address, 1, udid, UInt32(device.connection), "PinDrop", $0) }
        }

        func check() throws -> Check {
            let mounter = try make { image_mounter_connect(provider, $0) }
            var isOn: Int32 = 0
            try attempt(image_mounter_query_developer_mode_status(mounter, &isOn))
            guard isOn == 1 else { return Check(isDeveloperModeOn: false, hasSupportFile: false) }
            var images: UnsafeMutablePointer<plist_t?>?
            var count = 0
            try attempt(image_mounter_copy_devices(mounter, &images, &count))
            if count > 0 { return Check(isDeveloperModeOn: true, hasSupportFile: true) }
            // Newer iPhones keep it somewhere else.
            let hasCryptex = (try? tunnel()).map { tunnel in
                var installed: UnsafeMutablePointer<InstalledCryptexC>?
                let problem = cryptexd_installed_ddi(tunnel.adapter, tunnel.handshake, &installed)
                idevice_error_free(problem)
                return problem == nil && installed != nil
            } ?? false
            return Check(isDeveloperModeOn: true, hasSupportFile: hasCryptex)
        }

        /// Settings hides the Developer Mode switch until a Mac asks for it.
        func showDeveloperMode() throws {
            let client = try make { amfi_connect(provider, $0) }
            try attempt(amfi_reveal_developer_mode_option_in_ui(client))
        }

        func load(_ folder: URL, asCryptex: Bool, chip: UInt64) throws {
            if asCryptex {
                let tunnel = try tunnel()
                let assets = try make { cryptex1_assets_load(folder.path(percentEncoded: false), $0) }
                try attempt(cryptexd_install_ddi(tunnel.adapter, tunnel.handshake, assets, nil))
                return
            }
            func file(_ name: String) throws -> [UInt8] { try [UInt8](Data(contentsOf: folder.appending(path: name))) }
            let image = try file("Image.dmg"), cache = try file("Image.dmg.trustcache"), manifest = try file("BuildManifest.plist")
            let mounter = try make { image_mounter_connect(provider, $0) }
            try attempt(image_mounter_mount_personalized(mounter, provider, image, image.count, cache, cache.count,
                                                         manifest, manifest.count, nil, chip))
        }

        func tunnel() throws -> (adapter: OpaquePointer, handshake: OpaquePointer) {
            let proxy = try make { core_device_proxy_connect(provider, $0) }
            var port: UInt16 = 0
            try attempt(core_device_proxy_get_server_rsd_port(proxy, &port))
            let adapter = try make { core_device_proxy_create_tcp_adapter(proxy, $0) }
            tunnels.append(adapter)
            let stream = try make { adapter_connect(adapter, port, $0) }
            return (adapter, try make { rsd_handshake_new(stream, $0) })
        }

        /// Nil when the device doesn't have Apple's location program.
        func program() throws -> LocationProgram? {
            let tunnel = try tunnel()
            var info: UnsafeMutablePointer<CRsdService>?
            let problem = rsd_get_service_info(tunnel.handshake, LocationProgram.service, &info)
            idevice_error_free(problem)
            guard problem == nil, let info else { return nil }
            defer { rsd_free_service(info) }
            return try LocationProgram(stream: make { adapter_connect(tunnel.adapter, info.pointee.port, $0) })
        }

        func location() throws -> Location {
            let tunnel = try tunnel()
            let server = try make { remote_server_connect_rsd(tunnel.adapter, tunnel.handshake, $0) }
            return Location(handle: try make { location_simulation_new(server, $0) })
        }
    }

    private struct Location {
        let handle: OpaquePointer
        func set(_ latitude: Double, _ longitude: Double) throws { try attempt(location_simulation_set(handle, latitude, longitude)) }
        func clear() throws { try attempt(location_simulation_clear(handle)) }
    }
}
