import SwiftUI

struct SearchPanel: View {
    let app: AppModel
    @State private var search = PlaceSearch()
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(app.settingSpot?.prompt ?? "Search a place or address", text: $text)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isFocused)
                    .onSubmit { if let first = search.results.first { pick(first) } }
                    .onExitCommand { clear() }
                if search.isSearching {
                    ProgressView().controlSize(.small)
                } else if !text.isEmpty || app.settingSpot != nil {
                    Button("Clear", systemImage: "xmark.circle.fill", action: clear)
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10).frame(height: 36)
            ForEach(search.results) { place in
                PlaceRow(place: place) { pick(place) }
            }
            if let spot = app.settingSpot, text.isEmpty {
                HStack(spacing: 8) { SpotIcon(spot: spot, size: 24); Text("Search, or click the map.") }
                    .foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 8)
            } else if text.isEmpty {
                PlacesList(store: app.places, selected: app.selected) { spot in
                    app.settingSpot = spot
                    isFocused = true
                } onPick: { pick($0) }
            }
            if let message = search.message {
                Text(message).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 8)
            }
        }
        .padding(5)
        .frame(width: 300)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .animation(.smooth(duration: 0.2), value: search.results)
        .task(id: text) { await search.search(text) }
        .background {
            Button("Search") { isFocused = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true)
        }
    }

    private func pick(_ place: Place) {
        app.select(place)
        clear()
    }

    private func clear() {
        text = ""
        isFocused = false
        app.settingSpot = nil
    }
}

/// The connected iPhone. With several, it is also how to switch between them.
struct PhoneBadge: View {
    let app: AppModel

    var body: some View {
        let others = app.phones.filter(\.isConnected)
        Group {
            if others.count > 1 {
                Menu {
                    ForEach(others) { phone in Button(phone.name) { app.choose(phone) } }
                } label: { label }
                    .menuStyle(.button).buttonStyle(.plain)
                    .disabled(app.isBusy || app.isWorking)
            } else {
                label
            }
        }
        .padding(.horizontal, 14).frame(height: 34)
        .glassEffect(.regular, in: .capsule)
    }

    private var label: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(app.statusText).fontWeight(.medium).lineLimit(1)
        }
        .animation(.smooth(duration: 0.3), value: app.status)
    }

    private var color: Color { app.status.readyPhone == nil ? .attention : .ready }
}

struct ControlCard: View {
    let app: AppModel
    private var flight: FlightModel { app.flight }

    var body: some View {
        VStack(spacing: 12) {
            if let notice = app.notice {
                NoticeCard(app: app, notice: notice)
                    .id(notice)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let trip = app.route.trip, !flight.isMoving {
                TripCard(app: app, trip: trip)
            } else if app.route.isPlanning, !flight.isMoving {
                RoutePlanCard(app: app, route: app.route)
            } else {
                main
            }
        }
        .animation(.smooth(duration: 0.3), value: title)
        .animation(.smooth(duration: 0.3), value: app.route.isPlanning)
        .animation(.smooth(duration: 0.3), value: app.route.trip)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: app.notice)
    }

    private var main: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(symbolTint)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).contentTransition(.opacity)
                Text(detail).font(.callout).foregroundStyle(.secondary).contentTransition(.opacity)
            }
            .lineLimit(1)
            .frame(width: 250, alignment: .leading)
            if let place = app.savable {
                let isSaved = app.places.isSaved(place)
                Button(isSaved ? "Remove from Saved" : "Save Place", systemImage: isSaved ? "star.fill" : "star") {
                    app.places.toggleSaved(place)
                }
                .labelStyle(.iconOnly).buttonStyle(.plain).font(.title2)
                .foregroundStyle(isSaved ? Color.attention : .secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 32, height: 32).contentShape(.rect)
                .help(isSaved ? "Remove from Saved" : "Save this place")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
            Button("Route") { app.planRoute() }
                .buttonStyle(.glass)
                .disabled(!app.canPlanRoute)
                .help("Move the \(app.device) from one place to another")
            Button("Reset") { app.reset() }
                .buttonStyle(.glass)
                .disabled(!app.canReset)
                .help("Go back to the real location")
            Button("Set Location") { app.setLocation() }
                .buttonStyle(.glassProminent).tint(.pretend)
                .disabled(!app.canSet)
        }
        .controlSize(.extraLarge)
        .padding(.horizontal, 20).padding(.vertical, 14)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    private var symbol: String {
        if flight.isMoving { return flight.destination?.isHome ?? true ? "location.fill" : "mappin" }
        return app.selected != nil ? "mappin.and.ellipse" : flight.isHome ? "location.fill" : "mappin"
    }

    private var symbolTint: Color {
        flight.isMoving ? Color.marker(flight.destination) : app.selected != nil ? .pin : Color.marker(flight.current)
    }

    private var title: String {
        if flight.isMoving {
            if app.notice == .unsure { return "Not sure it worked" }
            if flight.isHovering { return "Waiting for your \(app.device)" }
            return flight.destination?.isHome ?? true ? "Going back to your real location" : "Going to \(flight.destination?.name ?? "")"
        }
        if let selected = app.selected { return selected.name }
        return flight.isHome ? "Your \(app.device) is at its real location" : "Your \(app.device) is set to \(flight.current?.name ?? "")"
    }

    private var detail: String {
        if flight.isMoving { return flight.destination?.detail ?? "Waiting for your \(app.device)" }
        if let selected = app.selected { return selected.detail }
        return flight.isHome ? "Search or click the map to pick a place" : flight.current?.detail ?? ""
    }
}

private struct NoticeCard: View {
    let app: AppModel
    let notice: AppModel.Notice

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: notice.symbol).font(.title2).foregroundStyle(notice.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title(app.device)).font(.headline)
                Text(notice.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 380, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            if app.canTryAgain {
                Button("Try Again") { app.tryAgain() }.buttonStyle(.glass).controlSize(.large)
            }
            if notice != .unsure {
                Button("Dismiss", systemImage: "xmark") { app.notice = nil }
                    .labelStyle(.iconOnly).buttonStyle(.plain).padding(4).contentShape(.rect)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .glassEffect(.regular.tint(notice.tint.opacity(0.22)), in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .contain)
    }
}
