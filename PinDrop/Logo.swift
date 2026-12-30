import SwiftUI

/// The PinDrop logo: a paper plane standing on its nose. The red back is the pin's head and the
/// white front is its needle. The nose is at the bottom centre of the frame.
struct PlaneLogo: View {
    private struct Fold { let left: CGPoint, right: CGPoint, paper: Double, shade: Double }

    /// Left wing, both sides of the body, right wing. Lit from the top left.
    private static let folds = [
        Fold(left: CGPoint(x: 0.00, y: 0.19), right: CGPoint(x: 0.40, y: 0.00), paper: 1.00, shade: 0.00),
        Fold(left: CGPoint(x: 0.40, y: 0.00), right: CGPoint(x: 0.50, y: 0.13), paper: 0.80, shade: 0.30),
        Fold(left: CGPoint(x: 0.50, y: 0.13), right: CGPoint(x: 0.60, y: 0.00), paper: 0.70, shade: 0.42),
        Fold(left: CGPoint(x: 0.60, y: 0.00), right: CGPoint(x: 1.00, y: 0.19), paper: 0.93, shade: 0.12),
    ]
    static let shape = 0.94
    /// How much of the plane, from the nose, is white.
    private static let whitePart = 0.52

    var body: some View {
        Canvas { context, size in
            let nose = CGPoint(x: 0.5, y: 1)
            func at(_ p: CGPoint, _ t: Double) -> CGPoint {
                CGPoint(x: (nose.x + (p.x - nose.x) * t) * size.width,
                        y: (nose.y + (p.y - nose.y) * t) * size.height)
            }
            for fold in Self.folds {
                func piece(_ from: Double, _ to: Double) -> Path {
                    Path { $0.addLines([at(fold.left, from), at(fold.left, to), at(fold.right, to), at(fold.right, from)]); $0.closeSubpath() }
                }
                let white = Color(red: fold.paper * 0.97, green: fold.paper * 0.985, blue: min(1, fold.paper * 1.02))
                let red = Color.pin.mix(with: .black, by: fold.shade)
                // A hairline in the same color hides the seams between folds.
                for (path, color) in [(piece(0, Self.whitePart), white), (piece(Self.whitePart, 1), red)] {
                    context.fill(path, with: .color(color))
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: size.width * 0.008, lineJoin: .round))
                }
            }
        }
        .aspectRatio(Self.shape, contentMode: .fit)
    }
}

extension Color {
    static let pin = Color(red: 0.96, green: 0.16, blue: 0.18)
}
