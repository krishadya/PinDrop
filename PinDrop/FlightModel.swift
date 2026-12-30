import MapKit
import SwiftUI

/// Works out where the iPhone is drawn on every frame.
///
/// The phone lifts off the live street map, crosses a picture of the whole route, and lands on the
/// street map again, which has moved to the destination while hidden. It hovers above the
/// destination until `confirm()` says the real iPhone has accepted the change.
@Observable
final class FlightModel {
    /// Where the iPhone is. Nil means its real location, when the Mac does not know where that is.
    private(set) var current: Place?
    private(set) var destination: Place?
    /// The real location, if known.
    private(set) var home: Place?
    /// True from the request until the phone has landed.
    private(set) var isMoving = false
    private(set) var isFlying = false
    private(set) var isHovering = false
    private(set) var landings = 0
    var reduceMotion = false
    /// Seconds a confirmed flight may take before it is cut short.
    @ObservationIgnored var longestLanding = 6.0
    /// With the window closed there is nothing to draw, so places change without a flight.
    @ObservationIgnored var isOnScreen = true {
        didSet {
            guard !isOnScreen, flight != nil else { return }
            stopFlight()
            if isConfirmed { land() }
        }
    }

    var street = MapCameraPosition.automatic
    private(set) var routeMap: RouteMap?
    var window = CGSize.zero { didSet { if window != oldValue { pictures = [:]; prepare() } } }
    var isDark = false { didSet { if isDark != oldValue { pictures = [:]; prepare() } } }
    /// The place most likely to be flown to next, so its picture can be ready.
    var next: Place? { didSet { if next != oldValue { prepare() } } }

    /// Where the phone is drawn in the window.
    private(set) var point = CGPoint.zero
    private(set) var trail: [CGPoint] = []
    /// Height above the map in points.
    private(set) var lift = 0.0
    /// Lean in degrees.
    private(set) var bank = 0.0
    private(set) var phoneOpacity = 1.0
    private(set) var streetOpacity = 1.0

    /// The live street camera, which also covers the user dragging the map.
    @ObservationIgnored var seenCenter: CLLocationCoordinate2D?
    @ObservationIgnored var seenDistance = 0.0
    static let streetDistance = 3200.0

    private struct Flight {
        let from: CLLocationCoordinate2D
        let to: CLLocationCoordinate2D
        let duration: Double
        /// 0 is standing at `from`, 1 is standing at `to`.
        var progress = 0.0
        /// -1 plays the flight backwards, so turning around has no jump.
        var direction = 1.0
        /// How far along the route the phone got before turning around.
        var reached = 1.0
        /// The phone hovers here until the picture of the route is ready.
        var holdAt = 0.09
        var isMapReady = false
        var catchUp = 0.0
        /// The phone was out of view, so the picture fades in over the street map first.
        var isCutaway = false
        var shown = 0.0
    }
    @ObservationIgnored private var flight: Flight?
    @ObservationIgnored private var isConfirmed = false
    @ObservationIgnored private var hoverTime = 0.0
    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var landingLimit: Task<Void, Never>?
    @ObservationIgnored private var origin: Place?
    @ObservationIgnored private var pictures: [String: Task<RouteMap?, Never>] = [:]
    /// How close to the ground the phone waits for an answer.
    private static let hoverGap = 0.1

    var isHome: Bool { current?.isHome ?? true }

    // MARK: Standing still

    /// Puts the phone somewhere without an animation.
    func place(at place: Place?, movesMap: Bool = true, bounces: Bool = false) {
        guard !isMoving else { return }
        current = place ?? home
        destination = current
        if bounces { landings += 1 }
        if movesMap, let current { look(at: current.coordinate) }
    }

    func setHome(_ place: Place) {
        let isFirst = home == nil
        home = place
        guard isHome, !isMoving else { return }
        current = place
        destination = place
        if isFirst, next == nil { look(at: place.coordinate) }
    }

    func look(at c: CLLocationCoordinate2D) {
        let isNear = seenCenter.map { MKMapPoint($0).distance(to: MKMapPoint(c)) < 40_000 } ?? false
        // A long glide would only show blank map, so jump instead.
        withAnimation(isNear && !reduceMotion ? .smooth(duration: 0.5) : nil) { street = .camera(Self.closeUp(c)) }
    }

    /// Shows a whole route, clear of the search panel and the card.
    func show(_ points: [CLLocationCoordinate2D]) {
        guard !isMoving, !points.isEmpty else { return }
        var area = points.reduce(MKMapRect.null) { $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 1, height: 1))) }
        let small = 600 * MKMapPointsPerMeterAtLatitude(points[0].latitude)
        area = area.insetBy(dx: -max(area.width * 0.12, (small - area.width) / 2), dy: -max(area.height * 0.12, (small - area.height) / 2))
        area = MKMapRect(x: area.minX - area.width * 0.45, y: area.minY - area.height * 0.12, width: area.width * 1.5, height: area.height * 1.6)
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.6)) { street = .rect(area) }
    }

    // MARK: Moving

    /// Sets off. Nil means the real location, when the Mac does not know where that is.
    func go(to place: Place?) {
        isConfirmed = false
        landingLimit?.cancel()
        if isMoving {
            guard place != destination else { return }
            if flight != nil, let place { turnAround(to: place) } else { stopFlight(); destination = place }
            return
        }
        origin = current
        destination = place
        isMoving = true
        guard !reduceMotion, isOnScreen, let from = current?.coordinate, let to = place?.coordinate,
              MKMapPoint(from).distance(to: MKMapPoint(to)) > 30 else { return }
        takeOff(from: from, to: to)
    }

    /// The real iPhone accepted the change, so the drawn one may land.
    func confirm() {
        guard isMoving else { return }
        isConfirmed = true
        guard flight != nil else { land(); return }
        // A minimized window may stop drawing. The flight must still end, or nothing could be set again.
        landingLimit?.cancel()
        landingLimit = Task {
            try? await Task.sleep(for: .seconds(longestLanding))
            if !Task.isCancelled, isMoving, isConfirmed { land() }
        }
    }

    /// The change did not happen, so the phone goes back to where it really is.
    func goBack(to place: Place?) {
        guard isMoving else { return }
        go(to: place)
        confirm()
    }

    private func takeOff(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) {
        let metres = MKMapPoint(from).distance(to: MKMapPoint(to))
        var f = Flight(from: from, to: to, duration: metres > 500_000 ? 2.5 : 1.7)
        let offCentre = seenCenter.map { MKMapPoint($0).distance(to: MKMapPoint(from)) } ?? .infinity
        if offCentre > seenDistance * 0.01 || seenDistance > Self.streetDistance * 1.5 {
            f.isCutaway = true
            f.progress = 0.26
            f.holdAt = 0.26
        }
        flight = f
        lastTick = nil
        hoverTime = 0
        (trail, lift, bank, phoneOpacity) = ([], 0, 0, f.isCutaway ? 0 : 1)
        point = CGPoint(x: window.width / 2, y: window.height / 2)
        isFlying = true
        loadRouteMap(picture(from, to))
    }

    private func turnAround(to place: Place) {
        guard var f = flight else { return }
        isHovering = false
        if place == origin {
            f.reached = f.direction > 0 ? Self.travel(f.progress) : f.reached
            f.direction = -f.direction
            f.isCutaway = false
            origin = destination
        } else {
            let here = Globe.along(f.from, f.to, Self.travel(f.progress))
            origin = nil
            f = Flight(from: here, to: place.coordinate, duration: 2.5, progress: 0.26, holdAt: 0.26, catchUp: 0.6)
            loadRouteMap(picture(here, place.coordinate))
        }
        destination = place
        flight = f
    }

    private func loadRouteMap(_ picture: Task<RouteMap?, Never>) {
        loading?.cancel()
        loading = Task {
            let map = await picture.value
            guard !Task.isCancelled, flight != nil else { return }
            guard let map else {
                // No picture, for example when offline: skip the flight, but still wait for the answer.
                stopFlight()
                if isConfirmed { land() }
                return
            }
            routeMap = map
            flight?.isMapReady = true
        }
    }

    func tick(_ now: Date) {
        guard var f = flight else { return }
        let centre = CGPoint(x: window.width / 2, y: window.height / 2)
        let dt = min(0.05, lastTick.map { now.timeIntervalSince($0) } ?? 0)
        lastTick = now
        if f.isMapReady { f.shown += dt }
        let isFadingIn = f.isCutaway && f.shown < 0.3
        let gap = isConfirmed ? 0 : Self.hoverGap
        let top = f.isMapReady ? 1 - gap : f.holdAt
        let wanted = f.progress + (isFadingIn ? 0 : f.direction * dt / f.duration)
        f.progress = f.direction > 0 ? min(max(top, f.progress), wanted) : max(min(gap, f.progress), wanted)
        f.catchUp = max(0, f.catchUp - dt)
        let isWaiting = !isConfirmed && f.isMapReady && (f.direction > 0 ? f.progress >= 1 - gap : f.progress <= gap)
        hoverTime = isWaiting ? hoverTime + dt : 0
        if isHovering != isWaiting { isHovering = isWaiting }
        flight = f
        let u = f.progress
        if f.direction > 0 ? u >= 1 : u <= 0 { land(); return }

        // Street map: pulls back at the start, and settles in at the end.
        let away = min(Self.ease(u / 0.26), Self.ease((1 - u) / 0.26))
        if !f.isCutaway || u >= 0.5 {
            street = .camera(MapCamera(centerCoordinate: u < 0.5 ? f.from : f.to,
                                       distance: Self.streetDistance * pow(3.2, away)))
        }
        streetOpacity = max(0, 1 - Self.ease((min(u, 1 - u) - 0.09) / 0.13))
        if f.isCutaway, u < 0.5 { streetOpacity = 1 - Self.ease(f.shown / 0.3) }
        phoneOpacity = f.isCutaway ? Self.ease(f.shown / 0.3) : 1

        // Phone: starts in the centre, follows the route on the picture, ends in the centre.
        guard let map = routeMap, f.isMapReady else {
            if !f.isCutaway, f.progress <= 0.09 { point = centre }
            lift = max(lift, 40 * Self.ease(u / 0.2))
            return
        }
        let travelled = Self.travel(u)
        let onRoute = map.point(Globe.along(f.from, f.to, travelled))
        // Only drift sideways once the street map is fading, so the phone lifts straight up.
        let drift = Self.ease((min(u, 1 - u) - 0.09) / 0.17)
        let target = CGPoint(x: centre.x + (onRoute.x - centre.x) * drift, y: centre.y + (onRoute.y - centre.y) * drift)
        if f.catchUp > 0 {
            let k = min(1, dt * 9)
            point = CGPoint(x: point.x + (target.x - point.x) * k, y: point.y + (target.y - point.y) * k)
        } else {
            point = target
        }
        let rise = min(Self.ease(u / 0.2), Self.ease((1 - u) / 0.2))
        let arc = sin(.pi * travelled)
        lift = 40 * rise + 46 * arc + 4 * sin(hoverTime * 3.2)
        let ahead = map.point(f.direction > 0 ? f.to : f.from), behind = map.point(f.direction > 0 ? f.from : f.to)
        bank = (ahead.x >= behind.x ? 17 : -17) * arc

        let (tail, head) = f.direction > 0 ? (max(0, travelled - 0.7), travelled) : (travelled, min(f.reached, travelled + 0.7))
        trail = (0...40).map { map.point(Globe.along(f.from, f.to, tail + (head - tail) * Double($0) / 40)) }
    }

    private func stopFlight() {
        loading?.cancel()
        flight = nil
        isFlying = false
        isHovering = false
        (streetOpacity, phoneOpacity, lift, bank, trail) = (1, 1, 0, 0, [])
    }

    private func land() {
        landingLimit?.cancel()
        stopFlight()
        isMoving = false
        current = destination
        if let current { look(at: current.coordinate) }
        landings += 1
        prepare()
    }

    // MARK: Pictures

    private func prepare() {
        guard let a = current, let b = next ?? (isHome ? nil : home), a != b, window != .zero, !isMoving else { return }
        _ = picture(a.coordinate, b.coordinate)
    }

    private func picture(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Task<RouteMap?, Never> {
        let key = [a, b].map { "\($0.latitude),\($0.longitude)" }.sorted().joined(separator: " ")
        if let ready = pictures[key] { return ready }
        // Each picture is large, so keep only a couple.
        if pictures.count >= 2 { pictures = [:] }
        let (window, isDark) = (window, isDark)
        let task = Task { await RouteMap.take(from: a, to: b, window: window, dark: isDark) }
        pictures[key] = task
        return task
    }

    private static func closeUp(_ c: CLLocationCoordinate2D) -> MapCamera {
        MapCamera(centerCoordinate: c, distance: streetDistance)
    }

    private static func travel(_ u: Double) -> Double { ease((u - 0.2) / 0.6) }

    /// Slow start, slow finish.
    private static func ease(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * t * (t * (t * 6 - 15) + 10)
    }
}
