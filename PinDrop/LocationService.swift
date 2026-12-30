import CoreLocation

/// Changes where the iPhone thinks it is. Success means the phone accepted the command: apps on it
/// can take a moment to catch up, and the Mac cannot check what they show.
nonisolated struct LocationService: Sendable {
    private let runner = RouteRunner()

    func set(_ coordinate: CLLocationCoordinate2D, on phone: Phone) async throws(Devicectl.Failure) {
        if phone.link == .direct {
            await runner.stop()
            _ = try await Devicectl.run(["set", phone.id, String(coordinate.latitude), String(coordinate.longitude)], timeout: 45, with: .helper)
            return
        }
        _ = try await Devicectl.run(Self.setArguments(coordinate, phoneID: phone.id), timeout: 45)
    }

    func reset(_ phone: Phone) async throws(Devicectl.Failure) {
        if phone.link == .direct {
            await runner.stop()
            _ = try await Devicectl.run(["clear", phone.id], timeout: 45, with: .helper)
            return
        }
        _ = try await Devicectl.run(["device", "simulate", "location", "clear", "--device", phone.id], timeout: 45)
    }

    /// Returns once the iPhone has set off. With Xcode's tool it keeps going on its own.
    func follow(_ plan: RoutePlan, on phone: Phone) async throws(Devicectl.Failure) {
        let file = FileManager.default.temporaryDirectory.appending(path: "pindrop-route-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        do { try plan.file.write(to: file) } catch { throw .refused("The route couldn't be written to this Mac's disk.") }
        if phone.link == .direct { return try await runner.start(file, on: phone.id) }
        _ = try await Devicectl.run(["device", "simulate", "location", "route", "--device", phone.id,
                                     "--route-file", file.path(percentEncoded: false)], timeout: 45)
    }

    /// Returns false if the route broke off, which only PinDrop's own way can notice.
    func finishRoute(on phone: Phone) async -> Bool { phone.link == .direct ? await runner.finish() : true }

    static func setArguments(_ c: CLLocationCoordinate2D, phoneID: String) -> [String] {
        // The equals signs matter: with a space, devicectl reads a negative number as an option.
        ["device", "simulate", "location", "coordinate", "--device", phoneID,
         String(format: "--latitude=%.6f", c.latitude), String(format: "--longitude=%.6f", c.longitude)]
    }
}
