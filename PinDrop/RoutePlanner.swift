import MapKit

nonisolated enum TravelMode: String, CaseIterable, Identifiable, Sendable {
    case drive = "Drive", bike = "Bike", walk = "Walk"

    var id: Self { self }
    var action: String { switch self { case .walk: "Walking"; case .bike: "Biking"; case .drive: "Driving" } }
    /// Metres per second, for when Apple Maps gives no usable time.
    var usualSpeed: Double { switch self { case .walk: 1.4; case .bike: 4.5; case .drive: 13.9 } }
    var sensibleSpeeds: ClosedRange<Double> { switch self { case .walk: 0.8...2; case .bike: 2.5...8; case .drive: 4...36 } }
    var transport: MKDirectionsTransportType { switch self { case .walk: .walking; case .bike: .cycling; case .drive: .automobile } }
}

/// A path cut into equal steps, one for each update the iPhone gets.
///
/// The iPhone never goes past the next point in one update, so points that are close together
/// would slow it down. Equal steps keep the speed right, and tell the app where the iPhone is.
nonisolated struct RoutePlan: Equatable, Sendable {
    let id = UUID()
    var from: Place
    var to: Place
    let mode: TravelMode
    let points: [CLLocationCoordinate2D]
    let speed: Double
    /// Seconds between updates.
    let interval: Double
    let distance: Double

    var duration: Double { Double(points.count - 1) * interval }

    static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.from == b.from && a.to == b.to }

    init(from: Place, to: Place, mode: TravelMode, path: [CLLocationCoordinate2D], speed: Double, mostPoints: Int = 20_000) {
        self.from = from
        self.to = to
        self.mode = mode
        self.speed = speed
        let distance = zip(path, path.dropFirst()).reduce(0) { $0 + Self.metres($1.0, $1.1) }
        self.distance = distance
        // Very long trips get updates further apart, to keep the file a sensible size.
        interval = max(1, (distance / speed / Double(mostPoints)).rounded(.up))
        // Slightly under a full step, so rounding never costs an extra update.
        points = Self.steps(along: path, every: speed * interval * 0.998)
    }

    /// Where the iPhone should be after some seconds.
    func position(after seconds: Double) -> CLLocationCoordinate2D {
        let step = min(Double(points.count - 1), max(0, seconds / interval))
        let i = min(points.count - 2, Int(step))
        guard i >= 0 else { return points[0] }
        return Self.between(points[i], points[i + 1], step - Double(i))
    }

    struct File: Codable {
        struct Point: Codable { let latitude, longitude: Double }
        var mode = "interval"
        let interval, speed: Double, waypoints: [Point]
    }

    var file: Data {
        get throws {
            try JSONEncoder().encode(File(interval: interval, speed: speed,
                                                 waypoints: points.map { .init(latitude: $0.latitude, longitude: $0.longitude) }))
        }
    }

    static func steps(along path: [CLLocationCoordinate2D], every step: Double) -> [CLLocationCoordinate2D] {
        guard var last = path.first else { return [] }
        var result = [last]
        var left = step
        for next in path.dropFirst() {
            var gap = metres(last, next)
            while gap >= left, gap > 0 {
                last = between(last, next, left / gap)
                result.append(last)
                gap -= left
                left = step
            }
            left -= gap
            last = next
        }
        if let end = path.last, let final = result.last, result.count == 1 || metres(final, end) > 0.05 { result.append(end) }
        return result
    }

    private static func metres(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    private static func between(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D, _ t: Double) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * t, longitude: a.longitude + (b.longitude - a.longitude) * t)
    }
}

/// Gets streets and travel times from Apple Maps.
enum RoutePlanner {
    struct Problem: Error { let message: String }

    static func plan(from: Place, to: Place, mode: TravelMode) async throws(Problem) -> RoutePlan {
        do {
            var speed: Double?
            let route: MKRoute
            do {
                route = try await directions(from, to, mode.transport)
                if route.expectedTravelTime > 0 { speed = route.distance / route.expectedTravelTime }
            } catch where mode == .bike && !Task.isCancelled {
                // Apple Maps has bike routes in fewer places, so use the walking streets there.
                route = try await directions(from, to, .walking)
            }
            var path = [CLLocationCoordinate2D](repeating: .init(), count: route.polyline.pointCount)
            route.polyline.getCoordinates(&path, range: NSRange(location: 0, length: path.count))
            // Streets rarely pass exactly through the chosen places.
            path = [from.coordinate] + path + [to.coordinate]
            let range = mode.sensibleSpeeds
            return RoutePlan(from: from, to: to, mode: mode, path: path,
                             speed: speed.map { min(range.upperBound, max(range.lowerBound, $0)) } ?? mode.usualSpeed)
        } catch {
            throw Problem(message: hasNoRoute(error) ? "Apple Maps has no route here. Try places closer together."
                : "Couldn't get the route. Check your internet connection.")
        }
    }

    /// Apple's servers answer with a reason when there is no route. Without a connection there is none.
    static func hasNoRoute(_ error: any Error) -> Bool {
        if let code = (error as? MKError)?.code, [.directionsNotFound, .placemarkNotFound].contains(code) { return true }
        return (error as NSError).userInfo["MKErrorDirectionsErrorInfoKey"] != nil
    }

    private static func directions(_ from: Place, _ to: Place, _ transport: MKDirectionsTransportType) async throws -> MKRoute {
        let request = MKDirections.Request()
        request.source = MKMapItem(location: CLLocation(latitude: from.latitude, longitude: from.longitude), address: nil)
        request.destination = MKMapItem(location: CLLocation(latitude: to.latitude, longitude: to.longitude), address: nil)
        request.transportType = transport
        guard let route = try await MKDirections(request: request).calculate().routes.first else { throw MKError(.directionsNotFound) }
        return route
    }
}
