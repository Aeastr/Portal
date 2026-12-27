# Shared element transitions

Mark corresponding views with the same ID and namespace. On iOS 16+ navigation can drive the transition automatically. On iOS 16+, macOS 15+ and visionOS 2+ you can supply state or progress. See <doc:SpatialPresentations> for depth along the path.

## Drive a custom transition

Attach one of the following modifiers to a view that stays mounted for both directions. It controls every pair in the namespace, including markers in other hosting hierarchies.

```swift
.sharedElementTransition(isPresented: expanded, in: elements)
```

Change `expanded` in `withAnimation` to choose the animation. A plain state change uses a 0.35-second ease-in-out. For direct manipulation, supply progress instead.

```swift
.sharedElementTransition(progress: fraction, in: elements)
```

At 0 the source is visible. At 1 the destination is visible. Intermediate values move the live destination host between the measured frames. Keep both endpoints laid out, even during dismissal. Removing a marker cancels the flight. Use one driver per namespace and one pair for each ID. The driver takes precedence over automatic navigation matching. Reduce Motion switches endpoints without traveling.

The default boundary is `.automatic`. It uses a window-local surface for a pair in one window. On macOS it uses a temporary screen-space window for a cross-window pair. Pass `boundary: .window` to disallow crossing windows or `boundary: .screen` on macOS to request screen space explicitly. See <doc:MenuBar> for a complete pair.

## Automatic iOS navigation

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

## Content and presentation layers during iOS navigation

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
.sharedElementFade(.onSource)
```

Use `.always` for both endpoints, `.onSource` for the original view,
`.onDestination` for the detail view, or `.never` for an immediate handoff.
A cancelled dismissal lands on the destination. The default is `.always`.
Only the overlay changes opacity during the handoff.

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
