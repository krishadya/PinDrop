import SwiftUI

/// Choose a start, an end and how fast to go.
struct RoutePlanCard: View {
    let app: AppModel
    @Bindable var route: RouteModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                field(.from, title: "From", place: route.from)
                Button("Swap start and end", systemImage: "arrow.left.arrow.right") { route.swap() }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28).contentShape(.rect)
                    .help("Swap start and end")
                field(.to, title: "To", place: route.to)
                Button("Close", systemImage: "xmark") { route.close() }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    .frame(width: 28, height: 28).contentShape(.rect)
                    .keyboardShortcut(.cancelAction)
            }
            HStack(spacing: 16) {
                ModePicker(mode: $route.mode)
                summary.frame(maxWidth: .infinity, alignment: .leading)
                Button("Start") { app.startRoute() }
                    .buttonStyle(.glassProminent).tint(.pretend)
                    .disabled(!app.canStartRoute)
            }
            .controlSize(.extraLarge)
        }
        .frame(width: 620)
        .padding(.horizontal, 20).padding(.vertical, 16)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }

    @ViewBuilder private var summary: some View {
        switch route.state {
        case .incomplete:
            Text("Search or click the map").foregroundStyle(.secondary)
        case .loading:
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Finding a route") }.foregroundStyle(.secondary)
        case .ready(let plan):
            if app.isWorking {
                Text("Waiting for your \(app.device)").foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Self.time(plan.duration)).font(.headline)
                    Text(Self.length(plan.distance)).font(.callout).foregroundStyle(.secondary)
                }
            }
        case .failed(let message):
            Text(message).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func field(_ end: RouteModel.Field, title: String, place: Place?) -> some View {
        let isActive = route.picking == end
        return Button { route.picking = end } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    if let spot = place?.spot { SpotIcon(spot: spot, size: 18) }
                    Text(place?.name ?? "Choose a place").font(.headline)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.primary.opacity(0.06), in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).stroke(Color.pretend, lineWidth: isActive ? 2 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help("The next place you pick goes here")
    }

    static func time(_ seconds: Double) -> String {
        guard seconds >= 60 else { return "Under a minute" }
        return Duration.seconds((seconds / 60).rounded() * 60).formatted(.units(allowed: [.days, .hours, .minutes], width: .abbreviated, maximumUnitCount: 2))
    }

    static func length(_ metres: Double) -> String {
        Measurement(value: metres, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }
}

/// Shown while the iPhone is on its way.
struct TripCard: View {
    let app: AppModel
    let trip: RoutePlan

    var body: some View {
        HStack(spacing: 16) {
            ModeIcon(mode: trip.mode, size: 36)
            VStack(alignment: .leading, spacing: 5) {
                Text("\(trip.mode.action) to \(trip.to.name)").font(.headline)
                TripProgress(app: app, trip: trip)
            }
            .lineLimit(1)
            .frame(width: 330, alignment: .leading)
            Button("Stop Here") { app.stopHere() }
                .buttonStyle(.glass)
                .help("Stay at this spot")
            Button("Reset") { app.reset() }
                .buttonStyle(.glass)
                .help("Go back to the real location")
        }
        .disabled(app.isWorking || app.status.readyPhone == nil)
        .controlSize(.extraLarge)
        .padding(.horizontal, 20).padding(.vertical, 14)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
    }
}

struct TripProgress: View {
    let app: AppModel
    let trip: RoutePlan

    var body: some View {
        let part = trip.duration > 0 ? app.route.elapsed / trip.duration : 1
        VStack(alignment: .leading, spacing: 5) {
            ProgressView(value: part).tint(.pretend).accessibilityLabel("Progress")
            Text("\(RoutePlanCard.time(trip.duration * (1 - part))), \(RoutePlanCard.length(trip.distance * (1 - part))) left")
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
