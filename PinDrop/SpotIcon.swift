import SwiftUI

/// PinDrop's own drawings for Home and Work. Everything scales from the size.
struct SpotIcon: View {
    let spot: Spot
    var size: Double

    var body: some View {
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / 100, y: canvas.height / 100)
            switch spot {
            case .home: Self.mansion(&context)
            case .work: Self.laptop(&context)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static func shape(_ points: [(Double, Double)]) -> Path {
        Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }); $0.closeSubpath() }
    }

    private static func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous)
    }

    private static func mansion(_ context: inout GraphicsContext) {
        let wall = Color(red: 1, green: 0.95, blue: 0.86), shade = Color(red: 0.93, green: 0.84, blue: 0.72)
        let roof = Color(red: 0.36, green: 0.44, blue: 0.80), roofLight = Color(red: 0.50, green: 0.58, blue: 0.93)
        let light = Color(red: 1, green: 0.76, blue: 0.24)
        // Lawn and wings.
        context.fill(box(0, 84, 100, 11, 5.5), with: .color(Color(red: 0.36, green: 0.76, blue: 0.42)))
        context.fill(box(7, 44, 86, 43), with: .color(shade))
        context.fill(shape([(2, 47), (12, 29), (88, 29), (98, 47)]), with: .color(roof))
        // The tall middle, with its pointed roof.
        context.fill(box(29, 36, 42, 51), with: .color(wall))
        context.fill(shape([(22, 39), (50, 6), (78, 39)]), with: .color(roofLight))
        context.fill(Path(ellipseIn: CGRect(x: 44, y: 22, width: 12, height: 12)), with: .color(light))
        for x in [12.5, 74.5] { context.fill(box(x, 55, 13, 17, 3), with: .color(light)) }
        for x in [33.5, 57.5] { context.fill(box(x, 45, 9, 11, 2), with: .color(light)) }
        context.fill(Path { p in
            p.move(to: CGPoint(x: 41, y: 87))
            p.addLine(to: CGPoint(x: 41, y: 69))
            p.addArc(center: CGPoint(x: 50, y: 69), radius: 9, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: 59, y: 87))
            p.closeSubpath()
        }, with: .color(.pin))
    }

    private static func laptop(_ context: inout GraphicsContext) {
        context.fill(box(11, 14, 78, 58, 8), with: .color(Color(white: 0.78)))
        context.fill(box(13.5, 16.5, 73, 53, 6), with: .color(Color(white: 0.12)))
        context.fill(box(17, 20, 66, 46, 3.5), with: .linearGradient(
            Gradient(colors: [Color(red: 0.16, green: 0.62, blue: 1), Color(red: 0.49, green: 0.33, blue: 0.98), Color(red: 0.98, green: 0.30, blue: 0.62)]),
            startPoint: CGPoint(x: 16, y: 18), endPoint: CGPoint(x: 84, y: 68)))
        // </>
        let code = Path { p in
            p.addLines([CGPoint(x: 37, y: 33), CGPoint(x: 27, y: 43), CGPoint(x: 37, y: 53)])
            p.addLines([CGPoint(x: 63, y: 33), CGPoint(x: 73, y: 43), CGPoint(x: 63, y: 53)])
            p.addLines([CGPoint(x: 54, y: 30), CGPoint(x: 46, y: 56)])
        }
        context.stroke(code, with: .color(.white), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
        context.fill(shape([(1, 72), (99, 72), (94, 84), (6, 84)]), with: .linearGradient(
            Gradient(colors: [Color(white: 0.95), Color(white: 0.66)]), startPoint: CGPoint(x: 0, y: 72), endPoint: CGPoint(x: 0, y: 84)))
        context.fill(box(40, 72, 20, 4.5, 2), with: .color(Color(white: 0.55)))
    }
}
