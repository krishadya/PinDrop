import CoreLocation

/// Finds this Mac, which stands in for the iPhone's real location because the two are normally together.
final class HomeLocator: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var onFind: ((CLLocationCoordinate2D) -> Void)?

    func start(onFind: @escaping (CLLocationCoordinate2D) -> Void) {
        self.onFind = onFind
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.requestWhenInUseAuthorization()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: break
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        MainActor.assumeIsolated { onFind?(c) }
    }

    // Without a location the app still works: it just skips the flight home.
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}
