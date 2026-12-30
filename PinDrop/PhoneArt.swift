import SwiftUI

extension EnvironmentValues {
    /// What the drawings show.
    @Entry var deviceKind = DeviceKind.iPhone
    @Entry var deviceLook = DeviceLook.usual(.iPhone)
}

/// Our own drawing of an iPhone or iPad. Everything scales from the width of a usual iPhone.
struct PhoneArt<Screen: View>: View {
    var width: CGFloat
    /// 0 is a dark screen, 1 is fully lit.
    var lit: Double
    var glow: Color
    @ViewBuilder var screen: Screen
    @Environment(\.deviceLook) private var look

    var body: some View {
        DeviceBody(look: look, unit: width) {
            ZStack {
                LinearGradient(colors: [glow.mix(with: .white, by: 0.25), glow, glow.mix(with: .black, by: 0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(lit)
                screen
            }
        }
    }
}

private struct DeviceBody<Screen: View>: View, Animatable {
    var look: DeviceLook
    let unit: CGFloat
    @ViewBuilder var screen: Screen

    var animatableData: DeviceLook.Numbers {
        get { look.numbers }
        set { look.numbers = newValue }
    }

    var body: some View {
        let radius = max(0, look.radius * unit), rim = look.rim * unit
        let wide = (look.width - look.side * 2) * unit
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.80 + look.retro * 0.16), Color(white: 0.42 + look.retro * 0.2), Color(white: 0.68 + look.retro * 0.16)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: max(0, radius - rim), style: .continuous)
                .fill(.black)
                .padding(rim)
            ZStack {
                Color(white: 0.07)
                RetroScreen(icon: look.icon * unit, unit: unit).opacity(look.retro)
                screen
            }
            .clipShape(RoundedRectangle(cornerRadius: max(0, look.screenRadius * unit), style: .continuous))
            .padding(.horizontal, look.side * unit).padding(.vertical, look.top * unit)
            UnevenRoundedRectangle(bottomLeadingRadius: wide * 0.055, bottomTrailingRadius: wide * 0.055, style: .continuous)
                .fill(.black)
                .frame(width: wide * 0.5, height: wide * 0.085)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, look.top * unit - 0.5)
                .opacity(look.notch)
            Capsule()
                .fill(.black)
                .frame(width: wide * 0.31, height: wide * 0.094)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, look.top * unit + wide * 0.045)
                .opacity(look.island)
            Capsule()
                .fill(Color(white: 0.32))
                .frame(width: unit * 0.17, height: unit * 0.025)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, look.top * unit * 0.5)
                .opacity(look.speaker)
            homeButton
                .frame(width: max(0, look.button * unit), height: max(0, look.button * unit))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, max(0, (look.top - look.button) / 2 * unit))
                .opacity(min(1, look.button * 12))
        }
        .frame(width: look.width * unit, height: look.height * unit)
    }

    private var homeButton: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [.black, Color(white: 0.24)], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(Color(white: 0.55), lineWidth: max(0.5, unit * 0.009)).opacity(1 - look.retro)
            RoundedRectangle(cornerRadius: look.button * unit * 0.1, style: .continuous)
                .stroke(Color(white: 0.7), lineWidth: max(0.5, unit * 0.01))
                .padding(look.button * unit * 0.32)
                .opacity(look.retro)
        }
    }
}

/// A glossy home screen, drawn from plain colors.
private struct RetroScreen: View {
    let icon: CGFloat
    let unit: CGFloat
    private static let colors: [Color] = [.green, .blue, .orange, .yellow, .red, .cyan, .gray, .indigo, .mint, .brown, .pink, .teal, .purple, .green, .orange, .blue]
    private static let dock: [Color] = [.green, .cyan, .blue, .orange]

    var body: some View {
        Canvas { context, size in
            guard icon > 1 else { return }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.16, green: 0.24, blue: 0.36), Color(red: 0.05, green: 0.07, blue: 0.12)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            let bar = unit * 0.055, dockHeight = icon * 1.5
            context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: bar)), with: .color(.black.opacity(0.55)))
            context.fill(Path(CGRect(x: 0, y: size.height - dockHeight, width: size.width, height: dockHeight)), with: .linearGradient(
                Gradient(colors: [.white.opacity(0.42), .white.opacity(0.14)]),
                startPoint: CGPoint(x: 0, y: size.height - dockHeight), endPoint: CGPoint(x: 0, y: size.height)))
            let gap = (size.width - icon * 4) / 5, row = (size.height - bar - dockHeight) / 4
            func draw(_ color: Color, _ column: Int, _ y: CGFloat) {
                let r = CGRect(x: gap + CGFloat(column) * (icon + gap), y: y, width: icon, height: icon)
                let shape = Path(roundedRect: r, cornerRadius: icon * 0.2)
                context.fill(shape, with: .linearGradient(Gradient(colors: [color.mix(with: .white, by: 0.2), color.mix(with: .black, by: 0.3)]),
                                                          startPoint: r.origin, endPoint: CGPoint(x: r.minX, y: r.maxY)))
                context.drawLayer { shine in
                    shine.clip(to: shape)
                    shine.fill(Path(ellipseIn: CGRect(x: r.minX - icon * 0.3, y: r.minY - icon * 0.62, width: icon * 1.6, height: icon * 1.1)),
                               with: .color(.white.opacity(0.38)))
                }
            }
            for (i, color) in Self.colors.enumerated() { draw(color, i % 4, bar + CGFloat(i / 4) * row + (row - icon) / 2) }
            for (i, color) in Self.dock.enumerated() { draw(color, i, size.height - dockHeight + (dockHeight - icon) / 2) }
        }
    }
}

nonisolated struct Tick: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX + r.width * 0.08, y: r.minY + r.height * 0.55))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.38, y: r.minY + r.height * 0.84))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.93, y: r.minY + r.height * 0.18))
        }
    }
}
