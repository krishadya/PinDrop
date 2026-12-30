import SwiftUI

/// The plane flies in, dives, and sticks in the ground nose first, which makes it the logo.
struct LaunchView: View {
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?

    var body: some View {
        TimelineView(.animation) { timeline in
            LaunchFrame(elapsed: reduceMotion ? LaunchFrame.settled : start.map { timeline.date.timeIntervalSince($0) } ?? 0)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onFinish)
        .accessibilityElement()
        .accessibilityLabel("PinDrop")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Skips the opening")
        .accessibilityAction(.default, onFinish)
        .task {
            start = .now
            try? await Task.sleep(for: .seconds(reduceMotion ? 1 : LaunchFrame.length))
            if !Task.isCancelled { onFinish() }
        }
    }
}

/// One frame of the opening. It depends only on the time, so any moment can be drawn on its own.
struct LaunchFrame: View {
    let elapsed: Double

    static let flight = 1.5
    static let length = 2.9
    static let settled = 2.8
    private static let planeHeight = 190.0

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let route = Route(size: size)
            let t = min(1, max(0, elapsed / Self.flight))
            // Glides in, then speeds up into the dive.
            let travelled = 0.55 * t + 0.45 * t * t * t
            let landed = max(0, elapsed - Self.flight)
            let ground = route.end
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                RadialGradient(colors: [Color.real.opacity(0.28), .clear], center: .init(x: 0.5, y: 0.45), startRadius: 20, endRadius: 480)

                Path { $0.addLines(route.trail(to: travelled)) }
                    .stroke(Color.real.opacity(0.55), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, dash: [0.1, 12]))
                    .opacity(1 - Self.ease(landed / 0.5))

                Ellipse()
                    .fill(.black.opacity(0.3 * Self.ease((t - 0.75) / 0.25)))
                    .frame(width: 64, height: 15)
                    .blur(radius: 5)
                    .position(ground)

                plane(route: route, t: t, travelled: travelled, landed: landed)

                Text("PinDrop")
                    .font(.system(size: 52, weight: .bold, design: .rounded))
                    .opacity(Self.ease((landed - 0.2) / 0.35))
                    .offset(y: 14 * (1 - Self.ease((landed - 0.2) / 0.35)))
                    .position(x: size.width / 2, y: ground.y + 74)
            }
        }
        .ignoresSafeArea()
    }

    private func plane(route: Route, t: Double, travelled: Double, landed: Double) -> some View {
        let place = route.at(travelled)
        // Quivers like a dart that has just hit the board.
        let quiver = 11 * exp(-5.5 * landed) * sin(26 * landed)
        let squash = 0.13 * exp(-9 * landed) * cos(24 * landed) * (landed > 0 ? 1 : 0)
        // Narrower while turning, as if it were banking.
        let banking = 1 - 0.38 * sin(.pi * min(1, t / 0.9))
        return PlaneLogo()
            .frame(width: Self.planeHeight * PlaneLogo.shape, height: Self.planeHeight)
            .shadow(color: .black.opacity(0.22), radius: 9, y: 5)
            .scaleEffect(x: banking * (1 + squash), y: 1 - squash, anchor: .bottom)
            .scaleEffect(0.42 + 0.58 * Self.ease(t), anchor: .bottom)
            .rotationEffect(.degrees(place.heading - 90 + quiver), anchor: .bottom)
            .frame(width: 1, height: 0, alignment: .bottom)
            .position(place.point)
    }

    private static func ease(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }

    /// In from the left, up and over, then straight down.
    private struct Route {
        private let points: [CGPoint]
        private let lengths: [Double]
        var end: CGPoint { points[points.count - 1] }

        init(size: CGSize) {
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
            let curves = [
                [p(-0.12, 0.60), p(0.22, 0.78), p(0.62, 0.66), p(0.74, 0.40)],
                [p(0.74, 0.40), p(0.83, 0.205), p(0.50, -0.10), p(0.50, 0.24)],
                [p(0.50, 0.24), p(0.50, 0.35), p(0.50, 0.50), p(0.50, 0.62)],
            ]
            var points: [CGPoint] = []
            for c in curves {
                for i in (points.isEmpty ? 0 : 1)...60 {
                    let t = Double(i) / 60, s = 1 - t
                    let w = [s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t]
                    points.append(CGPoint(x: zip(w, c).reduce(0) { $0 + $1.0 * $1.1.x }, y: zip(w, c).reduce(0) { $0 + $1.0 * $1.1.y }))
                }
            }
            var lengths = [0.0]
            for (a, b) in zip(points, points.dropFirst()) { lengths.append(lengths[lengths.count - 1] + hypot(b.x - a.x, b.y - a.y)) }
            self.points = points
            self.lengths = lengths
        }

        func at(_ part: Double) -> (point: CGPoint, heading: Double) {
            let target = part * lengths[lengths.count - 1]
            let i = min(points.count - 1, max(1, lengths.firstIndex { $0 >= target } ?? points.count - 1))
            let (a, b) = (points[i - 1], points[i])
            let k = min(1, max(0, (target - lengths[i - 1]) / max(lengths[i] - lengths[i - 1], 1e-9)))
            return (CGPoint(x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k), atan2(b.y - a.y, b.x - a.x) * 180 / .pi)
        }

        func trail(to part: Double) -> [CGPoint] { (0...80).map { at(part * Double($0) / 80).point } }
    }
}
