import AppKit
import SwiftUI

/// Asks about resetting when PinDrop quits while the iPhone still shows a pretend place.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var app: AppModel?
    var showWindow: (() -> Void)?
    private var isDone = false
    private var isResetting = false

    // PinDrop stays in the menu bar when its window is closed.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isDone, let app, let place = app.setPlace else { return .terminateNow }
        guard !isResetting else { return .terminateCancel }
        let canReset = app.status.readyPhone != nil
        let alert = NSAlert()
        alert.messageText = canReset ? "Reset before you go?" : "Your \(app.device) may still show \(place.name)"
        alert.informativeText = canReset
            ? app.route.trip == nil
                ? "Your \(app.device) is still set to \(place.name). It can stay there after PinDrop quits."
                : "Your \(app.device) is on its way to \(place.name). It can keep a pretend location after PinDrop quits."
            : "It isn't connected, so PinDrop can't reset it now. Plug it in to reset it first."
        let art = NSHostingView(rootView: WavingPhone().environment(\.deviceLook, app.look))
        art.frame = NSRect(x: 0, y: 0, width: 228, height: 118)
        alert.accessoryView = art
        if canReset { alert.addButton(withTitle: "Reset and Quit") }
        let quit = alert.addButton(withTitle: canReset ? "Quit Without Resetting" : "Quit Anyway")
        let cancel = alert.addButton(withTitle: "Cancel")
        cancel.keyEquivalent = "\u{1b}"
        // Return should never leave the iPhone somewhere else by accident.
        if !canReset { quit.keyEquivalent = ""; cancel.keyEquivalent = "\r" }
        NSApp.activate()
        let answer = alert.runModal()
        if answer == .alertFirstButtonReturn, canReset {
            resetAndQuit(app)
            return .terminateCancel
        }
        if answer == (canReset ? .alertSecondButtonReturn : .alertFirstButtonReturn) { return .terminateNow }
        showWindow?()
        return .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) { app?.willQuit() }

    private func resetAndQuit(_ app: AppModel) {
        isResetting = true
        // The window shows the flight home, and stays if the reset fails.
        showWindow?()
        Task {
            let worked = await app.resetAndWait()
            isResetting = false
            guard worked else { return }
            isDone = true
            NSApp.terminate(nil)
        }
    }
}

/// An iPhone waving a small flag.
private struct WavingPhone: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = reduceMotion ? 0.4 : context.date.timeIntervalSinceReferenceDate
            let swing = sin(time * 5)
            ZStack(alignment: .bottom) {
                Ellipse().fill(.black.opacity(0.22)).frame(width: 52, height: 10).blur(radius: 4).offset(y: 4)
                PhoneArt(width: 48, lit: 1, glow: .pretend) {
                    Image(systemName: "mappin").font(.system(size: 19, weight: .semibold)).foregroundStyle(.white)
                }
                .rotationEffect(.degrees(swing * 2), anchor: .bottom)
                Flag(time: time)
                    .frame(width: 44, height: 62)
                    .rotationEffect(.degrees(14 + swing * 13), anchor: .bottomLeading)
                    .offset(x: 48, y: -26)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 8)
        }
        .accessibilityHidden(true)
    }
}

private struct Flag: View {
    let time: Double

    var body: some View {
        Canvas { context, size in
            var cloth = Path()
            let steps = 14, height = size.height * 0.46
            func ripple(_ x: Double) -> Double { sin(x * 5 - time * 9) * 2.6 * x }
            for i in 0...steps {
                let x = Double(i) / Double(steps)
                let point = CGPoint(x: 2 + x * (size.width - 4), y: 5 + ripple(x))
                if i == 0 { cloth.move(to: point) } else { cloth.addLine(to: point) }
            }
            for i in (0...steps).reversed() {
                let x = Double(i) / Double(steps)
                cloth.addLine(to: CGPoint(x: 2 + x * (size.width - 4), y: 5 + height + ripple(x)))
            }
            cloth.closeSubpath()
            context.fill(cloth, with: .color(.pin))
            context.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 3.5, height: size.height), cornerRadius: 1.75), with: .color(Color(white: 0.55)))
        }
    }
}
