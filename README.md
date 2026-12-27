<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/icon-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/icon/icon.png">
    <img src="assets/icon/icon.png" alt="Portal icon" width="108" height="108">
  </picture>
</p>

<h1 align="center">Portal</h1>

<p align="center">Lift live content above its layout, transition elements between screens, and flow scrolling headers into navigation bars.</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-16%2B-007AFF?style=flat" alt="Components support iOS and iPadOS 16 or later">
  <img src="https://img.shields.io/badge/macOS-15%2B-007AFF?style=flat" alt="Lift and shared elements support macOS 15 or later">
  <img src="https://img.shields.io/badge/visionOS-2%2B-007AFF?style=flat" alt="Spatial presentations support visionOS 2 or later">
  <img src="https://img.shields.io/badge/Xcode-27.2%2B-007AFF?style=flat" alt="Xcode 27.2 or later for iOS builds">
  <br>
  <a href="https://github.com/Aeastr/Portal/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush"><img src="https://img.shields.io/github/actions/workflow/status/Aeastr/Portal/ci.yml?branch=main&amp;event=push&amp;label=Release" alt="Release branch (main) CI for iOS and macOS"></a>
  <a href="https://github.com/Aeastr/Portal/actions/workflows/ci.yml?query=branch%3Adev+event%3Apush"><img src="https://img.shields.io/github/actions/workflow/status/Aeastr/Portal/ci.yml?branch=dev&amp;event=push&amp;label=Dev" alt="Development branch CI for iOS and macOS"></a>
</p>

## Installation

Add Portal with Swift Package Manager:

```swift
.package(url: "https://github.com/Aeastr/Portal.git", from: "7.0.0")
```

To try changes integrated for the next release, choose **Branch**
and enter `dev` in Xcode, or use this dependency in `Package.swift`:

```swift
.package(url: "https://github.com/Aeastr/Portal.git", branch: "dev")
```

Update the package in Xcode or run `swift package update Portal` to pick up
the latest [development changes](CONTRIBUTING.md#testing-with-dev).

Link the **Portal** product and add `import Portal`. Build with Xcode 27.2 or later for the iOS 27.2 SDK.

The package declares iOS 12, macOS 10.15 and visionOS 2 as its minimums. Apps targeting earlier versions than a component requires can guard its use with `#available`. [Compatibility details](Sources/Portal/Documentation.docc/Portal.md)

Upgrading from 6.1? Replace the separate products with `Portal`, then update your transition markers and headers. [Migration guide](Sources/Portal/Documentation.docc/MigratingFrom6.md)

## Components

| Component | Use | iOS / iPadOS | macOS | visionOS |
| --- | --- | --- | --- | --- |
| [Lift](#lift) | Expand live content above its layout. | 16+ | 15+ | 2+ |
| [Shared elements](#shared-elements) | Transition matching views between screens. | 16+ | 15+ | 2+ |
| [Collapsing headers](#collapsing-headers) | Move scrolling headers into the navigation bar. | 18+ | — | — |

## Lift

<p align="center">
  <img src="assets/previews/wheel.gif" alt="Portal Lift expanding a wheel picker above its layout" width="600">
</p>

Expand live content above its layout with a binding.

```swift
Lift(isPresented: $expanded) {
    MyControl()
        .frame(width: expanded ? 280 : 140)
        .scaleEffect(expanded ? 1.08 : 1)
}
.animation(.spring(), value: expanded)
.liftDismissal(.outsideInteraction)
```

[Placement, dismissal, and more →](Sources/Portal/Documentation.docc/LiftingContent.md) · [Mac Lift example →](Examples/MacLift/README.md)

## Shared elements

<p align="center">
  <img src="assets/previews/morph.gif" alt="Portal transitioning album artwork from a grid into an album detail screen" width="600">
</p>

Give matching views the same ID and namespace. On iOS, navigation can drive the transition automatically. On all supported platforms, use `.sharedElementTransition(isPresented: expanded, in: elements)` or supply `progress:` for custom presentations.

```swift
@Namespace private var elements

var body: some View {
    NavigationStack {
        NavigationLink {
            PhotoImage(photo)
                .sharedElementDestination(id: photo.id, in: elements)
        } label: {
            Thumbnail(photo)
                .sharedElementSource(id: photo.id, in: elements)
        }
    }
}
```

[Styling, sheets, and more →](Sources/Portal/Documentation.docc/SharedElements.md) · [Custom transitions →](Sources/Portal/Documentation.docc/SharedElements.md#drive-a-custom-transition)

### visionOS

In a window, apply `.liftDepth(24)` to a Lift or `.sharedElementDepth(.arc(32))` to a pair’s common ancestor. Use `.liftOrnament` to move controls to a window edge and `LiftVolume` to present a separate 3D scene.

[Spatial presentations](Sources/Portal/Documentation.docc/SpatialPresentations.md) · [Record shelf example](Examples/PortalExample/README.md#visionos-record-shelf)

### macOS menu bar

https://github.com/user-attachments/assets/d6240e43-b1f1-4802-9fa2-ee01effa3636

Move album artwork from a menu bar item into a panel and back. Mark the artwork in both views with the same ID and namespace, then drive `.sharedElementTransition(progress:in:)` with the panel’s animation or a trackpad gesture.

[Menu bar guide →](Sources/Portal/Documentation.docc/MenuBar.md) · [Now Playing, Assistant, and Focus Timer examples →](Examples/MenuBar)

## Collapsing headers

Place a header in your scroll view to move its title into the navigation bar.

```swift
NavigationStack {
    ScrollView {
        CollapsingHeader("Photos", subtitle: "My Collection")
        PhotoGrid()
    }
}
```

[Accessories, snapping, and more →](Sources/Portal/Documentation.docc/CollapsingHeaders.md)

## Documentation

- [Component guides and API reference](Sources/Portal/Documentation.docc/Portal.md) — build documentation in Xcode to browse the full reference.
- [iOS example app](Examples/PortalExample/README.md) · [macOS examples](Examples/README.md#macos)
- [Migrating from 6.1 to 7](Sources/Portal/Documentation.docc/MigratingFrom6.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE).
