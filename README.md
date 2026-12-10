<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/icon-dark.png">
    <source media="(prefers-color-scheme: light)" srcset="assets/icon/icon.png">
    <img src="assets/icon/icon.png" alt="Portal icon" width="108" height="108">
  </picture>
</p>

<h1 align="center">Portal</h1>

<p align="center">Animate elements between screens, flow scrolling headers into navigation bars, and mirror views in SwiftUI.</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-17%2B-007AFF?style=flat" alt="iOS and iPadOS 17 or later">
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
.package(url: "https://github.com/Aeastr/Portal.git", from: "4.0.0")
```

Add the product you need to your app target:

| Product | Use |
| --- | --- |
| `PortalTransitions` | Animate an element between screens on iOS 17 and later. |
| `PortalHeaders` | Flow a scrolling header into the navigation bar on iOS 18 and later. |
| `_PortalPrivate` | Mirror a live view with `_UIPortalView` on iOS 17 and later. |

## Usage

Wrap the screens in `PortalContainer`, mark matching views as a source and destination, then apply a transition. For a complete example, see [Getting started with transitions](Sources/PortalTransitions/Documentation.docc/GettingStarted/BasicUsage.md).

`PortalHeaders` has a separate [getting started guide](Sources/PortalHeaders/Documentation.docc/GettingStarted/BasicUsage.md). `_PortalPrivate` uses a private UIKit API; its [mirroring guide](Sources/_PortalPrivate/Documentation.docc/GettingStarted/UsingPortalPrivate.md) covers the behavior and requirements.

## Documentation

- [Element transitions](Sources/PortalTransitions/Documentation.docc/PortalTransitions.md)
- [Flowing headers](Sources/PortalHeaders/Documentation.docc/PortalHeaders.md)
- [Live view mirroring](Sources/_PortalPrivate/Documentation.docc/_PortalPrivate.md)

Each product has a DocC catalog with guides and API documentation. Build documentation in Xcode to browse it.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE).
