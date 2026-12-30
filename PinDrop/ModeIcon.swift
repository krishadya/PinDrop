import SwiftUI

/// PinDrop's own drawings for the ways to travel: a yellow car, a bike with a basket and a sneaker.
struct ModeIcon: View {
    let mode: TravelMode
    var size: Double

    var body: some View {
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / 100, y: canvas.height / 100)
            switch mode {
            case .drive: Self.car(&context)
            case .bike: Self.bike(&context)
            case .walk: Self.sneaker(&context)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static let tire = Color(red: 0.20, green: 0.22, blue: 0.32), rim = Color(white: 0.90)

    private static func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius, style: .continuous)
    }

    private static func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private static func line(_ points: (Double, Double)...) -> Path {
        Path { $0.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
    }

    private static func pen(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    private static func car(_ context: inout GraphicsContext) {
        let paint = Color(red: 1, green: 0.78, blue: 0.16), shade = Color(red: 0.95, green: 0.58, blue: 0.10)
        let glass = Color(red: 0.42, green: 0.80, blue: 1)
        let cabin = Path { p in
            p.move(to: CGPoint(x: 17, y: 50))
            p.addQuadCurve(to: CGPoint(x: 38, y: 22), control: CGPoint(x: 23, y: 22))
            p.addLine(to: CGPoint(x: 55, y: 22))
            p.addQuadCurve(to: CGPoint(x: 80, y: 50), control: CGPoint(x: 70, y: 23))
            p.closeSubpath()
        }
        context.fill(cabin, with: .color(paint))
        context.fill(Path { p in
            p.move(to: CGPoint(x: 26, y: 47))
            p.addQuadCurve(to: CGPoint(x: 39, y: 29), control: CGPoint(x: 29, y: 29))
            p.addLine(to: CGPoint(x: 44, y: 29))
            p.addLine(to: CGPoint(x: 44, y: 47))
            p.closeSubpath()
            p.move(to: CGPoint(x: 50, y: 29))
            p.addLine(to: CGPoint(x: 54, y: 29))
            p.addQuadCurve(to: CGPoint(x: 70, y: 47), control: CGPoint(x: 64, y: 30))
            p.addLine(to: CGPoint(x: 50, y: 47))
            p.closeSubpath()
        }, with: .color(glass))
        context.fill(box(3, 45, 94, 30, 12), with: .color(paint))
        context.fill(box(3, 64, 94, 11, 5.5), with: .color(shade))
        context.fill(box(88, 50, 9, 9, 4), with: .color(.white))
        context.fill(box(3, 50, 7, 9, 3), with: .color(.pin))
        for x in [26.0, 74] {
            context.fill(circle(x, 75, 13), with: .color(tire))
            context.fill(circle(x, 75, 6), with: .color(rim))
        }
    }

    private static func bike(_ context: inout GraphicsContext) {
        let frame = Color(red: 0.10, green: 0.76, blue: 0.68)
        for x in [23.0, 77] {
            context.stroke(circle(x, 66, 18), with: .color(tire), style: pen(6.5))
            context.stroke(circle(x, 66, 14), with: .color(rim), style: pen(2.5))
        }
        // Basket with a flower.
        context.fill(circle(82, 24, 5.5), with: .color(.pretend))
        context.fill(circle(82, 24, 2.2), with: .color(Color(red: 1, green: 0.86, blue: 0.3)))
        context.fill(box(71, 28, 23, 15, 4), with: .color(Color(red: 0.90, green: 0.60, blue: 0.28)))
        context.stroke(line((75, 35.5), (90, 35.5)), with: .color(Color(red: 0.70, green: 0.42, blue: 0.16)), style: pen(2.5))
        var tubes = line((23, 66), (39, 43), (66, 41), (48, 66), (23, 66))
        tubes.addPath(line((37, 34), (48, 66)))
        tubes.addPath(line((63, 25), (77, 66)))
        context.stroke(tubes, with: .color(frame), style: pen(6))
        context.stroke(line((54, 24), (64, 24)), with: .color(tire), style: pen(6))
        context.stroke(line((29, 32), (44, 32)), with: .color(.pin), style: pen(8))
        context.fill(circle(48, 66, 5.5), with: .color(Color(red: 1, green: 0.78, blue: 0.16)))
    }

    private static func sneaker(_ context: inout GraphicsContext) {
        let upper = Path { p in
            p.move(to: CGPoint(x: 9, y: 70))
            p.addQuadCurve(to: CGPoint(x: 11, y: 28), control: CGPoint(x: 5, y: 46))
            p.addQuadCurve(to: CGPoint(x: 38, y: 27), control: CGPoint(x: 25, y: 43))
            p.addQuadCurve(to: CGPoint(x: 69, y: 50), control: CGPoint(x: 51, y: 45))
            p.addQuadCurve(to: CGPoint(x: 95, y: 72), control: CGPoint(x: 95, y: 53))
            p.closeSubpath()
        }
        context.fill(upper, with: .linearGradient(Gradient(colors: [Color(red: 0.24, green: 0.52, blue: 1), Color(red: 0.52, green: 0.36, blue: 0.98)]),
                                                  startPoint: CGPoint(x: 8, y: 28), endPoint: CGPoint(x: 94, y: 72)))
        // Toe cap, laces and a lightning stripe.
        context.drawLayer { layer in
            layer.clip(to: upper)
            layer.fill(circle(94, 76, 20), with: .color(Color(red: 0.76, green: 0.68, blue: 1)))
        }
        for (x, y) in [(41.0, 33.0), (50, 40.5), (60, 46)] { context.stroke(line((x, y), (x - 6, y + 9)), with: .color(.white), style: pen(4.5)) }
        context.fill(Path { p in
            p.addLines([(27, 45), (17, 59), (26, 59), (20, 71), (38, 54), (29, 54), (34, 45)].map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }, with: .color(Color(red: 1, green: 0.84, blue: 0.22)))
        context.fill(box(4, 69, 93, 15, 7), with: .color(Color(red: 0.92, green: 0.93, blue: 0.97)))
        context.fill(box(4, 77, 93, 8, 4), with: .color(.pretend))
    }
}

/// Drive, Bike or Walk, with a pill that slides to the chosen one.
struct ModePicker: View {
    @Binding var mode: TravelMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(TravelMode.allCases) { choice in
                let isChosen = mode == choice
                Button { mode = choice } label: {
                    HStack(spacing: 6) {
                        ModeIcon(mode: choice, size: 26)
                            .scaleEffect(isChosen && !reduceMotion ? 1.12 : 1)
                        Text(choice.rawValue).fontWeight(isChosen ? .semibold : .regular)
                    }
                    .padding(.horizontal, 12).frame(height: 38)
                    .background {
                        if isChosen {
                            Capsule().fill(Color.pretend.opacity(0.16))
                                .overlay(Capsule().strokeBorder(Color.pretend, lineWidth: 1.5))
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.primary.opacity(0.06), in: .capsule)
        .fixedSize()
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.35), value: mode)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Way to travel")
    }
}
