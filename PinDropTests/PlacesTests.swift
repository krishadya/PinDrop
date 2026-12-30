import CoreLocation
import Foundation
import Testing
@testable import PinDrop

struct PlacesTests {
    private let file = FileManager.default.temporaryDirectory.appending(path: "pindrop-test-\(UUID().uuidString)/places.json")

    private func place(_ n: Double) -> Place { Place(name: "Place \(n)", detail: "", coordinate: .init(latitude: n, longitude: n)) }

    @Test func savedPlacesSurviveARestart() {
        let store = PlacesStore(file: file)
        store.toggleSaved(place(1))
        store.rename(place(1), to: "  Home ")
        store.addRecent(place(2))
        let again = PlacesStore(file: file)
        #expect(again.saved.map(\.name) == ["Home"])
        #expect(again.recent == [place(2)])
        again.toggleSaved(place(1))
        #expect(PlacesStore(file: file).saved.isEmpty)
    }

    @Test func recentIsNewestFirstWithoutRepeatsOrSavedPlaces() {
        let store = PlacesStore(file: file)
        for n in [1.0, 2, 3, 1, 4, 5] { store.addRecent(place(n)) }
        #expect(store.recent == [5, 4, 1, 3].map(place))
        store.toggleSaved(place(4))
        #expect(store.recent == [5, 1, 3, 2].map(place))
        store.clearRecent()
        #expect(store.recent.isEmpty && store.saved == [place(4)])
    }

    @Test func aBlankNameIsIgnored() {
        let store = PlacesStore(file: file)
        store.toggleSaved(place(1))
        store.rename(place(1), to: "  ")
        #expect(store.saved == [place(1)])
    }

    @Test func anUnreadableFileIsKept() throws {
        let folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: file)
        PlacesStore(file: file).toggleSaved(place(1))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()).count == 2)
        #expect(PlacesStore(file: file).saved == [place(1)])
    }
}
