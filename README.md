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

Add the **Portal** product to your app target and use `import Portal` for all three components:

| Component | Use |
| --- | --- |
| `Lift` | Lift live content on iOS/iPadOS 16+. |
| Shared element modifiers | Transition elements between screens on iOS/iPadOS 16+. |
| `CollapsingHeader` | Flow a scrolling header into its navigation item on iOS/iPadOS 18+. |

The package can be added to apps targeting **iOS 12+ or macOS 10.15+**. Each component
declares its own availability, so older apps can import the package and use
`if #available(iOS 16, *)` around supported features, with their existing interface
as the fallback. The badges above show the minimum version that runs the components.
Swift 6.2 remains the compiler requirement. The components use UIKit; native macOS
header support from 6.1 is retired in this release.

On iOS 18+, lifted content and custom shared element transitions use the supplied
SwiftUI animation for their UIKit geometry. On iOS 16–17, that movement uses a
0.35-second ease-in-out animation; SwiftUI content still receives the original
transaction. Navigation and sheet transitions follow UIKit's transition coordinator
on all supported versions. Shared element styling morphs require iOS 17+; iOS 16
animates geometry and hands off to the destination's styling. Headers follow their
containing scroll view's actual offset, including programmatic scrolling and restoration.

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

On iOS 18+, put the header directly in its screen's scroll view:

```swift
NavigationStack {
    ScrollView {
        CollapsingHeader("Photos", subtitle: "My Collection", compact: .titleAndAccessory) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 64))
        }
        PhotoGrid()
    }
}
```

The header installs its compact content in that screen's navigation item. The title
and accessory move continuously, with real inline and navigation content at the endpoints.
See [collapsing headers](Sources/Portal/Documentation.docc/CollapsingHeaders.md).

## Documentation

- [Portal components](Sources/Portal/Documentation.docc/Portal.md)
- [Collapsing headers](Sources/Portal/Documentation.docc/CollapsingHeaders.md)

The Portal target has one DocC catalog with guides and API documentation. Build documentation in Xcode to browse it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE).
