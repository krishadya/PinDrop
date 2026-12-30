import CoreLocation
import SwiftUI

nonisolated struct Place: Identifiable, Equatable, Codable, Sendable {
    let name: String
    let detail: String
    let latitude: Double
    let longitude: Double
    /// True for the real location. A saved Home is an ordinary place.
    var isHome = false
    /// Set for the saved Home and Work.
    var spot: Spot?

    /// Used until the address is known.
    static let pinName = "Dropped pin"

    var id: String { "\(isHome) \(latitude) \(longitude) \(name)" }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }

    /// True within about a metre.
    func isSameSpot(as other: Place) -> Bool {
        abs(latitude - other.latitude) < 0.00001 && abs(longitude - other.longitude) < 0.00001
    }

    init(name: String, detail: String, coordinate: CLLocationCoordinate2D, isHome: Bool = false) {
        self.name = name
        self.detail = detail
        self.isHome = isHome
        latitude = coordinate.latitude
        longitude = coordinate.longitude
    }

    static func home(_ coordinate: CLLocationCoordinate2D) -> Place {
        Place(name: "Your real location", detail: "From this Mac", coordinate: coordinate, isHome: true)
    }

    /// Reads pasted coordinates such as "48.8584, 2.2945".
    init?(coordinates text: String) {
        let parts = text.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "()")))
            .split(whereSeparator: { $0 == "," || $0.isWhitespace })
        guard parts.count == 2, let latitude = Double(parts[0]), let longitude = Double(parts[1]),
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.init(name: Self.pinName, detail: Self.text(latitude, longitude),
                  coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
    }

    static func text(_ latitude: Double, _ longitude: Double) -> String { String(format: "%.4f, %.4f", latitude, longitude) }
}

/// The two fixed spots at the top of the saved list.
nonisolated enum Spot: String, CaseIterable, Identifiable, Codable {
    case home = "Home", work = "Work"

    var id: Self { self }
    var prompt: String { self == .home ? "Search your home address" : "Search your work address" }
}

/// Blue is the real location. Pink is the pretend one.
extension Color {
    static let real = Color(red: 0.10, green: 0.45, blue: 1.0)
    static let pretend = Color(red: 1.0, green: 0.18, blue: 0.47)
    static let ready = Color(red: 0.13, green: 0.78, blue: 0.45)
    static let attention = Color(red: 1.0, green: 0.66, blue: 0.10)

    static func marker(_ place: Place?) -> Color { place?.isHome ?? true ? .real : .pretend }
}
