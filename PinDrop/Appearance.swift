import SwiftUI

/// Light, dark, or whatever the Mac uses.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "Match Mac", light = "Light", dark = "Dark"

    static let key = "appearance"
    var id: Self { self }

    /// Covers the window, the menu bar panel and the quit reminder.
    func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// A bare bulb tucked into the top of the window. It comes down under the pointer.
/// Pull its chain: on is light, off is dark.
struct LampSwitch: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDown = false
    @State private var isNear = false
    @State private var tuckAway: Task<Void, Never>?
    @State private var pull = 0.0
    @State private var swings = 0
    @State private var wasDragged = false

    private static let longest = 24.0

    var body: some View {
        let isOn = colorScheme == .light
        // A button, so a click also works while another app is in front.
        Button { if !wasDragged { tug() } } label: {
            LampArt(isOn: isOn, isDown: isDown, pull: pull)
                .keyframeAnimator(initialValue: 0.0, trigger: swings) { view, angle in
                    view.rotationEffect(.degrees(angle), anchor: .top)
                } keyframes: { _ in
                    SpringKeyframe(4, duration: 0.16)
                    SpringKeyframe(-2.6, duration: 0.3)
                    SpringKeyframe(1.3, duration: 0.3)
                    SpringKeyframe(0, duration: 0.4)
                }
                // Just the lamp itself, so the map around it stays clickable.
                .contentShape(LampArt.touchArea(isDown: isDown))
        }
        .buttonStyle(.plain)
        .onContinuousHover { phase in
            // Hovering reports the whole frame, so check that the pointer is on the lamp.
            var isOver = false
            if case .active(let point) = phase { isOver = LampArt.touchArea(isDown: isDown).contains(point) }
            guard isOver != isNear else { return }
            isNear = isOver
            tuckAway?.cancel()
            if isOver { return move(down: true) }
            // A short wait, so a small slip of the pointer doesn't send it away.
            tuckAway = Task {
                try? await Task.sleep(for: .seconds(0.4))
                if !Task.isCancelled { move(down: false) }
            }
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 4)
                .onChanged {
                    wasDragged = true
                    pull = min(max($0.translation.height, 0), Self.longest)
                }
                .onEnded { _ in
                    release(switches: pull > Self.longest / 2)
                    // The button may still get this same release as a click.
                    Task {
                        try? await Task.sleep(for: .seconds(0.05))
                        wasDragged = false
                    }
                }
        )
        .help(isOn ? "Pull for dark mode" : "Pull for light mode")
        .accessibilityRepresentation {
            Toggle("Lamp, light mode", isOn: Binding { isOn } set: { _ in tug() })
        }
    }

    private func move(down: Bool) {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: down ? 0.35 : 0)) { isDown = down }
    }

    private func tug() {
        guard !reduceMotion else { return release(switches: true) }
        withAnimation(.easeOut(duration: 0.13)) { pull = Self.longest * 0.75 }
        // Not the animation's completion: macOS pauses animations in hidden windows.
        Task {
            try? await Task.sleep(for: .seconds(0.14))
            release(switches: true)
        }
    }

    private func release(switches: Bool) {
        if switches {
            appearance = colorScheme == .dark ? .light : .dark
            if !reduceMotion { swings += 1 }
        }
        withAnimation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.55)) { pull = 0 }
    }
}

/// A bulb in a dark metal socket, with a bead chain at its side.
struct LampArt: View {
    let isOn: Bool
    /// When false, only the bottom of the bulb and the end of the chain show.
    var isDown = true
    var pull = 0.0

    static let size = CGSize(width: 96, height: 150)

    /// Where the pointer counts as on the lamp: the chain and the bulb, with a few points to spare.
    static func touchArea(isDown: Bool) -> Path {
        Path(CGRect(x: 13, y: 0, width: 60, height: isDown ? 114 : 26))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Circle()
                .fill(RadialGradient(colors: [Color(red: 1, green: 0.80, blue: 0.38).opacity(0.75), Color(red: 1, green: 0.76, blue: 0.35).opacity(0)],
                                     center: .center, startRadius: 14, endRadius: 46))
                .frame(width: 92, height: 92).offset(y: 34)
                .opacity(isOn ? 1 : 0)
            bulb.frame(width: 42, height: 54).offset(y: 48)
            Capsule().fill(Color(white: isOn ? 0.42 : 0.60)).frame(width: 3, height: 20)
            chain
            socket.offset(y: 14)
        }
        .offset(y: isDown ? 0 : -86)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
    }

    private var bulb: some View {
        ZStack {
            Bulb().fill(LinearGradient(colors: isOn ? [Color(red: 1, green: 0.90, blue: 0.66), Color(red: 1, green: 0.985, blue: 0.93)] : [Color(white: 0.62).opacity(0.75), Color(white: 0.80).opacity(0.55)],
                                       startPoint: .top, endPoint: .bottom))
            // The cold wire shows only while the bulb is off.
            Path { $0.addLines([CGPoint(x: 17, y: 6), CGPoint(x: 13, y: 27), CGPoint(x: 18, y: 23), CGPoint(x: 21, y: 28), CGPoint(x: 24, y: 23), CGPoint(x: 29, y: 27), CGPoint(x: 25, y: 6)]) }
                .stroke(Color(white: 0.25).opacity(0.7), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                .opacity(isOn ? 0 : 1)
            Bulb().stroke(isOn ? Color(red: 0.93, green: 0.70, blue: 0.32).opacity(0.7) : .white.opacity(0.45), lineWidth: 1)
        }
        .shadow(color: Color(red: 1, green: 0.74, blue: 0.28).opacity(isOn ? 0.9 : 0), radius: 7)
    }

    private var socket: some View {
        let steel = LinearGradient(stops: [.init(color: Color(red: 0.13, green: 0.15, blue: 0.16), location: 0), .init(color: Color(red: 0.50, green: 0.54, blue: 0.54), location: 0.24),
                                           .init(color: Color(red: 0.19, green: 0.21, blue: 0.22), location: 0.5), .init(color: Color(red: 0.11, green: 0.12, blue: 0.13), location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
        return VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 1.5).fill(steel).frame(width: 9, height: 5)
            UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 9).fill(steel).frame(width: 24, height: 12)
            RoundedRectangle(cornerRadius: 1.5).fill(steel).frame(width: 26, height: 3)
            Rectangle().fill(steel).frame(width: 23, height: 12)
            RoundedRectangle(cornerRadius: 1.5).fill(steel).frame(width: 25, height: 3)
            // Copper collar.
            Rectangle().fill(LinearGradient(colors: [Color(red: 0.45, green: 0.24, blue: 0.13), Color(red: 0.86, green: 0.55, blue: 0.34), Color(red: 0.40, green: 0.20, blue: 0.11)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 21, height: 3)
        }
        .shadow(color: .white.opacity(isOn ? 0 : 0.35), radius: 0.8)
        .overlay(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2).fill(steel).frame(width: 17, height: 4.5).offset(x: -16, y: 13)
        }
    }

    private var chain: some View {
        let gold = LinearGradient(colors: [Color(red: 0.96, green: 0.80, blue: 0.46), Color(red: 0.70, green: 0.49, blue: 0.20)], startPoint: .leading, endPoint: .trailing)
        return VStack(spacing: -1) {
            Beads().stroke(gold, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, dash: [0.1, 3.7])).frame(width: 3, height: 70 + pull)
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 4).fill(gold).frame(width: 8, height: 8)
        }
        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
        .offset(x: -27, y: 31)
    }

    private nonisolated struct Beads: Shape {
        func path(in r: CGRect) -> Path {
            Path { $0.addLines([CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.midX, y: r.maxY)]) }
        }
    }

    private nonisolated struct Bulb: Shape {
        func path(in r: CGRect) -> Path {
            let radius = r.width / 2, center = CGPoint(x: r.midX, y: r.maxY - radius)
            return Path { p in
                p.move(to: CGPoint(x: r.midX - 9, y: r.minY))
                p.addCurve(to: CGPoint(x: r.minX, y: center.y), control1: CGPoint(x: r.midX - 9, y: r.minY + 14), control2: CGPoint(x: r.minX, y: center.y - 13))
                p.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
                p.addCurve(to: CGPoint(x: r.midX + 9, y: r.minY), control1: CGPoint(x: r.maxX, y: center.y - 13), control2: CGPoint(x: r.midX + 9, y: r.minY + 14))
                p.closeSubpath()
            }
        }
    }
}
