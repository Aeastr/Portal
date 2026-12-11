# Migrating from 6.1 to 7

Portal 7 replaces the previous transition engine. Add the `Portal` package product,
and use `import Portal`. The new components require iOS or iPadOS 16 or later.
The package itself accepts iOS 12 deployment targets; guard component use with
`if #available(iOS 16, *)` in apps that also run on older systems.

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

The old `PortalTransitions` product supplies migration diagnostics only. It does not
compile or run the 6.1 overlay-window engine.

Automatic navigation matching replaces manual timing and completion callbacks.
Applications that used raw frame configuration or `transferActivePortal` should
review their interaction explicitly: change the destination's matching ID with the
selected item, and keep its corresponding source identifiable. A matching pair uses
one source window; transitions between separate windows are not supported.

PortalHeaders is independent of this migration.
