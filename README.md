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

<table>
  <tr>
    <td align="center" width="50%">
      <img src="https://github.com/user-attachments/assets/e4e85ffb-71ad-4255-88dd-d74f5b6696aa" alt="Portal Lift expanding a wheel picker above its layout" width="420">
    </td>
    <td align="center" width="50%">
      <!-- Replace the placeholder below with: <img src="SECOND_GIF_URL" alt="Describe the second demo" width="420"> -->
      <em>Second preview coming soon.</em>
    </td>
  </tr>
</table>

## Installation

Add Portal with Swift Package Manager:

```swift
.package(url: "https://github.com/Aeastr/Portal.git", from: "7.0.0")
```

Link the **Portal** product and add `import Portal`.
Requires Swift 6.2+ and iOS/iPadOS 16+ (18+ for collapsing headers).
See [compatibility details](Sources/Portal/Documentation.docc/Portal.md) for older deployment targets.

## Components

| Component | Use |
| --- | --- |
| [Lift](#lift) | Expand live content above its layout. |
| [Shared elements](#shared-elements) | Transition matching views between screens. |
| [Collapsing headers](#collapsing-headers) | Move scrolling headers into the navigation bar. |

## Lift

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

[Placement, dismissal, and more →](Sources/Portal/Documentation.docc/LiftingContent.md)

## Shared elements

Give matching views the same ID and namespace; navigation drives the transition.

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

[Styling, sheets, and more →](Sources/Portal/Documentation.docc/SharedElements.md)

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
- [Example app](Examples/PortalExample/README.md)
- [Migrating from 6.1 to 7](Sources/Portal/Documentation.docc/MigratingFrom6.md)

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE).
