<p align="center"><img src="docs/logo.png" width="96" alt="PinDrop logo, a red and white paper plane pointing down"></p>
<h1 align="center">PinDrop</h1>
<p align="center">A Mac app that sets your iPhone's location.<br>Pick a spot on the map, press one button, and press another to go back.</p>
<p align="center"><a href="https://krishadya.github.io/PinDrop/">Website</a></p>

![PinDrop planning a bike ride across Paris, from the Eiffel Tower to the Louvre](docs/screenshots/route.png)

## What it does

- Set your iPhone or iPad to any place on the map
- Drive, bike or walk a route at a realistic speed
- Reset to your real location with one button
- Save Home, Work and your favorite places
- Control it from the menu bar

![PinDrop in dark mode with the iPhone set to the Eiffel Tower](docs/screenshots/dark.png)

## Use it

You need a Mac with macOS 26, an iPhone or iPad with iOS 17.4 or later, and a cable.

1. [Download PinDrop](https://krishadya.github.io/PinDrop/download.html), drag it to Applications and open it from there. If macOS stops it, choose Open Anyway in System Settings, under Privacy & Security.
2. Plug in your iPhone, unlock it and tap Trust.
3. Turn on Developer Mode in Settings, under Privacy & Security.

To use Wi-Fi instead of the cable, you also need Xcode 27 on your Mac, and to have plugged in your iPhone once with Xcode open.

To build it yourself, open `PinDrop.xcodeproj` in Xcode 27 and press Run.

## Good to know

- Tested on an iPhone 14 Pro with iOS 26.2. iPads have only been tried on simulators.
- Apps can tell when a location is simulated, and some games and services ban accounts for it.

Built with Swift, SwiftUI and MapKit. Uses [idevice](https://github.com/jkcoxson/idevice) and a [public copy](https://github.com/doronz88/DeveloperDiskImage) of Apple's developer support file.
