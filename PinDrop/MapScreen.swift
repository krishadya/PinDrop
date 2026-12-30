import MapKit
import SwiftUI

struct MapScreen: View {
    let app: AppModel
    @State private var locator = HomeLocator()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    private var flight: FlightModel { app.flight }

    var body: some View {
        ZStack {
            RouteLayer(model: flight)
            StreetMap(app: app, model: flight, reduceMotion: reduceMotion)
            FlyingPhone(model: flight)
            FlightClock(model: flight)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { flight.window = $0 }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) {
            SearchPanel(app: app)
                // Out of the way while the phone crosses the map.
                .opacity(app.isBusy ? 0 : 1)
                .offset(x: app.isBusy && !reduceMotion ? -40 : 0)
                .disabled(app.isBusy)
                .accessibilityHidden(app.isBusy)
                .animation(.smooth(duration: 0.3), value: app.isBusy)
                .padding(.leading, 18).padding(.top, 16)
        }
        .overlay(alignment: .topTrailing) {
            HStack(alignment: .top, spacing: 4) {
                // Hangs from the very top of the window.
                LampSwitch().ignoresSafeArea()
                HStack(spacing: 8) {
                    if app.canUseWiFi { LinkSwitch(app: app) }
                    PhoneBadge(app: app)
                }
                .padding(.top, 2)
            }
            .padding(.trailing, 18)
        }
        .overlay(alignment: .bottom) { ControlCard(app: app).padding(.bottom, 24) }
        .environment(\.deviceKind, app.kind)
        .environment(\.deviceLook, app.look)
        .onAppear {
            flight.isOnScreen = true
            flight.reduceMotion = reduceMotion
            flight.isDark = colorScheme == .dark
            locator.start {
                flight.setHome(.home($0))
                if let current = flight.current { app.route.offerStart(current) }
            }
        }
        .onDisappear { flight.isOnScreen = false }
        .onChange(of: colorScheme) { flight.isDark = colorScheme == .dark }
        .onChange(of: reduceMotion) { flight.reduceMotion = reduceMotion }
    }
}

// Each layer is its own view, so a frame of the flight only redraws the parts that move.

/// Advances the flight once per frame.
private struct FlightClock: View {
    let model: FlightModel

    var body: some View {
        TimelineView(.animation(paused: !model.isFlying)) { context in
            Color.clear.onChange(of: context.date) { _, now in model.tick(now) }
        }
        .allowsHitTesting(false)
    }
}

/// The picture the phone flies across, with the dotted trail on top.
private struct RouteLayer: View {
    let model: FlightModel

    var body: some View {
        ZStack {
            if let map = model.routeMap {
                Color.clear.overlay(alignment: .topLeading) {
                    Image(nsImage: map.image)
                        .resizable()
                        .frame(width: map.frame.width, height: map.frame.height)
                        .offset(x: map.frame.minX, y: map.frame.minY)
                }
                .clipped()
                if let home = model.home { HomeDot().position(map.point(home.coordinate)) }
            }
            RouteTrail(model: model)
        }
        .accessibilityHidden(true)
    }
}

private struct RouteTrail: View {
    let model: FlightModel

    var body: some View {
        let path = Path { $0.addLines(model.trail) }
        ZStack {
            // The white edge keeps the dots clear on any map.
            path.stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round, dash: [0.1, 11]))
            path.stroke(Color.marker(model.destination), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, dash: [0.1, 11]))
        }
        .allowsHitTesting(false)
    }
}

private struct StreetMap: View {
    let app: AppModel
    @Bindable var model: FlightModel
    let reduceMotion: Bool

    var body: some View {
        MapReader { proxy in
            Map(position: $model.street, interactionModes: model.isMoving ? [] : [.pan, .zoom]) {
                if let plan = app.route.shown, !model.isMoving {
                    // The white edge keeps the line clear on any map.
                    MapPolyline(coordinates: plan.points).stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: plan.points).stroke(Color.pretend, style: StrokeStyle(lineWidth: 5.5, lineCap: .round, lineJoin: .round))
                }
                if let home = model.home, !model.isHome || app.route.trip != nil {
                    Annotation("Real location", coordinate: home.coordinate, anchor: .center) { HomeDot() }
                }
                if app.isBusy || app.route.isPlanning, !model.isMoving {
                    let ends = app.route.trip.map { [$0.to] } ?? [app.route.from, app.route.to].compactMap(\.self).filter { $0 != model.current }
                    ForEach(ends) { end in
                        Annotation("", coordinate: end.coordinate, anchor: .bottom) { DroppedPin(name: end.name, falls: !reduceMotion) }
                    }
                }
                if let trip = app.route.trip, let position = app.route.position, !model.isMoving {
                    Annotation("", coordinate: position, anchor: .bottom) { TravellingPhone(trip: trip) }
                } else if let current = model.current, !model.isFlying {
                    Annotation("", coordinate: current.coordinate, anchor: .bottom) {
                        LandedPhone(place: current, bounce: model.landings > 0 && !reduceMotion).id(model.landings)
                    }
                }
                if let selected = app.selected, !model.isMoving {
                    Annotation("", coordinate: selected.coordinate, anchor: .bottom) {
                        DroppedPin(name: selected.name, falls: !reduceMotion)
                            .id("\(selected.latitude) \(selected.longitude)")
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .mapControlVisibility(.hidden)
            .onMapCameraChange(frequency: .continuous) { context in
                guard !model.isFlying else { return }
                model.seenCenter = context.camera.centerCoordinate
                model.seenDistance = context.camera.distance
            }
            .onTapGesture(coordinateSpace: .local) { point in
                if let c = proxy.convert(point, from: .local) { app.drop(at: c) }
            }
        }
        .opacity(model.streetOpacity)
        .allowsHitTesting(!model.isMoving)
    }
}

private struct FlyingPhone: View {
    let model: FlightModel

    var body: some View {
        if model.isFlying {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(.black.opacity(0.35 - model.lift / 86 * 0.17))
                    .frame(width: 34 + model.lift * 0.2, height: 11 + model.lift * 0.07)
                    .blur(radius: 3 + model.lift / 14)
                    .offset(y: 5)
                MapPhone(place: model.destination)
                    .rotationEffect(.degrees(model.bank), anchor: .center)
                    .scaleEffect(1 + model.lift / 86 * 0.4, anchor: .bottom)
                    .offset(y: -model.lift)
            }
            .opacity(model.phoneOpacity)
            .frame(width: 1, height: 0, alignment: .bottom)
            .position(model.point)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct MapPhone: View {
    let place: Place?
    var width = 40.0
    /// Shown instead of the place, for a route.
    var mode: TravelMode?
    var isOn = true

    var body: some View {
        PhoneArt(width: width, lit: isOn ? 1 : 0, glow: mode == nil ? Color.marker(place) : .pretend) {
            if let mode {
                ModeIcon(mode: mode, size: width * 0.72)
            } else if let spot = place?.spot {
                SpotIcon(spot: spot, size: width * 0.62)
            } else {
                Image(systemName: place?.isHome ?? true ? "location.fill" : "mappin")
                    .font(.system(size: width * 0.4, weight: .semibold)).foregroundStyle(.white)
            }
        }
    }
}

/// The phone standing on the map. It squashes and sends out a ring when it lands.
private struct LandedPhone: View {
    let place: Place
    let bounce: Bool
    @Environment(\.deviceKind) private var kind
    @State private var landed = false

    var body: some View {
        MapPhone(place: place)
            .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: landed) { view, scale in
                view.scaleEffect(scale, anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack(\.width) {
                    CubicKeyframe(1.16, duration: 0.09)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
                KeyframeTrack(\.height) {
                    CubicKeyframe(0.84, duration: 0.09)
                    SpringKeyframe(1, duration: 0.5, spring: .bouncy)
                }
            }
            .background(alignment: .bottom) {
                ZStack {
                    Ellipse().stroke(Color.marker(place), lineWidth: 3)
                        .frame(width: 150, height: 62)
                        .scaleEffect(landed ? 1 : 0.15)
                        .opacity(landed || !bounce ? 0 : 1)
                        .animation(.easeOut(duration: 0.8), value: landed)
                    Ellipse().fill(.black.opacity(0.35)).frame(width: 34, height: 11).blur(radius: 3)
                }
                .frame(width: 0, height: 0)
            }
            .onAppear { if bounce { landed = true } }
            .accessibilityLabel("Your \(kind.rawValue), \(place.name)")
    }
}

/// The phone on its way along a route.
private struct TravellingPhone: View {
    let trip: RoutePlan
    @Environment(\.deviceKind) private var kind

    var body: some View {
        MapPhone(place: nil, mode: trip.mode)
        .background(alignment: .bottom) {
            Ellipse().fill(.black.opacity(0.35)).frame(width: 34, height: 11).blur(radius: 3).frame(width: 0, height: 0)
        }
        .accessibilityLabel("Your \(kind.rawValue), \(trip.mode.action.lowercased()) to \(trip.to.name)")
    }
}

/// The logo marks the place you picked. It drops in like a pin.
private struct DroppedPin: View {
    let name: String
    let falls: Bool
    @State private var isDown = false

    var body: some View {
        PlaneLogo()
            .frame(width: 44 * PlaneLogo.shape, height: 44)
            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            .offset(y: isDown || !falls ? 0 : -46)
            .opacity(isDown || !falls ? 1 : 0)
            .background(alignment: .bottom) {
                Ellipse().fill(.black.opacity(0.35)).frame(width: 18, height: 6).blur(radius: 2).frame(width: 0, height: 0)
            }
            .onAppear { withAnimation(.spring(duration: 0.4, bounce: 0.35)) { isDown = true } }
            .accessibilityLabel("Chosen place, \(name)")
    }
}

private struct HomeDot: View {
    var body: some View {
        Circle().fill(Color.real)
            .stroke(.white, lineWidth: 3)
            .frame(width: 18, height: 18)
            .shadow(radius: 3)
    }
}
