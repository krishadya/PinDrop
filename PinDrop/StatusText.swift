import SwiftUI

// Words shared by the window and the menu bar.

extension AppModel {
    /// The connected device, or what it still needs.
    var statusText: String {
        switch status {
        case .ready(let phone): phone.isWireless ? "\(phone.name) on Wi-Fi" : phone.name
        case .checking(let phone): "Checking \(phone.name)"
        case .needsTrust: "Tap Trust on your \(device)"
        case .needsDeveloperMode: "Turn on Developer Mode"
        case .needsSupportFile(let phone): setupProblem == nil ? "Setting up \(phone.name)" : "Couldn't set up \(phone.name)"
        case .looking, .notConnected: "\(device) not connected"
        }
    }

    var canTryAgain: Bool {
        guard status.readyPhone != nil else { return false }
        return switch notice { case .failed, .unsure: true; default: false }
    }
}

extension AppModel.Notice {
    var tint: Color { self == .resetSent ? .real : .attention }

    var symbol: String {
        switch self {
        case .unplugged: "cable.connector.slash"
        case .failed: "exclamationmark.triangle.fill"
        case .unsure: "questionmark.circle.fill"
        case .routeStopped: "pause.circle.fill"
        case .resetSent: "location.fill"
        }
    }

    func title(_ device: String) -> String {
        switch self {
        case .unplugged(let place): "Your \(device) may still show \(place)"
        case .failed: "Your \(device) didn't change"
        case .unsure: "Your \(device) didn't answer in time"
        case .routeStopped: "The trip stopped early"
        case .resetSent: "Reset sent"
        }
    }

    var detail: String {
        switch self {
        case .unplugged: "Connect it again to reset."
        case .failed(let reason): reason
        case .unsure: "Its location may have changed. Try again, or reset."
        case .routeStopped: "It's about where it stopped. Check the cable, then set a place or reset."
        case .resetSent: "If an app still shows the old place, close it and open it again."
        }
    }
}
