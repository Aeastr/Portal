# Migrating from 6.1 to 7

Portal 7 replaces the previous transition engine. Add the `Portal` package product,
and use `import Portal`. Lift and shared elements require iOS or iPadOS 16 or later;
CollapsingHeader requires iOS or iPadOS 18 or later.
Build with the iOS 27.1 SDK or later. In apps that also run on iOS 15,
guard Lift and shared elements with `if #available(iOS 16, *)` and headers
with `if #available(iOS 18, *)`.

| Portal 6.1 | Portal 7 |
| --- | --- |
| `PortalContainer { ... }` | Remove the container; the presentation layer is automatic. |
| `.portal(id: id, as: .source, in: namespace)` | `.sharedElementSource(id: id, in: namespace)` |
| `.portal(id: id, as: .destination, in: namespace)` | `.sharedElementDestination(id: id, in: namespace)` |
| `.portal(item: item, ...)` | Pass `item.id` to the matching marker. |
| `.portalTransition(...) { layer }` | Remove the modifier and layer builder; navigation drives matching endpoints. |
| `CrossModel`, `PortalInfo` | Remove manual registration and visibility management. |
| A persistent interactive overlay | `Lift(isPresented:) { content }` |
| Animation configuration closures | Ordinary content modifiers and SwiftUI animation transactions. |
| Group transition IDs | Give each pair a matching ID in the same namespace and navigation transition. |
| `PortalTransitions`, `PortalHeaders`, or `_PortalPrivate` | Link the `Portal` product and use `import Portal`. |
| `.portalSourcePrivate(...)` and `.portalPrivateTransition(...)` | Mark the source and destination with matching shared-element IDs. Remove the private transition modifier. |
| `PortalHeaderView()` plus root `.portalHeader(...)` | `CollapsingHeader(title, subtitle:)` inside the screen's scroll view. |
| `.portalHeaderDestination(...)` | Remove it; the header owns its navigation-item content. |
| Header `displays: [.title, .accessory]` | `compact: .titleAndAccessory` on the header. |
| Root accessory builder | Move the builder into `CollapsingHeader(...) { accessory }`. |
| Header snapping | Defaults to `.none`; optional snapping now changes the actual scroll offset. |

Portal 7 has one product and implementation target. Remove the old products from your
app's dependencies. Unavailable legacy declarations inside Portal provide migration
diagnostics after you update the import; the previous engines have been removed.

Automatic navigation matching replaces manual timing and completion callbacks.
Applications that used raw frame configuration or `transferActivePortal` should
review their interaction explicitly: change the destination's matching ID with the
selected item, and keep its corresponding source identifiable. A matching pair uses
one source window; transitions between separate windows are not supported.

Headers now target iOS/iPadOS 18+; native macOS header support from 6.1 is retired.
The new header uses Dynamic Type title/headline typography and measures its own collapse
distance. Legacy font and transition-range tokens are not carried forward. See
<doc:CollapsingHeaders> for the component's layout, scroll, and navigation behavior.
