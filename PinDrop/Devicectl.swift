import Foundation

/// Runs Apple's `devicectl`, which comes with Xcode, or PinDrop's own helper when there is no Xcode.
nonisolated enum Devicectl {
    enum Tool { case devicectl, helper }

    enum Failure: Error, Equatable {
        /// The tool could not be started.
        case missing
        /// The command ran out of time, so the phone may or may not have changed.
        case timedOut
        case refused(String)
    }

    /// Looks for the files instead of running `xcrun`, which would ask people to install Apple's tools.
    static let isInstalled: Bool = {
        let files = FileManager.default
        let folder = URL(filePath: (try? files.destinationOfSymbolicLink(atPath: "/var/db/xcode_select_link")) ?? "/Applications/Xcode.app/Contents/Developer")
        let info = NSDictionary(contentsOf: folder.deletingLastPathComponent().appending(path: "Info.plist"))
        let version = info?["CFBundleShortVersionString"] as? String ?? "0"
        return version.compare("27", options: .numeric) != .orderedAscending
            && files.isExecutableFile(atPath: folder.appending(path: "usr/bin/devicectl").path(percentEncoded: false))
    }()

    /// Returns the command's JSON output.
    @concurrent
    static func run(_ arguments: [String], timeout: Int, with tool: Tool = .devicectl) async throws(Failure) -> Data {
        let output = FileManager.default.temporaryDirectory.appending(path: "pindrop-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: output) }
        let process = Process()
        process.executableURL = tool == .devicectl ? URL(filePath: "/usr/bin/xcrun") : Bundle.main.executableURL
        process.arguments = [tool == .devicectl ? "devicectl" : IPhoneHelper.flag] + arguments + ["--timeout", "\(timeout)", "--json-output", output.path(percentEncoded: false)]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let start = ContinuousClock.now
        // A second limit, in case the tool ignores its own.
        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        let status: Int32? = await withCheckedContinuation { done in
            process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
                DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(timeout + 5), execute: watchdog)
            } catch {
                process.terminationHandler = nil
                done.resume(returning: nil)
            }
        }
        watchdog.cancel()
        guard let status else { throw .missing }
        let data = try? Data(contentsOf: output)
        if status == 0, let data { return data }
        if start.duration(to: .now) >= .seconds(timeout) { throw .timedOut }
        guard let data else { throw .missing }
        throw .refused(message(in: data) ?? "The device did not accept the command.")
    }

    static func message(in data: Data) -> String? {
        struct Reply: Decodable {
            struct Problem: Decodable { let userInfo: Info? }
            struct Info: Decodable { let NSLocalizedDescription: Words? }
            struct Words: Decodable { let string: String? }
            let error: Problem?
        }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.error?.userInfo?.NSLocalizedDescription?.string
    }
}
