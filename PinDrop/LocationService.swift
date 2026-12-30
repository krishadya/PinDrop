import CoreLocation

/// Changes where the iPhone thinks it is. Success means the phone accepted the command: apps on it
/// can take a moment to catch up, and the Mac cannot check what they show.
nonisolated struct LocationService: Sendable {
    private let runner = RouteRunner()

    func set(_ coordinate: CLLocationCoordinate2D, on phone: Phone) async throws(Devicectl.Failure) {
        if phone.link == .direct {
            await runner.stop()
            _ = try await Self.ask(["set", phone.id, String(coordinate.latitude), String(coordinate.longitude)])
            return
        }
        _ = try await Devicectl.run(Self.setArguments(coordinate, phoneID: phone.id), timeout: 45)
    }

    func reset(_ phone: Phone) async throws(Devicectl.Failure) {
        if phone.link == .direct {
            await runner.stop()
            _ = try await Self.ask(["clear", phone.id])
            return
        }
        _ = try await Devicectl.run(["device", "simulate", "location", "clear", "--device", phone.id], timeout: 45)
    }

    /// Returns once the iPhone has set off. It keeps going on its own, unless PinDrop has to lead it.
    func follow(_ plan: RoutePlan, on phone: Phone) async throws(Devicectl.Failure) {
        let file = FileManager.default.temporaryDirectory.appending(path: "pindrop-route-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        do { try plan.file.write(to: file) } catch { throw .refused("The route couldn't be written to this Mac's disk.") }
        if phone.link == .direct {
            await runner.stop()
            let answer = try await Self.ask(["route", phone.id, file.path(percentEncoded: false)])
            if (try? JSONDecoder().decode(IPhoneHelper.RouteAnswer.self, from: answer))?.goesAlone ?? false { return }
            return try await runner.start(file, on: phone.id)
        }
        _ = try await Devicectl.run(["device", "simulate", "location", "route", "--device", phone.id,
                                     "--route-file", file.path(percentEncoded: false)], timeout: 45)
    }

    /// Returns false if the route broke off, which PinDrop only notices when it leads the iPhone itself.
    func finishRoute(on phone: Phone) async -> Bool { phone.link == .direct ? await runner.finish() : true }

    /// An iPhone sometimes stays silent, for example right after plugging it in, so this asks twice.
    private static func ask(_ arguments: [String]) async throws(Devicectl.Failure) -> Data {
        let silence = Devicectl.Failure.refused(IPhoneHelper.noAnswer)
        do { return try await Devicectl.run(arguments, timeout: 20, with: .helper) } catch where error == silence {}
        do { return try await Devicectl.run(arguments, timeout: 20, with: .helper) } catch { throw error == silence ? .timedOut : error }
    }

    static func setArguments(_ c: CLLocationCoordinate2D, phoneID: String) -> [String] {
        // The equals signs matter: with a space, devicectl reads a negative number as an option.
        ["device", "simulate", "location", "coordinate", "--device", phoneID,
         String(format: "--latitude=%.6f", c.latitude), String(format: "--longitude=%.6f", c.longitude)]
    }
}
