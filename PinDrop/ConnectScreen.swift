import SwiftUI

/// Plays the plug-in scene. It only ever follows what the Mac has found.
@Observable
final class ConnectionModel {
    enum Stage { case waiting, connecting, needsTrust, needsDeveloperMode, settingUp, ready }

    private(set) var stage = Stage.waiting
    /// Nil until something is plugged in.
    private(set) var phone: Phone?
    /// Until then the picture changes between an old iPhone and an old iPad.
    private(set) var showsPad = false
    var look: DeviceLook { phone?.look ?? (showsPad ? .retroPad : .retroPhone) }
    /// True for a moment after someone tries the drawn cable.
    private(set) var isTeasing = false
    /// 0 is hanging loose, 1 is in the port.
    private(set) var plug = 0.0
    /// How far the glow has travelled along the cable.
    private(set) var glow = 0.0
    private(set) var screen = 0.0
    private(set) var tick = 0.0
    private(set) var bump = 0
    private var target = Stage.waiting
    /// What the Mac has found, before the scene shows it.
    private var found: Phone?
    private var teasing: Task<Void, Never>?
    private var opened: ContinuousClock.Instant?
    private var sequence: Task<Void, Never>?

    func show(_ status: PhoneStatus) {
        // Shows the old device for a moment, even when one was already plugged in.
        let start = opened ?? .now
        opened = start
        let wait = plug > 0 ? 0 : max(0, 1.1 - start.duration(to: .now) / .seconds(1))
        let next: Stage = switch status {
        case .looking, .notConnected: .waiting
        case .checking: .connecting
        case .needsTrust: .needsTrust
        case .needsDeveloperMode: .needsDeveloperMode
        case .needsSupportFile: .settingUp
        case .ready: .ready
        }
        guard next != target || status.phone?.modelName != found?.modelName || status.phone?.isWireless != found?.isWireless else { return }
        target = next
        found = status.phone
        sequence?.cancel()
        if next == .waiting { unplug() } else { sequence = Task { await plugIn(next, after: wait) } }
    }

    private func plugIn(_ next: Stage, after wait: Double) async {
        if wait > 0 { guard await pause(wait) else { return } }
        withAnimation(.spring(duration: 0.8, bounce: 0.15)) { phone = found }
        if plug < 1 {
            withAnimation(.smooth(duration: 0.3)) { stage = .connecting }
            withAnimation(.timingCurve(0.6, 0, 0.3, 1, duration: 0.65)) { plug = 1 }
            guard await pause(0.6) else { return }
            bump += 1
        }
        guard next != .connecting else { return }
        withAnimation(.easeInOut(duration: 0.55)) { glow = next == .ready ? 1 : 0.62 }
        guard await pause(0.5) else { return }
        if next == .ready {
            withAnimation(.smooth(duration: 0.35)) { screen = 1 }
            guard await pause(0.2) else { return }
            withAnimation(.smooth(duration: 0.3)) { stage = .ready }
            withAnimation(.easeOut(duration: 0.35)) { tick = 1 }
        } else {
            withAnimation(.smooth(duration: 0.3)) { stage = next; screen = 0.35; tick = 0 }
        }
    }

    private func unplug() {
        withAnimation(.easeOut(duration: 0.2)) { tick = 0; screen = 0; glow = 0 }
        withAnimation(.spring(duration: 0.7, bounce: 0.35)) { plug = 0 }
        withAnimation(.smooth(duration: 0.3)) { stage = .waiting }
        withAnimation(.spring(duration: 0.8, bounce: 0.15)) { phone = nil; showsPad = false }
    }

    /// Runs for as long as nothing is plugged in.
    func takeTurns() async {
        while true {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled, phone == nil else { return }
            withAnimation(.spring(duration: 0.9, bounce: 0.2)) { showsPad.toggle() }
        }
    }

    /// The drawn cable was pushed against the device. Only a real one connects.
    func bounceOff() {
        bump += 1
        teasing?.cancel()
        teasing = Task {
            withAnimation(.smooth(duration: 0.2)) { isTeasing = true }
            guard await pause(3) else { return }
            withAnimation(.smooth(duration: 0.3)) { isTeasing = false }
        }
    }

    /// Returns false when the sequence was interrupted.
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

struct ConnectScreen: View {
    let status: PhoneStatus
    /// Why the setup failed. It is tried again by itself.
    var problem: String?
    /// Given when there is a choice between the cable and Wi-Fi.
    var link: AppModel?
    let onReady: () -> Void
    @State private var model = ConnectionModel()

    private var tint: Color {
        switch model.stage {
        case .ready: .ready
        case .needsTrust, .needsDeveloperMode: .attention
        default: .real
        }
    }

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            RadialGradient(colors: [tint.opacity(0.28), .clear], center: .init(x: 0.5, y: 0.36), startRadius: 20, endRadius: 460)
            GeometryReader { geo in
                ConnectScene(model: model, tint: tint, size: geo.size)
            }
            VStack(spacing: 8) {
                Spacer()
                Text(title)
                    .font(.largeTitle.bold())
                    .contentTransition(.opacity)
                Text(detail)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .contentTransition(.opacity)
                    .frame(minHeight: 52, alignment: .top)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 560)
            .padding(.bottom, 52)
            // So the cable can be grabbed behind the words.
            .allowsHitTesting(false)
            HStack(spacing: 8) {
                if let link { LinkSwitch(app: link, showsNames: true) }
                WiFiHelpButton(showsTitle: link == nil)
            }
            .opacity(model.stage == .waiting ? 1 : 0)
            .allowsHitTesting(model.stage == .waiting)
            .accessibilityHidden(model.stage != .waiting)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 34)
        }
        .ignoresSafeArea()
        .onChange(of: status, initial: true) { model.show(status) }
        .task(id: model.phone == nil) { await model.takeTurns() }
        .task(id: model.stage) {
            guard model.stage == .ready else { return }
            // Long enough to enjoy the tick.
            try? await Task.sleep(for: .seconds(1.3))
            if !Task.isCancelled { onReady() }
        }
    }

    private var device: String { (model.phone?.kind ?? .iPhone).rawValue }

    private var modelName: String { model.phone?.modelName ?? device }

    private var isWireless: Bool { model.phone?.isWireless ?? false }

    private var looksOnWiFi: Bool { link?.usesWiFi ?? false }

    private var waitingDetail: String {
        if model.isTeasing { return "Nice try! Only a real cable works." }
        if looksOnWiFi { return "Unlock it on the same Wi-Fi as this Mac, or plug it in." }
        if let place = link?.setPlace { return "It may still show \(place.name). Plug it in to reset." }
        return "Connect it to this Mac with a cable, and unlock it."
    }

    private var title: String {
        switch model.stage {
        case .waiting: looksOnWiFi ? "Looking for your iPhone or iPad" : "Plug in your iPhone or iPad"
        case .connecting: "Found your \(modelName)"
        case .needsTrust: "Trust this Mac"
        case .needsDeveloperMode: "Turn on Developer Mode"
        case .settingUp: problem == nil ? "Setting up your \(modelName)" : "Your \(device) isn't set up yet"
        case .ready: "Your \(modelName) is ready"
        }
    }

    private var detail: String {
        switch model.stage {
        case .waiting: waitingDetail
        case .connecting: isWireless ? "Connecting over Wi-Fi. Keep it unlocked." : "Checking that everything is set. Keep it unlocked."
        case .needsTrust: "Unlock your \(device) and tap Trust."
        case .needsDeveloperMode: "On your \(device), open Settings > Privacy & Security > Developer Mode. It will restart."
        case .settingUp: problem.map { "\($0.replacing(", then try again", with: "")) PinDrop will try again by itself." } ?? "This takes about a minute the first time. Keep it plugged in and unlocked."
        case .ready: isWireless ? "Connected over Wi-Fi, so you don't need the cable." : "Pick anywhere in the world."
        }
    }
}

/// A small copy of the question the device asks, with its button pulsing.
private struct TrustPrompt: View {
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: width * 0.09) {
            Text("Trust This Computer?").font(.system(size: width * 0.105, weight: .semibold)).foregroundStyle(.black)
            PhaseAnimator([false, true]) { on in
                Text("Trust").font(.system(size: width * 0.12, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, width * 0.17).padding(.vertical, width * 0.05)
                    .background(Color.real, in: .capsule)
                    .scaleEffect(on && !reduceMotion ? 1.12 : 1)
            } animation: { _ in .smooth(duration: 0.6) }
        }
        .padding(width * 0.09)
        .frame(width: width)
        .background(.white, in: .rect(cornerRadius: width * 0.14))
    }
}

private struct ConnectScene: View {
    let model: ConnectionModel
    let tint: Color
    let size: CGSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var isWireless: Bool { model.phone?.isWireless ?? false }
    /// How far the cable is pulled from where it hangs.
    @State private var hand = CGSize.zero
    @State private var isHeld = false
    @State private var hasBounced = false

    var body: some View {
        let phoneWidth = min(170, size.height * 0.34 - 75)
        let phoneHeight = phoneWidth * 2.05
        let top = size.height * 0.09
        let port = CGPoint(x: size.width / 2, y: top + phoneHeight)
        let scale = phoneWidth / 170

        ZStack {
            CableRig(plug: model.plug, glow: model.glow, hand: hand, grip: isHeld ? 1 : 0, port: port, size: size, scale: scale,
                     tint: tint, sways: model.stage == .waiting && !reduceMotion)
                .gesture(pull(port: port, scale: scale, width: phoneWidth))
                .pointerStyle(model.stage == .waiting ? (isHeld ? .grabActive : .grabIdle) : nil)
                .opacity(isWireless ? 0 : 1)
            if isWireless {
                Image(systemName: "wifi")
                    .font(.system(size: phoneWidth * 0.26, weight: .semibold))
                    .foregroundStyle(tint)
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: model.stage != .ready && !reduceMotion)
                    .position(x: port.x, y: port.y + 46 * scale)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            device(width: phoneWidth)
            .frame(height: phoneHeight, alignment: .bottom)
            .keyframeAnimator(initialValue: 0.0, trigger: model.bump) { [reduceMotion] view, y in
                view.offset(y: reduceMotion ? 0 : y)
            } keyframes: { _ in
                CubicKeyframe(-13, duration: 0.09)
                SpringKeyframe(0, duration: 0.5, spring: .bouncy)
            }
            .position(x: size.width / 2, y: top + phoneHeight / 2)
        }
        .accessibilityHidden(true)
        .onChange(of: model.stage) { if model.stage != .waiting { letGo() } }
    }

    /// The cable follows the pointer, but jumps back from the device.
    private func pull(port: CGPoint, scale: CGFloat, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                guard model.stage == .waiting, !hasBounced else { return }
                if !isHeld { withAnimation(.smooth(duration: 0.15)) { isHeld = true } }
                hand = drag.translation
                let rest = CableRig.rest(port: port, scale: scale)
                let x = rest.x + hand.width, y = rest.y + hand.height
                guard y < port.y + 32 * scale, abs(x - port.x) < (model.look.width * width) / 2 + 14 * scale else { return }
                hasBounced = true
                model.bounceOff()
                withAnimation(.spring(duration: 0.5, bounce: reduceMotion ? 0 : 0.55)) {
                    hand.height = port.y + 105 * scale - rest.y
                }
            }
            .onEnded { _ in letGo() }
    }

    private func letGo() {
        hasBounced = false
        withAnimation(.spring(duration: 0.7, bounce: reduceMotion ? 0 : 0.4)) { hand = .zero; isHeld = false }
    }

    private func device(width phoneWidth: CGFloat) -> some View {
        PhoneArt(width: phoneWidth, lit: model.screen, glow: tint) {
            ZStack {
                if model.stage == .needsDeveloperMode {
                    DeveloperSwitch(width: phoneWidth * 0.36)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
                if model.stage == .needsTrust {
                    TrustPrompt(width: phoneWidth * 0.68)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
                Tick()
                    .trim(from: 0, to: model.tick)
                    .stroke(.white, style: StrokeStyle(lineWidth: phoneWidth * 0.065, lineCap: .round, lineJoin: .round))
                    .frame(width: phoneWidth * 0.42, height: phoneWidth * 0.36)
                    .opacity(model.tick > 0 ? 1 : 0)
            }
        }
        .environment(\.deviceLook, model.look)
        .shadow(color: .black.opacity(0.3), radius: 24, y: 14)
    }
}

/// The cable and its plug, drawn together so they never drift apart.
private struct CableRig: View, Animatable {
    var plug: Double
    var glow: Double
    var hand: CGSize
    /// 1 while someone holds it, which stops it from swaying.
    var grip: Double
    let port: CGPoint
    let size: CGSize
    let scale: CGFloat
    let tint: Color
    let sways: Bool

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<CGSize.AnimatableData, Double>> {
        get { .init(.init(plug, glow), .init(hand.animatableData, grip)) }
        set {
            plug = newValue.first.first; glow = newValue.first.second
            hand.animatableData = newValue.second.first; grip = newValue.second.second
        }
    }

    /// Where the plug hangs when nothing is connected.
    static func rest(port: CGPoint, scale: CGFloat) -> CGPoint { CGPoint(x: port.x - 150 * scale, y: port.y + 72 * scale) }

    var body: some View {
        TimelineView(.animation(paused: !sways)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let sway = sways ? sin(time * 1.5) * 9 * (1 - plug) * (1 - grip) : 0
            // The plug swings sideways first, then pushes up into the port.
            let across = min(1, plug / 0.72)
            let up = max(0, (plug - 0.6) / 0.4)
            let x = port.x - (1 - across) * 150 * scale + sway + hand.width
            let y = port.y + 10 * scale + (1 - up) * 46 * scale + (1 - across) * 16 * scale + hand.height
            // It straightens as it gets under the port.
            let angle = max(-1, min(1, (x - sway - port.x) / (150 * scale))) * 26 + sway * 0.5
            let tail = tailPoint(x: x, y: y, angle: angle)

            ZStack {
                let cable = cablePath(to: tail, angle: angle)
                cable.stroke(Color(white: 0.55), style: StrokeStyle(lineWidth: 11 * scale, lineCap: .round))
                cable.stroke(Color(white: 0.94), style: StrokeStyle(lineWidth: 9 * scale, lineCap: .round))
                cable.trimmedPath(from: 0, to: glow)
                    .stroke(tint, style: StrokeStyle(lineWidth: 9 * scale, lineCap: .round))
                    .shadow(color: tint.opacity(0.8), radius: 10)
                    .opacity(glow > 0.01 ? 1 : 0)
                plugView
                    .rotationEffect(.degrees(angle))
                    .position(x: x, y: y)
            }
            // Wider than it looks, so it is easy to grab.
            .contentShape(Path { p in
                p.addPath(cablePath(to: tail, angle: angle).strokedPath(StrokeStyle(lineWidth: 30 * scale, lineCap: .round)))
                p.addEllipse(in: CGRect(x: x - 46 * scale, y: y - 46 * scale, width: 92 * scale, height: 92 * scale))
            })
        }
    }

    private var plugView: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 3 * scale)
                .fill(LinearGradient(colors: [Color(white: 0.62), Color(white: 0.88), Color(white: 0.6)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 24 * scale, height: 15 * scale)
            RoundedRectangle(cornerRadius: 7 * scale, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.84), .white, Color(white: 0.8)],
                                     startPoint: .leading, endPoint: .trailing))
                .overlay(RoundedRectangle(cornerRadius: 7 * scale, style: .continuous).stroke(Color(white: 0.6), lineWidth: 1))
                .frame(width: 34 * scale, height: 40 * scale)
        }
    }

    private func tailPoint(x: CGFloat, y: CGFloat, angle: Double) -> CGPoint {
        let r = angle * .pi / 180, length = 25 * scale
        return CGPoint(x: x - sin(r) * length, y: y + cos(r) * length)
    }

    private func cablePath(to end: CGPoint, angle: Double) -> Path {
        let r = angle * .pi / 180
        let start = CGPoint(x: -20, y: size.height * 0.69)
        return Path { p in
            p.move(to: start)
            p.addCurve(to: end,
                       control1: CGPoint(x: size.width * 0.2, y: size.height * 0.76),
                       control2: CGPoint(x: end.x - sin(r) * 95 * scale - 20, y: end.y + cos(r) * 95 * scale))
        }
    }
}

/// Shows what to do on the phone by flipping a switch.
private struct DeveloperSwitch: View {
    let width: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PhaseAnimator([false, true]) { on in
            let isOn = on || reduceMotion
            Capsule()
                .fill(isOn ? Color.ready : Color.white.opacity(0.3))
                .frame(width: width, height: width * 0.6)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(.white).padding(width * 0.05)
                }
        } animation: { _ in .smooth(duration: 0.35).delay(0.8) }
    }
}
