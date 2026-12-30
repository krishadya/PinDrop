import Foundation

/// Saved and recent places, kept in a small file on this Mac.
@Observable
final class PlacesStore {
    private(set) var saved: [Place] = []
    private(set) var home: Place?
    private(set) var work: Place?
    private var used: [Place] = []
    /// Set when the file could not be written, so the app can say so.
    private(set) var couldNotSave = false
    @ObservationIgnored private let file: URL

    /// The last few places the iPhone was set to, without the saved ones.
    var recent: [Place] { Array(used.filter { place in !isSaved(place) && ![home, work].contains { $0?.isSameSpot(as: place) ?? false } }.prefix(4)) }

    private struct Contents: Codable { var saved: [Place]; var recent: [Place]; var home: Place?; var work: Place? }

    init(file: URL) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return }
        if let contents = try? JSONDecoder().decode(Contents.self, from: data) {
            saved = contents.saved
            used = contents.recent
            home = contents.home
            work = contents.work
            // Files from before PinDrop had its own icons.
            home?.spot = .home
            work?.spot = .work
        } else {
            // Keep a file that can't be read, instead of writing over it.
            let copy = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: file, to: copy)
        }
    }

    static func defaultFile(named name: String = "places") -> URL {
        URL.applicationSupportDirectory.appending(path: "PinDrop/\(name).json")
    }

    func isSaved(_ place: Place) -> Bool { saved.contains { $0.isSameSpot(as: place) } }

    subscript(spot: Spot) -> Place? { spot == .home ? home : work }

    /// Keeps the address as the detail, under the name Home or Work. Nil clears it.
    @discardableResult
    func set(_ spot: Spot, to place: Place?) -> Place? {
        let kept = place.map { place in
            var kept = Place(name: spot.rawValue, detail: place.name == Place.pinName ? place.detail : "\(place.name), \(place.detail)", coordinate: place.coordinate)
            kept.spot = spot
            return kept
        }
        if spot == .home { home = kept } else { work = kept }
        write()
        return kept
    }

    func toggleSaved(_ place: Place) {
        if isSaved(place) { saved.removeAll { $0.isSameSpot(as: place) } } else { saved.append(place) }
        write()
    }

    func rename(_ place: Place, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let i = saved.firstIndex(where: { $0.isSameSpot(as: place) }) else { return }
        saved[i] = Place(name: name, detail: place.detail, coordinate: place.coordinate)
        write()
    }

    func addRecent(_ place: Place) {
        used.removeAll { $0.isSameSpot(as: place) }
        used.insert(place, at: 0)
        used = Array(used.prefix(20))
        write()
    }

    func removeRecent(_ place: Place) {
        used.removeAll { $0.isSameSpot(as: place) }
        write()
    }

    func clearRecent() {
        used = []
        write()
    }

    private func write() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Contents(saved: saved, recent: used, home: home, work: work)).write(to: file, options: .atomic)
            couldNotSave = false
        } catch {
            couldNotSave = true
        }
    }
}
