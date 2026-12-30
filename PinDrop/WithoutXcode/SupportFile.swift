import CryptoKit
import Foundation

/// Apple's support file for developers. An iPhone needs it loaded before its location can be changed,
/// and drops it when it restarts. Xcode brings its own; without Xcode it comes from a public copy.
nonisolated enum SupportFile {
    enum Kind: String { case personalized = "Personalized", cryptex = "Cryptex" }

    private static let source = "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/d35005adb77a9912fcacda65873cd7f08fb72f7f/PersonalizedImages/Xcode_iOS_DDI_"

    /// The only versions PinDrop accepts. The images were compared with the ones in Apple's Xcode 27.
    private static let files: [Kind: [String: String]] = [
        .personalized: [
            "BuildManifest.plist": "9fee1f773fae2c81f313d4e04872a756d4cce2896354d6321e6d66fbb9b91816",
            "Image.dmg": "90e3ceb3dfb331f1336a8825a033057ca9472ed7a327bb9aedf86caf734bc51e",
            "Image.dmg.trustcache": "9a37d231c13a26745a40d5f786c57dc6b7ea9de4243fd196aba02cbd576370f5",
        ],
        .cryptex: [
            "BuildManifest.plist": "82dfaea6380c3c4e4c9f2d367b0f8524d3ccf3669ad5ce7d4a4f84b9daed61cb",
            "Image.dmg": "e4b0de4bdf85edaacd01da60813e19aace08c727acb4ceb0e5309c7a3d2d8cea",
            "Image.dmg.cryptex_info": "d4cc2a0ac05e7df055e508a121188f046e0c811fb51df3196b47fa6d27631dfc",
            "Image.dmg.root_hash": "757685da3dbc0d572682359ae9fb6ddcc53bf46f9af178359d55a03c6d40f500",
            "Image.dmg.trustcache": "d679b8aba65c3b38a0effb50c6e64865bcf83501bf614e212bd1343731b540ba",
        ],
    ]

    static let folder = URL.applicationSupportDirectory.appending(path: "PinDrop/Support")

    /// Gets it from the internet the first time, then loads it onto the device.
    static func load(onto udid: String) async throws(Devicectl.Failure) {
        guard let device = try? Muxer.devices().first(where: { $0.udid == udid }) else { throw .refused("Your device isn't plugged in.") }
        guard device.isNewEnough else { throw .refused("This needs iOS 17.4 or later. For older versions, install Xcode.") }
        let kind = try await get(for: device)
        _ = try await Devicectl.run(["load", udid, kind.rawValue, folder.appending(path: kind.rawValue).path(percentEncoded: false),
                                     String(device.uniqueChip)], timeout: 90, with: .helper)
    }

    /// Makes sure this Mac has the files that fit the device.
    static func get(for device: Muxer.Device) async throws(Devicectl.Failure) -> Kind {
        let manifest = try await file("BuildManifest.plist", .personalized)
        let kind: Kind = lists(chip: device.chip, board: device.board, in: manifest) ? .personalized : .cryptex
        for name in files[kind]!.keys.sorted() { _ = try await file(name, kind) }
        return kind
    }

    /// The first kind only covers the devices it lists. Newer ones use the second.
    static func lists(chip: Int, board: Int, in manifest: Data) -> Bool {
        let list = (try? PropertyListSerialization.propertyList(from: manifest, format: nil)) as? [String: Any]
        func number(_ value: Any?) -> Int? { (value as? String).flatMap { Int($0.replacing("0x", with: ""), radix: 16) } }
        return (list?["BuildIdentities"] as? [[String: Any]] ?? []).contains {
            number($0["ApChipID"]) == chip && number($0["ApBoardID"]) == board
        }
    }

    private static func file(_ name: String, _ kind: Kind) async throws(Devicectl.Failure) -> Data {
        let place = folder.appending(path: "\(kind.rawValue)/\(name)")
        let checksum = files[kind]![name]!
        if let data = try? Data(contentsOf: place), matches(data, checksum) { return data }
        guard let (data, _) = try? await URLSession.shared.data(from: URL(string: "\(source)\(kind.rawValue)/\(name)")!) else {
            throw .refused("Couldn't get a file your device needs. Check your internet connection.")
        }
        guard matches(data, checksum) else { throw .refused("A file your device needs isn't available right now.") }
        do {
            try FileManager.default.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: place, options: .atomic)
        } catch { throw .refused("A file your device needs couldn't be saved on this Mac.") }
        return data
    }

    static func matches(_ data: Data, _ checksum: String) -> Bool {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == checksum
    }
}
