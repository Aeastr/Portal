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
  <img src="https://img.shields.io/badge/Swift-6.2%2B-F05138?style=flat" alt="Swift 6.2 or later">
  <a href="https://github.com/Aeastr/Portal/actions/workflows/build.yml"><img src="https://github.com/Aeastr/Portal/actions/workflows/build.yml/badge.svg" alt="Build"></a>
</p>

## Preview

<p align="center">
  <img src="assets/preview.gif" alt="A Portal transition between screens" width="600">
</p>

## Installation

Add Portal with Swift Package Manager:

```swift
.package(url: "https://github.com/Aeastr/Portal.git", from: "7.0.0")
```

Add the product you need to your app target:

| Product | Use |
| --- | --- |
| `Portal` | Lift live content and transition shared elements on iOS 16 and later. |
| `PortalHeaders` | Flow a scrolling header into the navigation bar on iOS 16 and later (macOS 15+). |
| `PortalTransitions` | Migration diagnostics for 6.1; use `Portal` for new code. |

The package can be added to apps targeting **iOS 12+ or macOS 10.15+**. Each component
declares its own availability, so older apps can import the package and use
`if #available(iOS 16, *)` around supported features, with their existing interface
as the fallback. The badges above show the minimum version that runs the components.
Swift 6.2 remains the compiler requirement.

On iOS 18+, lifted content and custom shared element transitions use the supplied
SwiftUI animation for their UIKit geometry. On iOS 16–17, that movement uses a
0.35-second ease-in-out animation; SwiftUI content still receives the original
transaction. Navigation and sheet transitions follow UIKit's transition coordinator
on all supported versions. Shared element styling morphs require iOS 17+; iOS 16
animates geometry and hands off to the destination's styling. Headers use native SwiftUI scroll tracking on iOS 18+
and a UIKit scroll observer on iOS 16–17; iOS 16 uses ease-in-out header snapping.

## Usage

To install the examples on an iPhone or iPad, open
[PortalExample.xcodeproj](Examples/PortalExample/PortalExample.xcodeproj), select your
signing team, and run the `PortalExample` scheme. The app links to this local checkout.
See the [device example guide](Examples/PortalExample/README.md) for details.

```swift
import Portal

Lift(isPresented: $expanded) {
    MyControl()
        .frame(width: expanded ? 280 : 140)
        .scaleEffect(expanded ? 1.08 : 1)
}
.animation(.spring(), value: expanded)
.liftDismissal(.outsideInteraction)
```

`Lift` retains the same content while it occupies the presentation layer. For screen
transitions, mark the corresponding views with `.sharedElementSource(id:in:)` and
`.sharedElementDestination(id:in:)`; navigation drives the transition. Both install
their presentation layer in the source's existing window automatically.

Use `.liftAvoidance(...)` to customize edge spacing, status-area and camera-cutout
avoidance, optional safe-area constraints, and additional excluded rectangles.
`.liftAvoidance(.automatic, .tabBar)` also avoids visible tab bars, keeping a
toolbar lift in the vertical gap when it fits and moving it sideways when needed.

Shared element sources stay hidden while their destination is presented. Pass
`hidesWhilePresented: false` to `sharedElementSource` to show the source again after
the opening animation, including behind a sheet.

See [lifting content](Sources/Portal/Documentation.docc/LiftingContent.md),
[shared element transitions](Sources/Portal/Documentation.docc/SharedElements.md), and
the [6.1 → 7 migration guide](Sources/Portal/Documentation.docc/MigratingFrom6.md).

`PortalHeaders` has a separate [getting started guide](Sources/PortalHeaders/Documentation.docc/GettingStarted/BasicUsage.md).

## Documentation

- [Lift and shared elements](Sources/Portal/Documentation.docc/Portal.md)
- [Flowing headers](Sources/PortalHeaders/Documentation.docc/PortalHeaders.md)

Each product has a DocC catalog with guides and API documentation. Build documentation in Xcode to browse it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE).
