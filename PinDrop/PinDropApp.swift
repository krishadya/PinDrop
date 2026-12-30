import SwiftUI

struct PinDropApp: App {
    /// Start with `-simulator <id>` to use a simulator instead of a real iPhone.
    /// Such a run keeps its own list of places.
    /// Start with `-withoutXcode YES` to try the app as if Xcode were not installed.
    @State private var app: AppModel
    @State private var updates: Updates
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    init() {
        let simulator = UserDefaults.standard.string(forKey: "simulator")
        let model = AppModel(devices: DeviceService(simulatorID: simulator, avoidsXcode: UserDefaults.standard.bool(forKey: "withoutXcode")),
                             places: PlacesStore(file: PlacesStore.defaultFile(named: simulator == nil ? "places" : "places-simulator")))
        _app = State(initialValue: model)
        // Keeps going while the window is closed, for the menu bar.
        Task { await model.watch() }
        let updates = Updates()
        _updates = State(initialValue: updates)
        Task { await updates.watch() }
    }

    var body: some Scene {
        Window("PinDrop", id: "main") {
            RootView(app: app, delegate: delegate, updates: updates)
                .frame(minWidth: 820, minHeight: 600)
                .onChange(of: appearance, initial: true) { appearance.apply() }
        }
        .defaultSize(width: 1080, height: 720)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await updates.checkNow() } }
            }
            CommandGroup(before: .toolbar) {
                Picker("Appearance", selection: $appearance) {
                    ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                }
            }
            CommandMenu("Location") {
                Button("Set Location") { app.setLocation() }
                    .keyboardShortcut(.return).disabled(!app.canSet)
                Button("Reset to Real Location") { app.reset() }
                    .keyboardShortcut("r").disabled(!app.canReset)
                Divider()
                Button(app.savable.map(app.places.isSaved) ?? false ? "Remove from Saved" : "Save Place") {
                    if let place = app.savable { app.places.toggleSaved(place) }
                }
                .keyboardShortcut("d").disabled(app.savable == nil)
                if app.canUseWiFi {
                    Divider()
                    Picker("Connection", selection: $app.usesWiFi) {
                        Text("Cable Only").tag(false)
                        Text("Cable or Wi-Fi").tag(true)
                    }
                    .disabled(!app.canChangeLink)
                }
            }
        }

        // Read here, not in the label: the menu bar only redraws its icon when the scene updates.
        let place = app.setPlace
        MenuBarExtra {
            MenuBarPanel(app: app)
        } label: {
            MenuBarIcon(place: place)
        }
        .menuBarExtraStyle(.window)
    }
}

struct RootView: View {
    let app: AppModel
    let delegate: AppDelegate
    let updates: Updates
    @Environment(\.openWindow) private var openWindow
    private enum Screen { case opening, connect, map }
    @State private var screen = Screen.opening
    /// Each new version shows the connection scene once.
    @AppStorage("welcomedVersion") private var welcomed = ""
    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"

    var body: some View {
        ZStack {
            switch screen {
            case .opening:
                LaunchView {
                    guard screen == .opening else { return }
                    // The full connection scene is for the first time, or when something is missing.
                    show(welcomed == version && app.status.readyPhone != nil ? .map : .connect)
                }
                .transition(.opacity)
            case .connect:
                ConnectScreen(status: app.status, problem: app.setupProblem, link: app.canUseWiFi ? app : nil) {
                    welcomed = version
                    show(.map)
                }
                .transition(.opacity.combined(with: .scale(scale: 1.04)))
            case .map:
                MapScreen(app: app)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .topTrailing) {
            if screen != .opening {
                // On the map it goes below the iPhone's name.
                UpdateNotice(updates: updates)
                    .padding(.top, screen == .map ? 48 : 0).padding(.trailing, 18)
            }
        }
        .onChange(of: app.usesWiFi) {
            // Leaving Wi-Fi without a cable in: back to where it shows how to plug in.
            if screen == .map, !app.usesWiFi, app.status.phone == nil { show(.connect) }
        }
        .onAppear {
            if app.hasShownMap { screen = .map }
            delegate.app = app
            delegate.showWindow = { [openWindow] in openWindow(id: "main") }
        }
    }

    private func show(_ next: Screen) {
        app.hasShownMap = next == .map
        withAnimation(.smooth(duration: 0.5)) { screen = next }
    }
}
