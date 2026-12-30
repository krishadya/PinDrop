import MapKit
import SwiftUI

/// Joins the real iPhone to what is on screen.
@Observable
final class AppModel {
    enum Notice: Hashable {
        case unplugged(String), failed(String), unsure, routeStopped, resetSent
    }

    private enum Change {
        case place(Place), route(RoutePlan), reset
        var end: Place? { switch self { case .place(let place): place; case .route(let plan): plan.to; case .reset: nil } }
    }

    private(set) var phones: [Phone] = []
    /// Also look for devices over Wi-Fi, not only on a cable.
    var usesWiFi: Bool {
        didSet {
            guard usesWiFi != oldValue else { return }
            store.set(usesWiFi, forKey: "usesWiFi")
            update(everyPhone)
        }
    }
    var canUseWiFi: Bool { devices.canUseWiFi }
    /// Switching could cut off a trip or a change on its way.
    var canChangeLink: Bool { !isBusy && !isWorking }
    private(set) var status = PhoneStatus.looking
    private(set) var isWorking = false
    /// The kind of device last connected, for naming and drawing it.
    private(set) var kind = DeviceKind.iPhone
    private(set) var look = DeviceLook.usual(.iPhone)
    var device: String { kind.rawValue }
    var notice: Notice?
    /// Why Apple's support file couldn't be loaded, when Xcode isn't there to do it.
    private(set) var setupProblem: String?
    /// The place picked on the map, not yet sent.
    private(set) var selected: Place?
    let flight = FlightModel()
    let places: PlacesStore
    let route = RouteModel()
    /// Home or Work, while its address is being chosen.
    var settingSpot: Spot?
    /// The map has been shown, so a reopened window skips the opening.
    @ObservationIgnored var hasShownMap = false

    @ObservationIgnored private let devices: DeviceService
    @ObservationIgnored private let locations = LocationService()
    @ObservationIgnored private let store: UserDefaults
    /// Everything the Mac found, with what the chosen connection leaves out.
    @ObservationIgnored private var everyPhone: [Phone] = []
    @ObservationIgnored private var chosenID: String?
    @ObservationIgnored private var adoptedID: String?
    /// The last place the iPhone accepted. Nil means its real location.
    @ObservationIgnored private var actual: Place?
    @ObservationIgnored private var lastRequest = Change.reset
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var request = 0
    @ObservationIgnored private var setup: Task<Void, Never>?

    init(devices: DeviceService, places: PlacesStore, store: UserDefaults = .standard) {
        self.devices = devices
        self.places = places
        self.store = store
        usesWiFi = store.object(forKey: "usesWiFi") == nil || store.bool(forKey: "usesWiFi")
        route.onPlan = { [flight] in flight.show($0.points) }
        route.onArrive = { [weak self] in self?.arrive($0) }
    }

    var canSet: Bool { status.readyPhone != nil && selected != nil && !isBusy }
    /// The iPhone is flying or travelling, so nothing can be picked.
    var isBusy: Bool { flight.isMoving || route.trip != nil }
    var canPlanRoute: Bool { !isBusy && !route.isPlanning && !isWorking }
    var canStartRoute: Bool { status.readyPhone != nil && route.plan != nil && !isBusy && !isWorking }
    /// Reset also works when the app thinks nothing is set, in case the iPhone was changed earlier.
    var canReset: Bool { status.readyPhone != nil && !(flight.isMoving && flight.destination?.isHome ?? true) }

    /// The place the star on the card saves.
    var savable: Place? {
        guard !isBusy, let place = selected ?? flight.current, !place.isHome, place.spot == nil else { return nil }
        return place
    }
    /// Where the iPhone was left, if that is not its real location. A change still on its way counts too.
    var setPlace: Place? { isWorking ? lastRequest.end ?? actual : actual }

    // MARK: The iPhone

    func watch() async {
        while !Task.isCancelled {
            do {
                update(try await devices.phones())
            } catch {
                // A single slow answer says nothing about the phone, so keep the last one.
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func choose(_ phone: Phone) {
        chosenID = phone.id
        update(everyPhone)
    }

    private func update(_ all: [Phone]) {
        everyPhone = all
        let found = DeviceService.usable(all, overWiFi: usesWiFi)
        phones = found
        let connected = found.filter(\.isConnected)
        let phone = connected.first { $0.id == chosenID } ?? connected.first { PhoneStatus($0).readyPhone != nil } ?? connected.first
        let new = PhoneStatus(phone)
        if case .needsSupportFile(let phone) = new { setUp(phone) }
        guard new != status else { return }
        status = new
        if let phone { kind = phone.kind; look = phone.look }
        if let phone = new.readyPhone {
            if case .unplugged = notice { notice = nil }
            adopt(phone)
        } else if new == .notConnected, let actual {
            notice = .unplugged(actual.name)
        }
    }

    private func setUp(_ phone: Phone) {
        guard setup == nil else { return }
        setup = Task {
            do throws(Devicectl.Failure) {
                try await SupportFile.load(onto: phone.id)
                setupProblem = nil
            } catch {
                setupProblem = if case .refused(let reason) = error { reason } else { "Your \(device) took too long to answer." }
                try? await Task.sleep(for: .seconds(8))
            }
            setup = nil
        }
    }

    /// Picks up where this iPhone was left, because it can keep its location after PinDrop closes.
    private func adopt(_ phone: Phone) {
        guard adoptedID != phone.id, !isBusy else { return }
        adoptedID = phone.id
        chosenID = phone.id
        actual = store.data(forKey: key(phone)).flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
        flight.place(at: actual)
    }

    private func key(_ phone: Phone) -> String { "place-\(phone.id)" }

    private func remember(_ place: Place?, on phone: Phone) {
        actual = place
        store.set(place.flatMap { try? JSONEncoder().encode($0) }, forKey: key(phone))
    }

    // MARK: Choosing a place

    func select(_ place: Place?, moveMap: Bool = true) {
        guard !isBusy else { return }
        var place = place
        if let spot = settingSpot, let picked = place {
            settingSpot = nil
            place = places.set(spot, to: picked)
            if picked.name == Place.pinName { findAddress(of: picked, for: spot) }
        }
        if route.isPlanning, let place {
            route.fill(place)
            if route.plan == nil, route.from == nil || route.to == nil, moveMap { flight.look(at: place.coordinate) }
            if place.name == Place.pinName { findName(of: place) }
            return
        }
        selected = place
        flight.next = place
        if let place {
            if notice == .resetSent { notice = nil }
            if moveMap { flight.look(at: place.coordinate) }
            if place.name == Place.pinName { findName(of: place) }
        }
    }

    func drop(at coordinate: CLLocationCoordinate2D) {
        guard !isBusy else { return }
        let pin = Place(name: Place.pinName, detail: Place.text(coordinate.latitude, coordinate.longitude), coordinate: coordinate)
        select(pin, moveMap: false)
    }

    private func findName(of pin: Place) {
        Task {
            guard let named = await PlaceSearch.name(pin) else { return }
            route.rename(pin, to: named)
            guard selected == pin else { return }
            selected = named
            flight.next = named
        }
    }

    private func findAddress(of pin: Place, for spot: Spot) {
        Task {
            guard let named = await PlaceSearch.name(pin), places[spot]?.isSameSpot(as: pin) ?? false else { return }
            let kept = places.set(spot, to: named)
            if selected?.isSameSpot(as: pin) ?? false { selected = kept }
        }
    }

    // MARK: Routes

    func planRoute() {
        guard canPlanRoute else { return }
        let end = selected
        select(nil)
        notice = nil
        route.begin(from: flight.current ?? flight.home, to: end)
    }

    func startRoute() {
        guard canStartRoute, let plan = route.plan, let phone = status.readyPhone else { return }
        send(.route(plan), to: phone)
    }

    /// Keeps the iPhone where it is along the route.
    func stopHere() {
        guard let place = route.placeNow, let phone = status.readyPhone, !isWorking else { return }
        send(.place(place), to: phone)
    }

    private func findName(ofStop stop: Place) {
        Task {
            guard let named = await PlaceSearch.name(stop), !isBusy, !isWorking, actual == stop, let phone = status.readyPhone else { return }
            remember(named, on: phone)
            flight.place(at: named, movesMap: false)
        }
    }

    private func arrive(_ plan: RoutePlan) {
        // A stop or reset is on its way, so its answer decides where the iPhone is.
        guard !isWorking, !flight.isMoving else { return }
        route.end()
        flight.place(at: plan.to, movesMap: false, bounces: true)
    }

    // MARK: Changing the location

    var canSetFromMenu: Bool { status.readyPhone != nil && !isBusy && !isWorking }

    /// Picks and sets in one step, for the menu bar.
    func set(_ place: Place) {
        guard canSetFromMenu else { return }
        settingSpot = nil
        route.close()
        select(place, moveMap: false)
        setLocation()
    }

    func setLocation() {
        guard canSet, let selected, let phone = status.readyPhone else { return }
        flight.go(to: selected)
        send(.place(selected), to: phone)
    }

    func reset() {
        guard canReset, let phone = status.readyPhone else { return }
        select(nil)
        route.close()
        if let now = route.placeNow { flight.place(at: now, movesMap: false) }
        flight.go(to: flight.home)
        send(.reset, to: phone)
    }

    /// Resets, then waits for the iPhone's answer and the flight home. Returns false if it failed.
    func resetAndWait() async -> Bool {
        guard let phone = status.readyPhone else { return false }
        if canReset {
            reset()
        } else if !isWorking {
            send(.reset, to: phone)
        }
        while isWorking { try? await Task.sleep(for: .seconds(0.05)) }
        guard actual == nil, notice == .resetSent else { return false }
        // The flight takes at most a few seconds. Never let a drawing hold up quitting.
        for _ in 0..<80 where flight.isMoving { try? await Task.sleep(for: .seconds(0.05)) }
        try? await Task.sleep(for: .seconds(0.6))
        return true
    }

    func tryAgain() {
        guard let phone = status.readyPhone else { return }
        switch lastRequest {
        case .place where route.trip != nil: return stopHere()
        case .place(let place) where route.trip == nil: flight.go(to: place)
        case .reset: flight.go(to: flight.home)
        default: break
        }
        send(lastRequest, to: phone)
    }

    /// Sends one change at a time. A newer request waits for the older one, then replaces it.
    private func send(_ change: Change, to phone: Phone) {
        request += 1
        let mine = request
        let earlier = work
        lastRequest = change
        notice = nil
        isWorking = true
        work = Task {
            await earlier?.value
            guard mine == request else { return }
            var problem: Devicectl.Failure?
            do throws(Devicectl.Failure) {
                switch change {
                case .place(let place): try await locations.set(place.coordinate, on: phone)
                case .route(let plan): try await locations.follow(plan, on: phone)
                case .reset: try await locations.reset(phone)
                }
                remember(change.end, on: phone)
                // Home and Work have their own rows, and a stop halfway is not a place anyone picked.
                if let place = change.end, route.trip == nil, !place.isHome, place.spot == nil { places.addRecent(place) }
            } catch {
                problem = error
                // It may have worked, so remember the place in case the app closes now.
                if error == .timedOut, let place = change.end { remember(place, on: phone) }
            }
            var isLocked = false
            if case .refused = problem { isLocked = await devices.isLocked(phone) }
            guard mine == request else { return }
            isWorking = false
            finish(change, problem, isLocked: isLocked)
            if case .route(let plan) = change, problem == nil { watchRoute(plan, on: phone) }
        }
    }

    private func watchRoute(_ plan: RoutePlan, on phone: Phone) {
        Task {
            guard await !locations.finishRoute(on: phone), route.trip?.id == plan.id, !isWorking, let place = route.placeNow else { return }
            route.end()
            remember(place, on: phone)
            flight.place(at: place, movesMap: false)
            notice = .routeStopped
        }
    }

    /// Without Xcode a route ends when PinDrop does, so the iPhone stays about where it is now.
    func willQuit() {
        guard let phone = status.phone, phone.link == .direct, route.trip != nil, let place = route.placeNow else { return }
        remember(place, on: phone)
    }

    private func finish(_ change: Change, _ problem: Devicectl.Failure?, isLocked: Bool) {
        switch problem {
        case nil:
            if case .route(let plan) = change {
                flight.place(at: plan.from, movesMap: false)
                route.start(plan)
                flight.show(plan.points)
                return
            }
            if route.trip != nil {
                route.end()
                if case .place(let place) = change {
                    flight.place(at: place, movesMap: false, bounces: true)
                    findName(ofStop: place)
                }
            }
            flight.confirm()
            selected = nil
            flight.next = nil
            if case .reset = change { notice = .resetSent }
        case .timedOut:
            // The phone may or may not have changed, so the drawing stays in the air.
            notice = .unsure
        case .missing:
            flight.goBack(to: route.placeNow ?? actual ?? flight.home)
            notice = .failed("PinDrop couldn't reach your \(device). Quit PinDrop and open it again.")
        case .refused(let reason):
            flight.goBack(to: route.placeNow ?? actual ?? flight.home)
            notice = .failed(isLocked ? "Unlock your \(device), then try again." : reason)
        }
    }
}
