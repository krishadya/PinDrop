import Foundation

/// Finds devices without Xcode. Asking a device what it still needs takes a moment, so once it is
/// ready it isn't asked again until it is plugged in anew.
actor DirectDevices {
    private var ready: Set<Int> = []
    private var shown: Set<Int> = []

    func phones() async throws(Devicectl.Failure) -> [Phone] {
        guard let found = try? Muxer.devices() else { throw .refused("macOS didn't list the devices.") }
        ready.formIntersection(found.map(\.connection))
        var phones: [Phone] = []
        for device in found {
            guard let kind = DeviceKind(rawValue: device.family ?? "iPhone") else { continue }
            var phone = Phone(id: device.udid, kind: kind, name: device.name ?? kind.rawValue, identifier: device.product, isConnected: true,
                              isTrusted: device.isTrusted, link: .direct)
            if ready.contains(device.connection) {
                phone.isDeveloperModeOn = true
            } else if device.version != nil, !device.isNewEnough {
                // Goes to the setup step, which says why it can't work.
                phone.isDeveloperModeOn = true
                phone.needsSupportFile = true
            } else if device.isTrusted {
                await ask(&phone, on: device.connection)
            }
            phones.append(phone)
        }
        return phones
    }

    private func ask(_ phone: inout Phone, on connection: Int) async {
        do throws(Devicectl.Failure) {
            let data = try await Devicectl.run(["check", phone.id], timeout: 20, with: .helper)
            guard let check = try? JSONDecoder().decode(IPhoneHelper.Check.self, from: data) else { return }
            phone.isDeveloperModeOn = check.isDeveloperModeOn
            phone.needsSupportFile = !check.hasSupportFile
            if check.isDeveloperModeOn, check.hasSupportFile { ready.insert(connection) }
            if !check.isDeveloperModeOn, shown.insert(connection).inserted {
                _ = try? await Devicectl.run(["show-developer-mode", phone.id], timeout: 20, with: .helper)
            }
        } catch {
            if error == .refused(IPhoneHelper.notTrusted) { phone.isTrusted = false }
        }
    }
}
