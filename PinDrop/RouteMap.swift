import MapKit
import SwiftUI

/// A picture of the map around one route, taken before the flight so it can never be blank.
struct RouteMap {
    let image: NSImage
    /// Where the picture sits in the window, which it always covers.
    let frame: CGRect
    private let scale: Double
    private let snapshot: MKMapSnapshotter.Snapshot

    /// The picture is this much bigger than the window, because MapKit limits how far out it zooms.
    /// The spare room lets the picture shrink and shift until the whole route fits.
    private static let oversize = 1.6
    /// Room for the phone at the top and sides, and for the controls at the bottom.
    private static let margins = (top: 170.0, side: 60.0, bottom: 150.0)

    static func take(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D, window: CGSize, dark: Bool) async -> RouteMap? {
        guard window.width > 200, window.height > 400 else { return nil }
        let metres = MKMapPoint(a).distance(to: MKMapPoint(b))
        let options = MKMapSnapshotter.Options()
        options.camera = MKMapCamera(lookingAtCenter: Globe.along(a, b, 0.5),
                                     fromDistance: min(max(metres * 4.5, 2500), 34_000_000), pitch: 0, heading: 0)
        options.size = CGSize(width: window.width * oversize, height: window.height * oversize)
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat)
        configuration.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = configuration
        options.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let route = (0...40).map { flipped(snapshot.point(for: Globe.along(a, b, Double($0) / 40)), options.size.height) }
        return RouteMap(snapshot: snapshot, picture: options.size, route: route, window: window)
    }

    private init(snapshot: MKMapSnapshotter.Snapshot, picture: CGSize, route: [CGPoint], window: CGSize) {
        let (xs, ys) = (route.map(\.x), route.map(\.y))
        let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        let m = Self.margins
        let safe = CGRect(x: m.side, y: m.top, width: window.width - 2 * m.side, height: window.height - m.top - m.bottom)
        let fit = min(1, safe.width / max(box.width, 1), safe.height / max(box.height, 1))
        let scale = max(fit, 1 / Self.oversize)
        let size = CGSize(width: picture.width * scale, height: picture.height * scale)
        // Centre the route in the clear area, without uncovering an edge of the window.
        let x = min(0, max(window.width - size.width, safe.midX - box.midX * scale))
        let y = min(0, max(window.height - size.height, safe.midY - box.midY * scale))
        self.snapshot = snapshot
        self.scale = scale
        image = snapshot.image
        frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// Where a coordinate is in the window.
    func point(_ c: CLLocationCoordinate2D) -> CGPoint {
        let p = Self.flipped(snapshot.point(for: c), frame.height / scale)
        return CGPoint(x: frame.minX + p.x * scale, y: frame.minY + p.y * scale)
    }

    /// Mac images measure up from the bottom, but views measure down from the top.
    private static func flipped(_ p: CGPoint, _ height: Double) -> CGPoint { CGPoint(x: p.x, y: height - p.y) }
}

enum Globe {
    /// A point on the shortest path around the globe.
    static func along(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D, _ t: Double) -> CLLocationCoordinate2D {
        if t <= 0 { return a }
        if t >= 1 { return b }
        let rad = Double.pi / 180
        let (la1, lo1, la2, lo2) = (a.latitude * rad, a.longitude * rad, b.latitude * rad, b.longitude * rad)
        let v1 = SIMD3(cos(la1) * cos(lo1), cos(la1) * sin(lo1), sin(la1))
        let v2 = SIMD3(cos(la2) * cos(lo2), cos(la2) * sin(lo2), sin(la2))
        let angle = acos(min(1, max(-1, (v1 * v2).sum())))
        guard angle > 1e-9 else { return b }
        let v = (v1 * sin((1 - t) * angle) + v2 * sin(t * angle)) / sin(angle)
        return CLLocationCoordinate2D(latitude: atan2(v.z, (v.x * v.x + v.y * v.y).squareRoot()) / rad,
                                      longitude: atan2(v.y, v.x) / rad)
    }
}
