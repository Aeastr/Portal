# Shared element transitions

Mark the corresponding elements and let navigation drive the transition.

```swift
@Namespace private var elements

var body: some View {
    NavigationStack {
        NavigationLink(value: photo) {
            Thumbnail(photo)
                .sharedElementSource(id: photo.id, in: elements)
        }
        .navigationDestination(for: Photo.self) { photo in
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

## Content layer and presentation layer

The **content layer** is the app's normal view hierarchy. Both the **source**
and the **destination** live here. These names stay the same on the return trip.
Each endpoint keeps its layout, scroll position, and clipping.

The **presentation layer** is Portal's temporary overlay in the same window.
During movement, Portal hides the inline views and draws one moving representation
in the overlay. Portal converts endpoint bounds into the overlay's coordinate
space, so the app does not need absolute positioning. Multiple elements can
share the same navigation transition.

The **handoff** happens when movement ends. By default, once the views align,
Portal reveals the arriving inline view at full opacity and fades the overlay
out over 100 milliseconds. For example, when album art returns partly behind a
toolbar, the toolbar gradually covers that part of the artwork. There is no
fade during the trip. If the endpoint is missing or the frames disagree by a
point or more, Portal removes the overlay immediately to avoid a double image.
A new flight for the same element removes any remaining overlay.

Apply the modifier to a common ancestor of the markers, or after each marker
for independent settings. The endpoint that becomes visible supplies the setting.

```swift
.sharedElementFade(.onSource, fadeIn: true)
```

Use `.always` for both endpoints, `.onSource` for the original view,
`.onDestination` for the detail view, or `.never` for an immediate handoff.
A cancelled dismissal lands on the destination. The optional fade-in takes
the inline view from 85% to full opacity over the first 60 milliseconds of
the overlay fade. The default is `.always` with fade-in off.

## From a toolbar item to a sheet

The **Profile** tab in the example app matches a toolbar avatar to an image
inside a sheet with `.presentationDetents([.fraction(0.8)])`. See
`Screens/ToolbarProfileExample.swift` for the source and destination markers.

When opening, Portal follows UIKit's transition timing so changes to the sheet's
insets do not leave the element short of its destination. After a drag, Portal
measures the remaining travel to UIKit's dismissal position, which can lie
beyond the window edge. The element follows the spring through overshoot
and returns to the inline frame before the overlay fades. A cancelled drag
returns to the sheet.

## Source visibility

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
`Animatable` for its own values, as the example app's album cover does for its
corner radius. Different view
structures use a geometry transition with a handoff at the endpoint. By default,
only the overlay fades.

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
