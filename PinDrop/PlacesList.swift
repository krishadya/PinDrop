import CoreLocation
import SwiftUI

/// Saved and recent places, one click away under the search field.
struct PlacesList: View {
    let store: PlacesStore
    let selected: Place?
    let onSetSpot: (Spot) -> Void
    let onPick: (Place) -> Void
    @State private var renaming: Place?
    @State private var newName = ""
    @State private var height = 0.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                if store.couldNotSave {
                    Label("Your places couldn't be saved on this Mac.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.secondary).padding(.horizontal, 10).padding(.vertical, 6)
                }
                header("Saved")
                ForEach(Spot.allCases) { spot in
                    if let place = store[spot] {
                        SpotRow(place: place, isSelected: isSelected(place), onPick: { onPick(place) },
                                onChange: { onSetSpot(spot) }, onRemove: { store.set(spot, to: nil) })
                    } else {
                        PlaceRow(place: .empty(spot)) { onSetSpot(spot) }
                    }
                }
                if !store.saved.isEmpty {
                    ForEach(store.saved) { place in
                        PlaceRow(place: place, symbol: "star.circle.fill", isSelected: isSelected(place)) { onPick(place) }
                            .contextMenu {
                                spotButtons(place)
                                Button("Rename…") { newName = place.name; renaming = place }
                                Button("Remove from Saved") { store.toggleSaved(place) }
                            }
                    }
                }
                if !store.recent.isEmpty {
                    HStack {
                        header("Recent")
                        Spacer()
                        Button("Clear") { store.clearRecent() }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                            .padding(.trailing, 10)
                            .accessibilityLabel("Clear recent places")
                    }
                    ForEach(store.recent) { place in
                        PlaceRow(place: place, symbol: "clock.fill", isSelected: isSelected(place)) { onPick(place) }
                            .contextMenu {
                                spotButtons(place)
                                Button("Save") { store.toggleSaved(place) }
                                Button("Remove from Recent") { store.removeRecent(place) }
                            }
                    }
                }
            }
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(height, 380))
        .animation(.smooth(duration: 0.25), value: store.saved)
        .animation(.smooth(duration: 0.25), value: store.recent)
        .alert("Rename Place", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } }, presenting: renaming) { place in
            TextField("Name", text: $newName)
            Button("Rename") { store.rename(place, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder private func spotButtons(_ place: Place) -> some View {
        ForEach(Spot.allCases) { spot in Button("Use as \(spot.rawValue)") { store.set(spot, to: place) } }
    }

    private func isSelected(_ place: Place) -> Bool { selected?.isSameSpot(as: place) ?? false }

    private func header(_ title: String) -> some View {
        Text(title).font(.callout.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

extension Place {
    /// Stands in for a Home or Work without an address.
    static func empty(_ spot: Spot) -> Place {
        var place = Place(name: spot.rawValue, detail: "Add address", coordinate: .init())
        place.spot = spot
        return place
    }
}

/// Home or Work with an address. Pointing at it shows a button to change or remove the address.
private struct SpotRow: View {
    let place: Place
    let isSelected: Bool
    let onPick: () -> Void
    let onChange: () -> Void
    let onRemove: () -> Void
    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    var body: some View {
        PlaceRow(place: place, isSelected: isSelected, endSpace: 28, action: onPick)
            .contextMenu { actions }
            .overlay(alignment: .trailing) {
                Menu { actions } label: {
                    Image(systemName: "ellipsis").font(.body.weight(.semibold))
                        .frame(width: 28, height: 28).contentShape(.rect)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(.secondary)
                .focused($isFocused)
                .opacity(isHovering || isFocused ? 1 : 0)
                .padding(.trailing, 6)
                .help("Change or remove the address")
                .accessibilityLabel("\(place.name) options")
            }
            .onHover { isHovering = $0 }
            .animation(.smooth(duration: 0.12), value: isHovering)
    }

    @ViewBuilder private var actions: some View {
        Button("Change Address…", action: onChange)
        Button("Remove Address", action: onRemove)
    }
}

struct PlaceRow: View {
    let place: Place
    var symbol = "mappin.circle.fill"
    var isSelected = false
    /// Room kept free at the end of the row.
    var endSpace = 0.0
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Group {
                    if let spot = place.spot { SpotIcon(spot: spot, size: 26) } else { Image(systemName: symbol).foregroundStyle(Color.pin) }
                }
                .font(.title3).frame(width: 26)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(place.name).font(.body.weight(.medium))
                    Text(place.detail).font(.callout).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.trailing, endSpace)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.primary.opacity(isSelected ? 0.13 : isHovering ? 0.08 : 0), in: .rect(cornerRadius: 14))
            .contentShape(.rect)
            .offset(y: isHovering && !reduceMotion ? -1 : 0)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.smooth(duration: 0.12), value: isHovering)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
