import CoreLocation
import Foundation
import Testing
@testable import PinDrop

struct DeviceListTests {
    private func phones(_ devices: String, simulator: String? = nil) -> [Phone] {
        DeviceService.phones(in: Data(#"{"result":{"devices":[\#(devices)]}}"#.utf8), simulatorID: simulator)
    }

    private func device(connection: String = #""pairingState":"paired","state":"disconnected","transportType":"wired""#,
                        mode: String = #""developerModeStatus":{"enabled":{"mode":1}},"#,
                        family: String = "iPhone", fidelity: String = "physical") -> String {
        #"{"identifier":"A","properties":{"connection":{\#(connection)},"hardware":{"productFamily":"\#(family)","fidelity":"\#(fidelity)","marketingName":"iPhone 14 Pro"},"state":{\#(mode)"name":"Test Phone"}}}"#
    }

    @Test func iPadsAreFoundAndNamedAsIPads() {
        let link = #""pairingState":"paired","state":"connected","transportType":"wired""#
        let found = phones(device(connection: link, family: "iPad"))
        #expect(found.map(\.kind) == [.iPad])
        #expect(phones(device(connection: link, family: "Apple Watch")).isEmpty)
    }

    @Test func pluggedInPhoneIsReady() {
        let found = phones(device())
        #expect(found == [Phone(id: "A", name: "Test Phone", model: "iPhone 14 Pro", isConnected: true, isTrusted: true, isDeveloperModeOn: true)])
        #expect(PhoneStatus(found.first).readyPhone != nil)
    }

    @Test func aPhoneOnWiFiIsNotCalledPluggedIn() {
        let link = #""pairingState":"paired","state":"disconnected","transportType":"localNetwork""#
        let found = phones(device(connection: link))
        #expect(found.map(\.isWireless) == [true])
        #expect(PhoneStatus(found.first).readyPhone != nil)
        #expect(phones(device()).map(\.isWireless) == [false])
        #expect(DeviceService.usable(found, overWiFi: false).isEmpty)
        #expect(DeviceService.usable(found, overWiFi: true) == found)
        #expect(DeviceService.usable(phones(device()), overWiFi: false).count == 1)
    }

    @Test func readsTheOlderFields() {
        let old = #"{"identifier":"A","connectionProperties":{"pairingState":"paired","tunnelState":"connected","transportType":"wired"},"deviceProperties":{"name":"Test Phone","developerModeStatus":"enabled"},"hardwareProperties":{"deviceType":"iPhone","reality":"physical","marketingName":"iPhone 14 Pro"}}"#
        #expect(phones(old) == phones(device()))
    }

    @Test func eachMissingStepIsNoticed() throws {
        let off = try #require(phones(device(mode: #""developerModeStatus":{"disabled":{}},"#)).first)
        #expect(PhoneStatus(off) == .needsDeveloperMode(off))
        let unknown = try #require(phones(device(mode: "")).first)
        #expect(PhoneStatus(unknown) == .checking(unknown))
        let untrusted = try #require(phones(device(connection: #""pairingState":"unpaired","transportType":"wired""#)).first)
        #expect(PhoneStatus(untrusted) == .needsTrust(untrusted))
        let away = phones(device(connection: #""pairingState":"paired","state":"unavailable""#)).first
        #expect(PhoneStatus(away) == .notConnected)
        let switchedOff = phones(device(mode: #""bootState":"shutdown","#)).first
        #expect(PhoneStatus(switchedOff) == .notConnected)
    }

    @Test func onlyRealDevicesAreListed() {
        #expect(phones(device(family: "Mac")).isEmpty)
        #expect(phones(device(fidelity: "simulated")).isEmpty)
        #expect(phones(device(fidelity: "simulated"), simulator: "A").count == 1)
        #expect(phones(device(fidelity: "simulated"), simulator: "B").isEmpty)
        #expect(phones(device(), simulator: "A").isEmpty)
        #expect(DeviceService.phones(in: Data("nonsense".utf8)).isEmpty)
    }
}

struct LocationTests {
    @Test func negativeCoordinatesUseAnEqualsSign() {
        let arguments = LocationService.setArguments(.init(latitude: -33.8568, longitude: -0.00001), phoneID: "A")
        #expect(arguments.suffix(2) == ["--latitude=-33.856800", "--longitude=-0.000010"])
    }

    @Test func readsTheReasonForAFailure() {
        let reply = #"{"error":{"code":1000,"userInfo":{"NSLocalizedDescription":{"string":"Not found."}}}}"#
        #expect(Devicectl.message(in: Data(reply.utf8)) == "Not found.")
    }

    @Test(arguments: ["48.8584, 2.2945", "(48.8584,2.2945)", " 48.8584 2.2945 "])
    func readsPastedCoordinates(_ text: String) {
        #expect(Place(coordinates: text)?.latitude == 48.8584)
        #expect(Place(coordinates: text)?.longitude == 2.2945)
    }

    @Test(arguments: ["Paris", "95, 10", "10, 200", "10", "221 Baker Street", "nan, 1"])
    func ignoresOtherText(_ text: String) { #expect(Place(coordinates: text) == nil) }
}

struct DeviceModelTests {
    @Test func knowsTheConnectedModel() {
        var phone = Phone(id: "A", name: "Test", identifier: "iPhone15,2", isConnected: true, isTrusted: true)
        #expect(phone.modelName == "iPhone 14 Pro")
        #expect(phone.look.island == 1)
        phone.identifier = "iPhone14,6"
        #expect(phone.look.button > 0)
        phone.identifier = "iPhone99,1"
        #expect(phone.modelName == "iPhone")
        #expect(phone.look == .usual(.iPhone))
    }

    @Test func everyModelIsListedOnceAndFits() {
        let identifiers = DeviceModel.all.flatMap(\.identifiers)
        #expect(Set(identifiers).count == identifiers.count)
        for model in DeviceModel.all {
            let look = DeviceLook(model)
            #expect((1.3...2.35).contains(look.height), "\(model.name) \(look.height)")
            #expect((0.85...1.75).contains(look.width), "\(model.name) \(look.width)")
        }
    }

    @Test func aLookSurvivesBeingTurnedIntoNumbers() {
        var look = DeviceLook.retroPhone
        look.numbers = DeviceLook.retroPad.numbers
        #expect(look == .retroPad)
    }
}
