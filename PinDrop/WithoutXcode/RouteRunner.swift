import Foundation

/// For devices without Apple's location program. Keeps one helper running while the iPhone follows a route.
/// It only gets one spot at a time this way, so PinDrop has to stay open until it arrives.
actor RouteRunner {
    private var process: Process?
    private var end: Task<Bool, Never>?

    /// Returns once the iPhone has set off.
    func start(_ file: URL, on udid: String) async throws(Devicectl.Failure) {
        await stop()
        let process = Process(), output = Pipe(), input = Pipe()
        process.executableURL = Bundle.main.executableURL
        process.arguments = [IPhoneHelper.flag, "follow", udid, file.path(percentEncoded: false)]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let (exits, exit) = AsyncStream.makeStream(of: Bool.self)
        process.terminationHandler = {
            exit.yield($0.terminationStatus == 0)
            exit.finish()
        }
        do { try process.run() } catch { throw .missing }
        self.process = process
        end = Task {
            // Holds the pipe open for as long as the helper runs.
            defer { withExtendedLifetime(input) {} }
            for await arrived in exits { return arrived }
            return false
        }
        let limit = Task.detached {
            try? await Task.sleep(for: .seconds(45))
            if !Task.isCancelled { process.terminate() }
        }
        defer { limit.cancel() }
        let start = ContinuousClock.now
        let line = try? await output.fileHandleForReading.bytes.lines.first { _ in true }
        guard line == IPhoneHelper.isMoving else {
            await stop()
            throw start.duration(to: .now) >= .seconds(44) ? .timedOut : .refused("Your device didn't start the route. Unlock it and try again.")
        }
    }

    /// Waits until the helper is gone, so it can't move the iPhone after a newer change.
    func stop() async {
        process?.terminate()
        _ = await end?.value
        process = nil
        end = nil
    }

    /// True when the iPhone arrived, false when the route broke off.
    func finish() async -> Bool { await end?.value ?? true }
}
