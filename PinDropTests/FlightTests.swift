import CoreLocation
import Foundation
import Testing
@testable import PinDrop

struct FlightTests {
    private let paris = Place(name: "Paris", detail: "", coordinate: .init(latitude: 48.8584, longitude: 2.2945))
    private let home = Place.home(.init(latitude: 37.788, longitude: -122.4075))

    @Test func landsOnlyAfterTheIPhoneConfirms() {
        let flight = FlightModel()
        flight.reduceMotion = true
        flight.setHome(home)
        flight.go(to: paris)
        #expect(flight.isMoving && flight.current == home)
        flight.confirm()
        #expect(!flight.isMoving && flight.current == paris)
    }

    @Test func hoversUntilConfirmed() async throws {
        let flight = FlightModel()
        flight.window = CGSize(width: 1080, height: 720)
        flight.setHome(home)
        flight.go(to: paris)
        try #require(flight.isFlying)
        var now = Date.now
        func play(_ seconds: Double) { for _ in 0..<Int(seconds * 30) { now += 1 / 30; flight.tick(now) } }
        for _ in 0..<100 where flight.routeMap == nil { try await Task.sleep(for: .seconds(0.1)) }
        try #require(flight.routeMap != nil, "Needs the internet for a map picture")
        play(20)
        #expect(flight.isHovering && flight.current == home)
        flight.confirm()
        play(1)
        #expect(!flight.isMoving && flight.current == paris)
    }

    @Test func placesChangeWhileTheWindowIsClosed() {
        let flight = FlightModel()
        flight.setHome(home)
        flight.isOnScreen = false
        flight.go(to: paris)
        #expect(!flight.isFlying)
        flight.confirm()
        #expect(flight.current == paris)
    }

    @Test func closingTheWindowEndsAFlight() {
        let flight = FlightModel()
        flight.setHome(home)
        flight.go(to: paris)
        flight.isOnScreen = false
        #expect(!flight.isFlying && flight.isMoving && flight.current == home)
        flight.confirm()
        #expect(!flight.isMoving && flight.current == paris)
    }

    @Test func aFlightThatIsNotDrawnStillLands() async throws {
        let flight = FlightModel()
        flight.longestLanding = 0.1
        flight.setHome(home)
        flight.go(to: paris)
        flight.confirm()
        try #require(flight.isMoving)
        try await Task.sleep(for: .seconds(0.5))
        #expect(!flight.isMoving && flight.current == paris)
    }

    @Test func aFailedChangeGoesBack() {
        let flight = FlightModel()
        flight.reduceMotion = true
        flight.setHome(home)
        flight.go(to: paris)
        flight.goBack(to: home)
        #expect(!flight.isMoving && flight.current == home)
    }

    @Test func worksWithoutKnowingHome() {
        let flight = FlightModel()
        flight.go(to: paris)
        flight.confirm()
        #expect(flight.current == paris && !flight.isHome)
        flight.go(to: nil)
        flight.confirm()
        #expect(flight.current == nil && flight.isHome)
    }
}
