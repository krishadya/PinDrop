import SwiftUI

/// PinDrop also runs itself as a small helper that talks to the iPhone. A helper that gets stuck can
/// be stopped without touching the app.
@main
enum Main {
    static func main() {
        if CommandLine.arguments.dropFirst().first == IPhoneHelper.flag {
            IPhoneHelper.run(Array(CommandLine.arguments.dropFirst(2)))
        } else {
            PinDropApp.main()
        }
    }
}
