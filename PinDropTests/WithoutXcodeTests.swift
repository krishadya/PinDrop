import CoreLocation
import Foundation
import Testing
@testable import PinDrop

struct WithoutXcodeTests {
    private let phone = Phone(id: "A", name: "Test Phone", isConnected: true, isTrusted: true, isDeveloperModeOn: true, link: .direct)

    @Test func onlyDevicesOnACableAreListed() {
        let list: [[String: Any]] = [
            ["DeviceID": 7, "Properties": ["ConnectionType": "USB", "SerialNumber": "A"]],
            ["DeviceID": 8, "Properties": ["ConnectionType": "Network", "SerialNumber": "A"]],
            ["DeviceID": 9],
        ]
        #expect(Muxer.devices(in: list) == [Muxer.Device(connection: 7, udid: "A")])
    }

    @Test(arguments: [("26.2", true), ("17.4", true), ("17.10", true), ("17.3.1", false), ("9.3", false)])
    func oldSystemsAreNoticed(_ version: String, _ isNewEnough: Bool) {
        var device = Muxer.Device(connection: 1, udid: "A")
        #expect(!device.isNewEnough)
        device.read(["ProductVersion": version, "DeviceName": "Test Phone", "UniqueChipID": NSNumber(value: UInt64(5))])
        #expect(device.isNewEnough == isNewEnough)
        #expect(device.name == "Test Phone")
        #expect(device.uniqueChip == 5)
    }

    @Test func setupComesAfterDeveloperMode() {
        var phone = phone
        #expect(PhoneStatus(phone) == .ready(phone))
        phone.needsSupportFile = true
        #expect(PhoneStatus(phone) == .needsSupportFile(phone))
        #expect(PhoneStatus(phone).readyPhone == nil)
        phone.isDeveloperModeOn = false
        #expect(PhoneStatus(phone) == .needsDeveloperMode(phone))
    }

    @Test func picksTheSupportFileThatFitsTheDevice() throws {
        let manifest = try PropertyListSerialization.data(fromPropertyList: ["BuildIdentities": [
            ["ApChipID": "0x8120", "ApBoardID": "0x0C"], ["Variant": "Cryptex"],
        ]], format: .xml, options: 0)
        #expect(SupportFile.lists(chip: 0x8120, board: 0x0C, in: manifest))
        #expect(!SupportFile.lists(chip: 0x8120, board: 0x0E, in: manifest))
        #expect(!SupportFile.lists(chip: 0x8120, board: 0x0C, in: Data("nonsense".utf8)))
    }

    @Test func aChangedFileIsRefused() {
        let checksum = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        #expect(SupportFile.matches(Data("hello".utf8), checksum))
        #expect(!SupportFile.matches(Data("hello!".utf8), checksum))
    }

    @Test func aLockedDeviceIsExplained() {
        #expect(IPhoneHelper.explain("device returned PasswordProtected") == "Unlock your device, then try again.")
        #expect(IPhoneHelper.explain("InvalidHostID") == IPhoneHelper.notTrusted)
        #expect(!IPhoneHelper.explain("socket io failed").isEmpty)
    }

    @Test func aRouteThatCannotStartSaysSo() async throws {
        let file = URL.temporaryDirectory.appending(path: "route-\(UUID().uuidString).json")
        try Data("{}".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let runner = RouteRunner()
        await #expect(throws: Devicectl.Failure.self) { try await runner.start(file, on: "no such device") }
        // Nothing is left running, so there is nothing to wait for.
        #expect(await runner.finish())
    }

    @Test func theHelperReadsTheRouteItIsGiven() throws {
        let place = Place(name: "A", detail: "", coordinate: .init(latitude: 48.8584, longitude: 2.2945))
        let plan = RoutePlan(from: place, to: place, mode: .walk,
                             path: [place.coordinate, .init(latitude: 48.8594, longitude: 2.2945)], speed: 1.4)
        let file = try JSONDecoder().decode(RoutePlan.File.self, from: plan.file)
        #expect(file.waypoints.count == plan.points.count)
        #expect(file.interval == plan.interval)
    }
}
