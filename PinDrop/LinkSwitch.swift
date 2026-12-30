import SwiftUI

/// Cable, or Wi-Fi as well. Only shown with Xcode, because only its tool can use Wi-Fi.
struct LinkSwitch: View {
    @Bindable var app: AppModel
    var showsNames = false
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            choice(false, "Cable", "cable.connector", help: "Only use the cable")
            choice(true, "Wi-Fi", "wifi", help: "Use Wi-Fi when the cable isn't plugged in")
        }
        .padding(3)
        .frame(height: 34)
        .glassEffect(.regular, in: .capsule)
        .disabled(!app.canChangeLink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Connection")
    }

    private func choice(_ wifi: Bool, _ name: String, _ symbol: String, help: String) -> some View {
        let isOn = app.usesWiFi == wifi
        return Button {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.2)) { app.usesWiFi = wifi }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                if showsNames { Text(name).fontWeight(.medium) }
            }
            .foregroundStyle(isOn ? Color.white : .primary)
            .padding(.horizontal, showsNames ? 14 : 10)
            .frame(maxHeight: .infinity)
            .background {
                if isOn { Capsule().fill(Color.real).matchedGeometryEffect(id: "chosen", in: space) }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(name)
        .accessibilityHint(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
