# Mirroring Views

Use `_PortalPrivate` to animate a live view instance through Apple's private `_UIPortalView` API.

## Requirements

`_PortalPrivate` targets iOS 17 and later. It uses a private UIKit API, which may change in an iOS update or affect App Store review. Keep source and destination views the same size.

## How it differs

| | `PortalTransitions` | `_PortalPrivate` |
| --- | --- | --- |
| Transition content | Rendered layer | Live view mirror |
| View instance | Snapshot during transition | Shared with the source |
| Source and destination size | Can differ | Must match |

## Mark a source and destination

Use the same ID and namespace at both ends of the transition:

```swift
import _PortalPrivate
import SwiftUI

@Namespace private var portalNamespace

PortalContainer {
    MyView()
        .portalSourcePrivate(id: "item", in: portalNamespace)

    PortalPrivateDestination(id: "item", in: portalNamespace)
        .portalPrivateTransition(
            id: "item",
            in: portalNamespace,
            isActive: $showDetail
        )
}
```

Place the source and destination in the views that participate in your presentation flow. The transition modifier follows the presentation state. For an item-based example, see `PortalPrivateExampleCardGrid` in the package sources.

## Runtime name handling

The bridge encodes the `_UIPortalView` class name at build time and decodes it at runtime. This keeps the literal class name out of the compiled string table; the runtime still uses the private class.
