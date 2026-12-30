import Foundation

nonisolated enum DeviceKind: String, Sendable { case iPhone, iPad }

/// How PinDrop reaches a device: through Xcode's tool, or on its own.
nonisolated enum Link: Sendable { case xcode, direct }

/// A connected iPhone or iPad.
nonisolated struct Phone: Identifiable, Equatable, Sendable {
    let id: String
    var kind = DeviceKind.iPhone
    var name: String
    var model: String?
    /// Apple's own code for the model, such as "iPhone15,2".
    var identifier: String?
    var isConnected: Bool
    /// Xcode can also reach a device over Wi-Fi.
    var isWireless = false
    var isTrusted: Bool
    /// Nil until the Mac has been able to ask the phone.
    var isDeveloperModeOn: Bool?
    var link = Link.xcode
    /// Xcode takes care of this by itself.
    var needsSupportFile = false
}

nonisolated enum PhoneStatus: Equatable, Sendable {
    case looking, notConnected
    case needsTrust(Phone), checking(Phone), needsDeveloperMode(Phone), needsSupportFile(Phone), ready(Phone)

    init(_ phone: Phone?) {
        guard let phone, phone.isConnected else { self = .notConnected; return }
        if !phone.isTrusted { self = .needsTrust(phone) }
        else if let isOn = phone.isDeveloperModeOn { self = !isOn ? .needsDeveloperMode(phone) : phone.needsSupportFile ? .needsSupportFile(phone) : .ready(phone) }
        else { self = .checking(phone) }
    }

    var phone: Phone? {
        switch self {
        case .needsTrust(let phone), .checking(let phone), .needsDeveloperMode(let phone), .needsSupportFile(let phone), .ready(let phone): phone
        case .looking, .notConnected: nil
        }
    }

    var readyPhone: Phone? { if case .ready(let phone) = self { phone } else { nil } }
}

/// Finds iPhones and iPads.
nonisolated struct DeviceService: Sendable {
    /// Uses this one simulator instead of real devices, for trying the app without one.
    var simulatorID: String?
    var avoidsXcode = false
    private let direct = DirectDevices()

    init(simulatorID: String? = nil, avoidsXcode: Bool = false) {
        self.simulatorID = simulatorID
        self.avoidsXcode = avoidsXcode
    }

    /// Only Xcode's tool can reach a device over Wi-Fi.
    var canUseWiFi: Bool { simulatorID == nil && !avoidsXcode && Devicectl.isInstalled }

    static func usable(_ phones: [Phone], overWiFi: Bool) -> [Phone] {
        overWiFi ? phones : phones.filter { !$0.isWireless }
    }

    func phones() async throws(Devicectl.Failure) -> [Phone] {
        // Simulators only exist with Xcode.
        guard simulatorID != nil || (!avoidsXcode && Devicectl.isInstalled) else { return try await direct.phones() }
        do throws(Devicectl.Failure) {
            return try await phonesFromXcode()
        } catch {
            // Xcode is there but was never opened, so its tool doesn't work yet.
            guard error == .missing, simulatorID == nil else { throw error }
            return try await direct.phones()
        }
    }

    private func phonesFromXcode() async throws(Devicectl.Failure) -> [Phone] {
        let data = try await Devicectl.run(["list", "devices"], timeout: 15)
        var phones = Self.phones(in: data, simulatorID: simulatorID)
        // The list can leave out Developer Mode, so ask the phone itself.
        for (i, phone) in phones.enumerated() where phone.isConnected && phone.isTrusted && phone.isDeveloperModeOn != true {
            if let details = try? await Devicectl.run(["device", "info", "details", "--device", phone.id], timeout: 15),
               let fresh = Self.phone(inDetails: details) {
                phones[i].isDeveloperModeOn = fresh.isDeveloperModeOn ?? phone.isDeveloperModeOn
                phones[i].name = fresh.name
                phones[i].model = fresh.model ?? phone.model
                phones[i].identifier = fresh.identifier ?? phone.identifier
                if fresh.model != nil { phones[i].kind = fresh.kind }
            }
        }
        return phones
    }

    func isLocked(_ phone: Phone) async -> Bool {
        guard phone.link == .xcode else { return false }
        struct Reply: Decodable { struct Lock: Decodable { let passcodeRequired: Bool? }; let result: Lock? }
        guard let data = try? await Devicectl.run(["device", "info", "lockState", "--device", phone.id], timeout: 10) else { return false }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.result?.passcodeRequired ?? false
    }

    static func phones(in data: Data, simulatorID: String? = nil) -> [Phone] {
        struct Reply: Decodable { struct List: Decodable { let devices: [Entry] }; let result: List }
        let entries = (try? JSONDecoder().decode(Reply.self, from: data))?.result.devices ?? []
        return entries.filter { entry in
            guard entry.kind != nil else { return false }
            if let simulatorID { return entry.isSimulator && entry.identifier == simulatorID }
            return !entry.isSimulator
        }.map(\.phone)
    }

    static func phone(inDetails data: Data) -> Phone? {
        struct Reply: Decodable { let result: Entry }
        return (try? JSONDecoder().decode(Reply.self, from: data))?.result.phone
    }

    /// Reads the current `properties` fields first, then the older ones that Apple is removing.
    private struct Entry: Decodable {
        struct Properties: Decodable { let connection: Connection?; let hardware: Hardware?; let state: State? }
        struct Connection: Decodable { let pairingState, state, transportType: String? }
        struct Hardware: Decodable { let productFamily, deviceType, fidelity, reality, marketingName, productType: String? }
        struct State: Decodable { let name, bootState: String?; let developerModeStatus: [String: Anything]? }
        struct OldConnection: Decodable { let pairingState, tunnelState, transportType: String? }
        struct OldDevice: Decodable { let name, bootState, developerModeStatus: String? }
        struct Anything: Decodable { init(from decoder: any Decoder) {} }

        let identifier: String
        let properties: Properties?
        let connectionProperties: OldConnection?
        let hardwareProperties: Hardware?
        let deviceProperties: OldDevice?

        private var hardware: [Hardware] { [properties?.hardware, hardwareProperties].compactMap(\.self) }
        // A phone the Mac has not spoken to yet can come without a type. Leave it out only if it is known to be something else.
        var kind: DeviceKind? { DeviceKind(rawValue: hardware.lazy.compactMap { $0.productFamily ?? $0.deviceType }.first ?? "iPhone") }
        var isSimulator: Bool { hardware.contains { ($0.fidelity ?? $0.reality) == "simulated" } }

        var phone: Phone {
            let link = properties?.connection
            let transport = link?.transportType ?? connectionProperties?.transportType
            let state = link?.state ?? connectionProperties?.tunnelState
            let mode = properties?.state?.developerModeStatus?.keys.first ?? deviceProperties?.developerModeStatus
            let boot = properties?.state?.bootState ?? deviceProperties?.bootState
            let isOn: Bool? = switch mode { case "enabled": true; case "disabled": false; default: isSimulator ? true : nil }
            let kind = kind ?? .iPhone
            return Phone(id: identifier,
                         kind: kind,
                         name: properties?.state?.name ?? deviceProperties?.name ?? kind.rawValue,
                         model: hardware.lazy.compactMap(\.marketingName).first,
                         identifier: hardware.lazy.compactMap(\.productType).first,
                         isConnected: transport != nil && state != "unavailable" && boot != "shutdown",
                         isWireless: transport == "localNetwork",
                         isTrusted: (link?.pairingState ?? connectionProperties?.pairingState) == "paired",
                         isDeveloperModeOn: isOn)
        }
    }
}
