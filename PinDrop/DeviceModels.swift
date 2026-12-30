import Foundation

/// The iPhones and iPads PinDrop knows by sight. Screens are in pixels, as Apple lists them.
nonisolated struct DeviceModel: Sendable {
    enum Front: Sendable { case button, notch, island, plain }

    let name: String
    let identifiers: [String]
    let width, height, density, corner: Double
    let front: Front

    private init(_ name: String, _ identifiers: String, _ width: Double, _ height: Double, _ density: Double, corner: Double, _ front: Front) {
        self.name = name
        self.identifiers = identifiers.split(separator: " ").map(String.init)
        self.width = width
        self.height = height
        self.density = density
        self.corner = corner
        self.front = front
    }

    /// Nil for a device that came out after this list.
    static func find(_ identifier: String?) -> DeviceModel? {
        identifier.flatMap { id in all.first { $0.identifiers.contains(id) } }
    }

    static let all: [DeviceModel] = [
        .init("iPhone 18 Pro", "iPhone19,2", 1206, 2622, 460, corner: 186, .island),
        .init("iPhone 18 Pro Max", "iPhone19,3 iPhone19,7", 1320, 2868, 460, corner: 186, .island),
        .init("iPhone Duo", "iPhone19,4", 1398, 2034, 460, corner: 177, .island),
        .init("iPhone 17 Pro", "iPhone18,1", 1206, 2622, 460, corner: 186, .island),
        .init("iPhone 17 Pro Max", "iPhone18,2", 1320, 2868, 460, corner: 186, .island),
        .init("iPhone 17e", "iPhone18,5", 1170, 2532, 460, corner: 142, .notch),
        .init("iPhone Air", "iPhone18,4", 1260, 2736, 460, corner: 186, .island),
        .init("iPhone 17", "iPhone18,3", 1206, 2622, 460, corner: 186, .island),
        .init("iPhone 16 Pro", "iPhone17,1", 1206, 2622, 460, corner: 186, .island),
        .init("iPhone 16 Pro Max", "iPhone17,2", 1320, 2868, 460, corner: 186, .island),
        .init("iPhone 16e", "iPhone17,5", 1170, 2532, 460, corner: 142, .notch),
        .init("iPhone 16", "iPhone17,3", 1179, 2556, 460, corner: 165, .island),
        .init("iPhone 16 Plus", "iPhone17,4", 1290, 2796, 460, corner: 165, .island),
        .init("iPhone 15 Pro", "iPhone16,1", 1179, 2556, 460, corner: 165, .island),
        .init("iPhone 15 Pro Max", "iPhone16,2", 1290, 2796, 460, corner: 165, .island),
        .init("iPhone 15", "iPhone15,4", 1179, 2556, 460, corner: 165, .island),
        .init("iPhone 15 Plus", "iPhone15,5", 1290, 2796, 460, corner: 165, .island),
        .init("iPhone 14 Pro", "iPhone15,2", 1179, 2556, 460, corner: 165, .island),
        .init("iPhone 14 Pro Max", "iPhone15,3", 1290, 2796, 460, corner: 165, .island),
        .init("iPhone 14", "iPhone14,7", 1170, 2532, 460, corner: 142, .notch),
        .init("iPhone 14 Plus", "iPhone14,8", 1284, 2778, 458, corner: 160, .notch),
        .init("iPhone SE (3rd generation)", "iPhone14,6", 750, 1334, 326, corner: 0, .button),
        .init("iPhone 13 Pro", "iPhone14,2", 1170, 2532, 460, corner: 142, .notch),
        .init("iPhone 13 Pro Max", "iPhone14,3", 1284, 2778, 458, corner: 160, .notch),
        .init("iPhone 13", "iPhone14,5", 1170, 2532, 460, corner: 142, .notch),
        .init("iPhone 13 mini", "iPhone14,4", 1080, 2340, 476, corner: 132, .notch),
        .init("iPhone 12 Pro", "iPhone13,3", 1170, 2532, 460, corner: 141, .notch),
        .init("iPhone 12 Pro Max", "iPhone13,4", 1284, 2778, 458, corner: 159, .notch),
        .init("iPhone 12", "iPhone13,2", 1170, 2532, 460, corner: 141, .notch),
        .init("iPhone 12 mini", "iPhone13,1", 1080, 2340, 476, corner: 132, .notch),
        .init("iPhone SE (2nd generation)", "iPhone12,8", 750, 1334, 326, corner: 0, .button),
        .init("iPhone 11 Pro", "iPhone12,3", 1125, 2436, 458, corner: 117, .notch),
        .init("iPhone 11 Pro Max", "iPhone12,5", 1242, 2688, 458, corner: 117, .notch),
        .init("iPhone 11", "iPhone12,1", 828, 1792, 326, corner: 83, .notch),
        .init("iPhone XR", "iPhone11,8", 828, 1792, 326, corner: 83, .notch),
        .init("iPhone XS", "iPhone11,2", 1125, 2436, 458, corner: 117, .notch),
        .init("iPhone XS Max", "iPhone11,4 iPhone11,6", 1242, 2688, 458, corner: 117, .notch),
        .init("iPad mini (A20 Pro)", "iPad19,1 iPad19,2", 1512, 2316, 326, corner: 94, .plain),
        .init("iPad Pro 13-inch (M5)", "iPad17,3 iPad17,4", 2064, 2752, 264, corner: 60, .plain),
        .init("iPad Pro 11-inch (M5)", "iPad17,1 iPad17,2", 1668, 2420, 264, corner: 60, .plain),
        .init("iPad Pro 11-inch (M4)", "iPad16,3 iPad16,4", 1668, 2420, 264, corner: 60, .plain),
        .init("iPad Pro 13-inch (M4)", "iPad16,5 iPad16,6", 2064, 2752, 264, corner: 60, .plain),
        .init("iPad Air 13-inch (M4)", "iPad16,10 iPad16,11", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad Air 11-inch (M4)", "iPad16,8 iPad16,9", 1640, 2360, 264, corner: 36, .plain),
        .init("iPad (A16)", "iPad15,7 iPad15,8", 1640, 2360, 264, corner: 50, .plain),
        .init("iPad Air 13-inch (M3)", "iPad15,5 iPad15,6", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad Air 11-inch (M3)", "iPad15,3 iPad15,4", 1640, 2360, 264, corner: 36, .plain),
        .init("iPad Air 11-inch (M2)", "iPad14,8 iPad14,9", 1640, 2360, 264, corner: 36, .plain),
        .init("iPad Air 13-inch (M2)", "iPad14,10 iPad14,11", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad mini (A17 Pro)", "iPad16,1 iPad16,2", 1488, 2266, 326, corner: 43, .plain),
        .init("iPad Pro (11-inch) (4th generation)", "iPad14,3 iPad14,4", 1668, 2388, 264, corner: 36, .plain),
        .init("iPad Pro (12.9-inch) (6th generation)", "iPad14,5 iPad14,6", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad (10th generation)", "iPad13,18 iPad13,19", 1640, 2360, 264, corner: 50, .plain),
        .init("iPad Air (5th generation)", "iPad13,16 iPad13,17", 1640, 2360, 264, corner: 36, .plain),
        .init("iPad mini (6th generation)", "iPad14,1 iPad14,2", 1488, 2266, 326, corner: 43, .plain),
        .init("iPad Pro (11-inch) (3rd generation)", "iPad13,4 iPad13,5 iPad13,6 iPad13,7", 1668, 2388, 264, corner: 36, .plain),
        .init("iPad Pro (12.9-inch) (5th generation)", "iPad13,10 iPad13,11 iPad13,8 iPad13,9", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad (9th generation)", "iPad12,1 iPad12,2", 1620, 2160, 264, corner: 0, .button),
        .init("iPad Air (4th generation)", "iPad13,1 iPad13,2", 1640, 2360, 264, corner: 36, .plain),
        .init("iPad (8th generation)", "iPad11,6 iPad11,7", 1620, 2160, 264, corner: 0, .button),
        .init("iPad Air (3rd generation)", "iPad11,3 iPad11,4", 1668, 2224, 264, corner: 0, .button),
        .init("iPad mini (5th generation)", "iPad11,1 iPad11,2", 1536, 2048, 326, corner: 0, .button),
        .init("iPad Pro (11-inch) (2nd generation)", "iPad8,10 iPad8,9", 1668, 2388, 264, corner: 36, .plain),
        .init("iPad Pro (12.9-inch) (4th generation)", "iPad8,11 iPad8,12", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad Pro (11-inch) (1st generation)", "iPad8,1 iPad8,2 iPad8,3 iPad8,4", 1668, 2388, 264, corner: 36, .plain),
        .init("iPad Pro (12.9-inch) (3rd generation)", "iPad8,5 iPad8,6 iPad8,7 iPad8,8", 2048, 2732, 264, corner: 36, .plain),
        .init("iPad (7th generation)", "iPad7,11 iPad7,12", 1620, 2160, 264, corner: 0, .button),
        .init("iPad Pro (10.5-inch)", "iPad7,3 iPad7,4", 1668, 2224, 264, corner: 0, .button),
        .init("iPad Pro (12.9-inch) (2nd generation)", "iPad7,1 iPad7,2", 2048, 2732, 264, corner: 0, .button),
        .init("iPad (6th generation)", "iPad7,5 iPad7,6", 1536, 2048, 264, corner: 0, .button),
    ]
}
