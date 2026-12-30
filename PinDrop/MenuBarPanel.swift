import SwiftUI

/// The small panel under the menu bar icon: pick a saved place or reset, without the window.
struct MenuBarPanel: View {
    let app: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @State private var listHeight = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let trip = app.route.trip, !app.flight.isMoving {
                TripProgress(app: app, trip: trip)
            } else {
                places
            }
            if let notice = app.notice { message(notice) }
            HStack(spacing: 8) {
                if app.route.trip != nil, !app.flight.isMoving {
                    Button { app.stopHere() } label: { Text("Stop Here").frame(maxWidth: .infinity) }
                        .disabled(app.isWorking || app.status.readyPhone == nil)
                }
                Button { app.reset() } label: { Text("Reset").frame(maxWidth: .infinity) }
                    .disabled(!app.canReset || app.isWorking)
                    .help("Go back to the real location")
            }
            .buttonStyle(.glass).controlSize(.large)
            Divider()
            HStack {
                Button("Open PinDrop") { open() }
                Spacer()
                Button("Quit") {
                    dismiss()
                    // After the panel has closed, so it doesn't cover the reset question.
                    Task { NSApp.terminate(nil) }
                }
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 300)
        .environment(\.deviceKind, app.kind)
        .environment(\.deviceLook, app.look)
        .animation(.smooth(duration: 0.25), value: app.notice)
        .animation(.smooth(duration: 0.25), value: app.route.trip)
    }

    private var header: some View {
        HStack(spacing: 12) {
            MapPhone(place: app.flight.current, width: 30, mode: app.route.trip?.mode, isOn: app.status.readyPhone != nil)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).fixedSize(horizontal: false, vertical: true)
                Text(app.statusText).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        let flight = app.flight
        if app.isWorking { return "Waiting for your \(app.device)" }
        if flight.isMoving {
            return flight.destination?.isHome ?? true ? "Going back to your real location" : "Going to \(flight.destination?.name ?? "")"
        }
        if let trip = app.route.trip { return "\(trip.mode.action) to \(trip.to.name)" }
        if app.status.readyPhone == nil { return app.setPlace.map { "May still show \($0.name)" } ?? "Plug in your iPhone or iPad" }
        return flight.isHome ? "At its real location" : "Set to \(flight.current?.name ?? "")"
    }

    private var places: some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(Spot.allCases) { spot in
                    if let place = app.places[spot] {
                        row(place)
                    } else {
                        PlaceRow(place: .empty(spot)) {
                            app.settingSpot = spot
                            open()
                        }
                        .disabled(app.isBusy)
                    }
                }
                ForEach(app.places.saved) { row($0) }
            }
            .onGeometryChange(for: Double.self) { $0.size.height } action: { listHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(listHeight, 320))
        .padding(.horizontal, -6)
    }

    private func row(_ place: Place) -> some View {
        PlaceRow(place: place, symbol: "star.circle.fill", isSelected: app.flight.current?.isSameSpot(as: place) ?? false) {
            app.set(place)
        }
        .disabled(!app.canSetFromMenu)
        .help("Set your \(app.device) to \(place.name)")
    }

    private func message(_ notice: AppModel.Notice) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: notice.symbol).foregroundStyle(notice.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title(app.device)).fontWeight(.medium)
                Text(notice.detail).font(.callout).foregroundStyle(.secondary)
                if app.canTryAgain { Button("Try Again") { app.tryAgain() } }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if notice != .unsure {
                Button("Dismiss", systemImage: "xmark") { app.notice = nil }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).contentShape(.rect)
            }
        }
        .padding(10)
        .background(notice.tint.opacity(0.14), in: .rect(cornerRadius: 12))
    }

    private func open() {
        dismiss()
        openWindow(id: "main")
        NSApp.activate()
    }
}

/// The plane, filled in while a pretend location is set.
struct MenuBarIcon: View {
    let place: Place?

    var body: some View {
        Image(nsImage: place == nil ? Self.outline : Self.filled)
            .accessibilityLabel(place.map { "PinDrop, set to \($0.name)" } ?? "PinDrop")
    }

    private static let outline = draw(isFilled: false)
    private static let filled = draw(isFilled: true)

    private static func draw(isFilled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 17, height: 17), flipped: true) { frame in
            let area = frame.insetBy(dx: 1.4, dy: 1.6)
            func path(_ points: [(Double, Double)]) -> NSBezierPath {
                let path = NSBezierPath()
                for (i, p) in points.enumerated() {
                    let point = NSPoint(x: area.minX + p.0 * area.width, y: area.minY + p.1 * area.height)
                    if i == 0 { path.move(to: point) } else { path.line(to: point) }
                }
                path.lineJoinStyle = .round
                path.lineWidth = 1.3
                return path
            }
            let plane = path([(0, 0.19), (0.38, 0), (0.5, 0.15), (0.62, 0), (1, 0.19), (0.5, 1)])
            plane.close()
            NSColor.black.set()
            plane.stroke()
            if isFilled {
                plane.fill()
                NSGraphicsContext.current?.compositingOperation = .clear
            }
            let fold = path([(0.5, 0.15), (0.5, isFilled ? 0.8 : 1)])
            fold.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
