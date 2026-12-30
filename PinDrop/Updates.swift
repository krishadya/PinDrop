import AppKit
import SwiftUI

/// Looks for a newer PinDrop on GitHub. It only tells people; they download it themselves.
@Observable
final class Updates {
    static let page = URL(string: "https://krishadya.github.io/PinDrop/download.html")!
    private static let latest = URL(string: "https://api.github.com/repos/krishadya/PinDrop/releases/latest")!

    let current: String
    /// Set while there is a newer version the person hasn't closed the notice for.
    private(set) var newer: String?
    @ObservationIgnored private let store: UserDefaults
    @ObservationIgnored private let fetch: () async throws -> Data

    init(current: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1",
         store: UserDefaults = .standard, fetch: @escaping () async throws -> Data = Updates.askGitHub) {
        self.current = current
        self.store = store
        self.fetch = fetch
    }

    /// When PinDrop opens, then once a day. Without internet it stays quiet.
    func watch() async {
        while !Task.isCancelled {
            if let version = try? await find(), version != store.string(forKey: "closedVersion") { show(version) }
            try? await Task.sleep(for: .seconds(24 * 60 * 60))
        }
    }

    func close() {
        store.set(newer, forKey: "closedVersion")
        show(nil)
    }

    /// From the menu, so it always answers.
    func checkNow() async {
        let alert = NSAlert()
        do {
            if let version = try await find() {
                show(version)
                alert.messageText = "PinDrop \(version) is available"
                alert.informativeText = "You have \(current). Download the new one, then drag it to Applications and choose Replace."
                alert.addButton(withTitle: "Download")
                alert.addButton(withTitle: "Later")
                if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(Self.page) }
                return
            }
            alert.messageText = "You have the newest PinDrop"
            alert.informativeText = "This is version \(current)."
        } catch {
            alert.messageText = "Couldn't check for a new version"
            alert.informativeText = "Check your internet connection, then try again."
        }
        alert.runModal()
    }

    /// The newest version, if it is newer than this one.
    func find() async throws -> String? {
        struct Release: Decodable { let tag_name: String }
        let tag = try JSONDecoder().decode(Release.self, from: await fetch()).tag_name
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Self.isNewer(version, than: current) ? version : nil
    }

    /// Compares number by number, so 1.10 comes after 1.9.
    static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ version: String) -> [Int]? {
            let numbers = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            return numbers.contains(nil) ? nil : numbers.compactMap { $0 }
        }
        guard var a = parts(a), var b = parts(b) else { return false }
        while a.count < b.count { a.append(0) }
        while b.count < a.count { b.append(0) }
        return b.lexicographicallyPrecedes(a)
    }

    private func show(_ version: String?) {
        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { newer = version }
    }

    static func askGitHub() async throws -> Data {
        let request = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// A small notice that a new version is out.
struct UpdateNotice: View {
    let updates: Updates
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let version = updates.newer {
            HStack(spacing: 4) {
                Button { openURL(Updates.page) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: 16)).foregroundStyle(Color.real)
                        Text("PinDrop \(version) is available").fontWeight(.medium)
                        Text("Download").fontWeight(.semibold).foregroundStyle(Color.real)
                    }
                    .padding(.leading, 12).padding(.trailing, 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
                }
                .help("Opens the download page")
                Button { updates.close() } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 28).frame(maxHeight: .infinity)
                        .contentShape(.rect)
                }
                .help("Hide until the next version")
                .accessibilityLabel("Hide")
            }
            .buttonStyle(.plain)
            .frame(height: 34)
            .fixedSize()
            .padding(.trailing, 4)
            .glassEffect(.regular, in: .capsule)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }
}
