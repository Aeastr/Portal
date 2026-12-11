# Shared element transitions

Mark the corresponding elements and let navigation drive the transition.

```swift
@Namespace private var elements
@State private var selected: Photo?

var body: some View {
    NavigationStack {
        Button { selected = photo } label: {
            Thumbnail(photo)
                .sharedElementSource(id: photo.id, in: elements)
        }
        .navigationDestination(item: $selected) { photo in
            VStack {
                PhotoImage(photo)
                    .sharedElementDestination(id: photo.id, in: elements)
                PhotoDetails(photo)
            }
        }
    }
}
```

Apply each marker after the frame and styling that belong to that endpoint. Keep
identifiers unique for each role within a namespace and window. Ambiguous pairs
are left in their normal locations rather than choosing an arbitrary endpoint.

The markers own local hosting controllers. A per-window coordinator observes their
appearance and the enclosing UIKit transition coordinator. During movement, the
endpoints are hidden and one temporary SwiftUI representation draws in the
presentation layer. Its content changes from the source's configuration to the
destination's configuration. The final endpoint becomes visible when the transition
finishes; cancellation restores the original endpoint. Multiple matched pairs can
participate in the same navigation transaction.

The source stays hidden while its destination is presented by default, preserving
its inline space. This avoids a duplicate appearing behind a sheet on a wider
display. A cancelled dismissal keeps the source hidden; a completed return reveals
it. To show the source again after the opening animation, use:

```swift
Thumbnail(photo)
    .sharedElementSource(id: photo.id, in: elements, hidesWhilePresented: false)
```

Both endpoints hide during the transition itself with either setting. The option
can change while the destination is presented.

Use the same view structure at both endpoints to interpolate internal layout,
corner radius, font size, and other animatable values. A custom view can conform to
`Animatable` for its own values, as the example's symbol tile does. Different view
structures use a geometry transition with a handoff at the endpoint. There is no
crossfade between partially transparent copies.

The markers are available on iOS 16 and later. Navigation and sheet movement samples
UIKit's presentation-layer motion, including spring easing and interactive reversal.
The flight uses one fixed window canvas, and a shared playhead controls its geometry
and styling. For custom
conditional transitions, iOS 18+ follows the supplied SwiftUI animation; iOS 16–17
uses a 0.35-second ease-in-out animation for overlay movement.
Internal styling morphs require iOS 17+. On iOS 16, the source representation moves
and scales with the native transition, then hands off to the destination's styling.

The endpoint views retain separate SwiftUI identities. Share values through bindings
or a model when both endpoints edit the same data. Use `Lift` for one persistent subtree.

The same markers can be placed across a `.sheet`. A custom conditional layout needs
an animated state transaction; two permanently visible markers alone do not request
movement. Source and destination must belong to the same window. The last source
frame is retained for a return when its original row is no longer mounted.

## Device validation

The example app's `Screens/SharedElementExample.swift` provides navigation and sheet
cases. Exercise push/pop, cancelled interactive back gestures, interactive sheet
dismissal, a disappearing source row, and layout changes on a device.
