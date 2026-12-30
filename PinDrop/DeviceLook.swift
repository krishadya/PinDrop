import SwiftUI

/// The shape of a device as numbers, so that one can turn into another.
/// Everything is measured in widths of a usual iPhone.
nonisolated struct DeviceLook: Equatable, Sendable {
    var width, height, radius: Double
    /// The frame beside the screen, and above and below it.
    var side, top: Double
    var screenRadius: Double
    /// How wide the round button is. 0 when there is none.
    var button = 0.0
    /// These fade in and out, from 0 to 1.
    var notch = 0.0, island = 0.0, speaker = 0.0
    var rim = 0.018
    var icon = 0.0, retro = 0.0

    /// Like the first iPhone and the first iPad.
    static let retroPhone = DeviceLook(width: 1.07, height: 2.02, radius: 0.19, side: 0.075, top: 0.32, screenRadius: 0.012,
                                       button: 0.2, speaker: 1, rim: 0.034, icon: 0.165, retro: 1)
    static let retroPad = DeviceLook(width: 1.54, height: 1.97, radius: 0.11, side: 0.165, top: 0.18, screenRadius: 0.012,
                                     button: 0.115, rim: 0.026, icon: 0.145, retro: 1)

    /// For a device whose model isn't known.
    static func usual(_ kind: DeviceKind) -> DeviceLook {
        kind == .iPad ? DeviceLook(width: 1.368, height: 1.8, radius: 0.13, side: 0.085, top: 0.085, screenRadius: 0.065)
            : DeviceLook(width: 1, height: 2.05, radius: 0.2, side: 0.05, top: 0.05, screenRadius: 0.156, island: 1)
    }

    init(_ model: DeviceModel) {
        let isPad = model.name.hasPrefix("iPad"), hasButton = model.front == .button
        // An iPad drawn to the same scale would not fit, so iPads are drawn smaller.
        let unit = model.density * (isPad ? 5.4 : 2.83)
        let screen = model.width / unit
        side = screen * (hasButton ? (isPad ? 0.058 : 0.072) : isPad ? 0.055 : 0.045)
        top = hasButton ? (isPad ? 0.155 : screen * 0.29) : side
        width = screen + side * 2
        height = model.height / unit + top * 2
        screenRadius = hasButton ? 0.008 : model.corner / unit
        radius = hasButton ? width * (isPad ? 0.06 : 0.15) : screenRadius + side
        button = hasButton ? screen * (isPad ? 0.085 : 0.185) : 0
        speaker = hasButton && !isPad ? 1 : 0
        notch = model.front == .notch ? 1 : 0
        island = model.front == .island ? 1 : 0
    }

    private init(width: Double, height: Double, radius: Double, side: Double, top: Double, screenRadius: Double, button: Double = 0,
                 notch: Double = 0, island: Double = 0, speaker: Double = 0, rim: Double = 0.018, icon: Double = 0, retro: Double = 0) {
        self.width = width; self.height = height; self.radius = radius; self.side = side; self.top = top
        self.screenRadius = screenRadius; self.button = button; self.notch = notch; self.island = island
        self.speaker = speaker; self.rim = rim; self.icon = icon; self.retro = retro
    }
}

/// What SwiftUI needs to draw the steps between two looks.
nonisolated extension DeviceLook {
    struct Numbers: VectorArithmetic, Sendable {
        var values = SIMD16<Double>.zero
        static let zero = Numbers()
        static func + (a: Self, b: Self) -> Self { .init(values: a.values + b.values) }
        static func - (a: Self, b: Self) -> Self { .init(values: a.values - b.values) }
        mutating func scale(by factor: Double) { values *= factor }
        var magnitudeSquared: Double { (values * values).sum() }
    }

    var numbers: Numbers {
        get { Numbers(values: [width, height, radius, side, top, screenRadius, button, notch, island, speaker, rim, icon, retro, 0, 0, 0]) }
        set {
            let v = newValue.values
            width = v[0]; height = v[1]; radius = v[2]; side = v[3]; top = v[4]; screenRadius = v[5]; button = v[6]
            notch = v[7]; island = v[8]; speaker = v[9]; rim = v[10]; icon = v[11]; retro = v[12]
        }
    }
}

nonisolated extension Phone {
    private var known: DeviceModel? { DeviceModel.find(identifier) }
    var look: DeviceLook { known.map(DeviceLook.init) ?? .usual(kind) }
    /// Such as "iPhone 14 Pro", or just "iPhone" for a model PinDrop doesn't know.
    var modelName: String { known?.name ?? model ?? kind.rawValue }
}
