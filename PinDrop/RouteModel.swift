import MapKit
import SwiftUI

/// Planning a route, and following the iPhone along it.
@Observable
final class RouteModel {
    enum Field { case from, to }
    enum PlanState: Equatable { case incomplete, loading, ready(RoutePlan), failed(String) }

    private(set) var isPlanning = false
    private(set) var from: Place?
    private(set) var to: Place?
    /// The end that the next chosen place fills.
    var picking = Field.to
    var mode = TravelMode.drive { didSet { if mode != oldValue { replan() } } }
    private(set) var state = PlanState.incomplete

    private(set) var trip: RoutePlan?
    /// An estimate from the clock: the iPhone does not report how far it is.
    private(set) var position: CLLocationCoordinate2D?
    private(set) var elapsed = 0.0

    @ObservationIgnored var onPlan: ((RoutePlan) -> Void)?
    @ObservationIgnored var onArrive: ((RoutePlan) -> Void)?
    @ObservationIgnored private var started = Date.now
    @ObservationIgnored private var planning: Task<Void, Never>?
    @ObservationIgnored private var following: Task<Void, Never>?

    var plan: RoutePlan? { if case .ready(let plan) = state { plan } else { nil } }
    /// The path to draw.
    var shown: RoutePlan? { trip ?? (isPlanning ? plan : nil) }

    // MARK: Planning

    func begin(from: Place?, to: Place?) {
        self.from = from
        self.to = to
        picking = to == nil || from != nil ? .to : .from
        isPlanning = true
        replan()
    }

    func fill(_ place: Place) {
        if picking == .from { from = place } else { to = place }
        if from == nil { picking = .from } else if to == nil { picking = .to }
        replan()
    }

    /// The real location can arrive after the card is opened.
    func offerStart(_ place: Place) {
        guard isPlanning, from == nil, !(to?.isSameSpot(as: place) ?? false) else { return }
        from = place
        picking = .to
        replan()
    }

    /// Swaps in the address once it is known, without planning again.
    func rename(_ pin: Place, to named: Place) {
        func renamed(_ place: Place) -> Place { place == pin ? named : place }
        from = from.map(renamed)
        to = to.map(renamed)
        if case .ready(var plan) = state {
            plan.from = renamed(plan.from)
            plan.to = renamed(plan.to)
            state = .ready(plan)
        }
    }

    func swap() {
        (from, to) = (to, from)
        if from == nil { picking = .from } else if to == nil { picking = .to }
        replan()
    }

    func close() {
        planning?.cancel()
        isPlanning = false
        state = .incomplete
    }

    private func replan() {
        planning?.cancel()
        guard isPlanning, let from, let to else { state = .incomplete; return }
        guard !from.isSameSpot(as: to) else { state = .failed("The start and end are the same place."); return }
        state = .loading
        let mode = mode
        planning = Task {
            do throws(RoutePlanner.Problem) {
                var plan = try await RoutePlanner.plan(from: from, to: to, mode: mode)
                guard !Task.isCancelled else { return }
                // The address of a pin may have arrived in the meantime.
                plan.from = self.from ?? from
                plan.to = self.to ?? to
                state = .ready(plan)
                onPlan?(plan)
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error.message)
            }
        }
    }

    // MARK: Moving

    func start(_ plan: RoutePlan, at date: Date = .now) {
        close()
        started = date
        trip = plan
        update(date)
        following?.cancel()
        following = Task {
            while !Task.isCancelled, trip != nil {
                try? await Task.sleep(for: .seconds(0.1))
                guard !Task.isCancelled else { return }
                update(.now)
            }
        }
    }

    func update(_ now: Date) {
        guard let trip else { return }
        elapsed = min(trip.duration, max(0, now.timeIntervalSince(started)))
        position = trip.position(after: elapsed)
        if elapsed >= trip.duration { onArrive?(trip) }
    }

    func end() {
        following?.cancel()
        trip = nil
        position = nil
        elapsed = 0
    }

    /// The spot the iPhone has reached.
    var placeNow: Place? {
        guard trip != nil, let position else { return nil }
        return Place(name: "a spot on the way", detail: Place.text(position.latitude, position.longitude), coordinate: position)
    }
}
