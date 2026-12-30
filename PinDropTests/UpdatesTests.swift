import Foundation
import Testing
@testable import PinDrop

@MainActor struct UpdatesTests {
    @Test(arguments: [("1.4", "1.3", true), ("1.10", "1.9", true), ("2.0", "1.9.9", true), ("1.3.1", "1.3", true),
                      ("1.3", "1.3", false), ("1.3.0", "1.3", false), ("1.2", "1.3", false), ("beta", "1.3", false), ("", "1.3", false)])
    func onlyNewerVersionsCount(_ found: String, _ current: String, _ isNewer: Bool) {
        #expect(Updates.isNewer(found, than: current) == isNewer)
    }

    private func updates(_ tag: String, in store: UserDefaults = .init(suiteName: UUID().uuidString)!) -> Updates {
        Updates(current: "1.3", store: store) { Data(#"{"tag_name": "\#(tag)"}"#.utf8) }
    }

    @Test func readsTheNewestRelease() async throws {
        #expect(try await updates("v1.4").find() == "1.4")
        #expect(try await updates("v1.3").find() == nil)
    }

    @Test func aClosedNoticeStaysAwayUntilTheNextVersion() async throws {
        let name = UUID().uuidString, store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        func shown(_ tag: String, closing: Bool = false) async throws -> String? {
            let updates = updates(tag, in: store)
            let watching = Task { await updates.watch() }
            try await Task.sleep(for: .milliseconds(200))
            watching.cancel()
            defer { if closing { updates.close() } }
            return updates.newer
        }
        #expect(try await shown("v1.4", closing: true) == "1.4")
        #expect(try await shown("v1.4") == nil)
        #expect(try await shown("v1.5") == "1.5")
    }

    @Test func noInternetStaysQuiet() async throws {
        let updates = Updates(current: "1.3", store: UserDefaults(suiteName: UUID().uuidString)!) { throw URLError(.notConnectedToInternet) }
        let watching = Task { await updates.watch() }
        try await Task.sleep(for: .milliseconds(100))
        watching.cancel()
        #expect(updates.newer == nil)
    }
}
