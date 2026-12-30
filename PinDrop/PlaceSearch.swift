import MapKit

@Observable
final class PlaceSearch {
    private(set) var results: [Place] = []
    private(set) var message: String?
    private(set) var isSearching = false

    func search(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        message = nil
        guard !text.isEmpty else { results = []; isSearching = false; return }
        if let place = Place(coordinates: text) { results = [place]; isSearching = false; return }
        isSearching = true
        // Wait for a pause in typing.
        try? await Task.sleep(for: .seconds(0.35))
        guard !Task.isCancelled else { return }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        do {
            let found = try await MKLocalSearch(request: request).start().mapItems.prefix(6).map(Self.place)
            guard !Task.isCancelled else { return }
            results = found
            message = found.isEmpty ? "No places found" : nil
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            message = (error as? MKError)?.code == .placemarkNotFound ? "No places found" : "Search isn't working. Check your internet connection."
        }
        isSearching = false
    }

    /// Finds the address of a pin, keeping it exactly where it was dropped.
    static func name(_ pin: Place) async -> Place? {
        let location = CLLocation(latitude: pin.latitude, longitude: pin.longitude)
        guard let item = try? await MKReverseGeocodingRequest(location: location)?.mapItems.first else { return nil }
        let found = place(item)
        return Place(name: found.name, detail: found.detail, coordinate: pin.coordinate)
    }

    private static func place(_ item: MKMapItem) -> Place {
        let c = item.location.coordinate
        let name = item.name ?? item.address?.shortAddress ?? "Dropped pin"
        let city = item.addressRepresentations?.cityWithContext(.full)
        let detail = [city, item.address?.shortAddress, item.address?.fullAddress].compactMap(\.self).first { !$0.isEmpty && $0 != name }
        return Place(name: name, detail: detail ?? Place.text(c.latitude, c.longitude), coordinate: c)
    }
}
