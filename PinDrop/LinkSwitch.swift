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
        .fixedSize()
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

/// Says what Wi-Fi needs, for people with and without Xcode.
struct WiFiHelpButton: View {
    /// Without a switch beside it, the button has to say what it is about.
    let showsTitle: Bool
    @State private var isShown = false

    var body: some View {
        Button { isShown.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: showsTitle ? "wifi" : "questionmark.circle").font(.system(size: showsTitle ? 13 : 17, weight: .medium))
                if showsTitle { Text("Want to use Wi-Fi?") }
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6).frame(height: 34)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("How Wi-Fi works")
        .accessibilityLabel("How Wi-Fi works")
        .popover(isPresented: $isShown, arrowEdge: .top) { WiFiHelp(hasXcode: !showsTitle) }
    }
}

struct WiFiHelp: View {
    let hasXcode: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Using Wi-Fi").font(.title3.bold())
            Text(hasXcode ? "You have Xcode, so PinDrop can work without the cable. You also need:" : "PinDrop works with just a cable. To go without one, you need:")
                .foregroundStyle(.secondary)
            if !hasXcode { row("hammer.fill", "Xcode 27 or later on this Mac", "Apple's free app for developers. It's a big download.") }
            row("cable.connector", "One connection with a cable", "Plug in your iPhone once with Xcode open, so they know each other.")
            row("wifi", "The same Wi-Fi", "Keep your iPhone unlocked and on the same network as this Mac.")
            Text(hasXcode ? "Then choose Wi-Fi. If the cable is plugged in, it's used instead." : "Then open PinDrop again and choose Wi-Fi.")
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(width: 340, alignment: .leading)
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.real).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
