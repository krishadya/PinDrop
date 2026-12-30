import CoreLocation
import Foundation
import MapKit
import Testing
@testable import PinDrop

struct RouteTests {
    private let start = Place(name: "Start", detail: "", coordinate: .init(latitude: 48.85, longitude: 2.29))
    private let end = Place(name: "End", detail: "", coordinate: .init(latitude: 48.86, longitude: 2.30))

    /// A detailed path with a corner, like a real street.
    private var plan: RoutePlan {
        let path = (0...500).map { CLLocationCoordinate2D(latitude: 48.85 + Double($0) * 0.00002, longitude: 2.29) }
            + (1...500).map { CLLocationCoordinate2D(latitude: 48.86, longitude: 2.29 + Double($0) * 0.00002) }
        return RoutePlan(from: start, to: end, mode: .drive, path: path, speed: 14)
    }

    @Test func everyUpdateIsOneStepSoTheSpeedIsRight() throws {
        let points = plan.points.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
        for (a, b) in zip(points, points.dropFirst()).dropLast() {
            #expect(a.distance(from: b) <= 14)
        }
        #expect(abs(plan.duration - plan.distance / 14) < 3)
        #expect(plan.points.last?.latitude == 48.86 && abs(plan.points.last!.longitude - 2.30) < 1e-9)
    }

    @Test func positionFollowsTheClock() {
        #expect(plan.position(after: 0).latitude == 48.85)
        #expect(plan.position(after: plan.duration * 2).longitude == plan.points.last?.longitude)
        #expect(plan.position(after: 10.5).latitude > plan.position(after: 10).latitude)
    }

    @Test func longTripsStayASensibleSize() {
        let far = RoutePlan(from: start, to: end, mode: .drive,
                            path: [start.coordinate, .init(latitude: 10, longitude: 2.29)], speed: 14, mostPoints: 1000)
        #expect(far.points.count <= 1010)
        #expect(abs(far.duration - far.distance / 14) / far.duration < 0.01)
    }

    @Test func aTinyRouteStillHasTwoPoints() {
        let tiny = RoutePlan(from: start, to: start, mode: .walk, path: [start.coordinate, .init(latitude: 48.850001, longitude: 2.29)], speed: 1.4)
        #expect(tiny.points.count == 2)
    }

    @Test func theFileIsWhatDevicectlExpects() throws {
        let file = try #require(try JSONSerialization.jsonObject(with: plan.file) as? [String: Any])
        #expect(file["mode"] as? String == "interval" && file["interval"] as? Double == 1 && file["speed"] as? Double == 14)
        #expect((file["waypoints"] as? [[String: Double]])?.first == ["latitude": 48.85, "longitude": 2.29])
    }

    @Test func aLateRealLocationFillsTheEmptyStart() {
        let route = RouteModel()
        route.begin(from: nil, to: end)
        #expect(route.picking == .from)
        route.offerStart(start)
        #expect(route.from == start && route.to == end)
        route.offerStart(end)
        #expect(route.from == start)
        route.close()
    }

    @Test func farApartIsNotCalledAConnectionProblem() {
        let far = NSError(domain: MKErrorDomain, code: 2, userInfo: ["MKErrorDirectionsErrorInfoKey": "NOT_REACHABLE"])
        #expect(RoutePlanner.hasNoRoute(far))
        #expect(!RoutePlanner.hasNoRoute(NSError(domain: MKErrorDomain, code: 1)))
    }

    @Test func aTripEndsOnTime() {
        let route = RouteModel()
        var arrived = false
        route.onArrive = { _ in arrived = true; route.end() }
        let now = Date.now
        let plan = plan
        route.start(plan, at: now)
        route.update(now + plan.duration / 2)
        #expect(!arrived && route.placeNow != nil)
        route.update(now + plan.duration + 1)
        #expect(arrived && route.trip == nil)
    }

    @Test func choosingFillsTheEmptyEnd() {
        let route = RouteModel()
        route.begin(from: nil, to: end)
        #expect(route.picking == .from)
        route.fill(start)
        #expect(route.from == start && route.to == end)
        route.swap()
        #expect(route.from == end && route.to == start)
    }

    @Test func placesFromBeforeTheIconsStillOpen() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "pindrop-test-\(UUID().uuidString).json")
        let old = #"{"saved":[],"recent":[],"home":{"name":"Home","detail":"A","latitude":1,"longitude":2,"isHome":false,"emoji":"🏰"}}"#
        try Data(old.utf8).write(to: file)
        #expect(PlacesStore(file: file)[.home]?.spot == .home)
    }

    @Test func homeAndWorkAreKeptApartFromSavedPlaces() {
        let file = FileManager.default.temporaryDirectory.appending(path: "pindrop-test-\(UUID().uuidString)/places.json")
        let store = PlacesStore(file: file)
        store.addRecent(start)
        store.set(.home, to: start)
        store.set(.work, to: end)
        let again = PlacesStore(file: file)
        #expect(again[.home]?.spot == .home && again[.home]?.isHome == false && again[.work]?.name == "Work")
        #expect(again.recent.isEmpty && again.saved.isEmpty)
        again.set(.home, to: nil)
        #expect(PlacesStore(file: file)[.home] == nil)
    }
}
