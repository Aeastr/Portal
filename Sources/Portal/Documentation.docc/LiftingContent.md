# Lifting content

Declare one live piece of content and change its presentation with a binding.

On macOS 15+, `Lift(isPresented: $expanded)` stays inside the window. Use `Lift(isPresented: $expanded, boundary: .screen)` to let the same control extend beyond the window in a child panel. The source keeps its layout footprint. For two independently laid-out views use <doc:SharedElements>.

On visionOS 2+, see <doc:SpatialPresentations> for window depth, ornaments and volumes.

## iOS placement and dismissal

```swift
import Portal
import SwiftUI

struct AdjustableControl: View {
    @State private var expanded = false
    @State private var value = 0.5

    var body: some View {
        Lift(isPresented: $expanded) {
            VStack {
                Button(expanded ? "Done" : "Adjust") { expanded.toggle() }
                Slider(value: $value)
            }
            .padding()
            .frame(width: expanded ? 280 : 140)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
            .scaleEffect(expanded ? 1.08 : 1)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: expanded)
        .liftDismissal(.outsideInteraction)
    }
}
```

The source keeps its inline footprint while its content is lifted. Changes to the
content's frame and scale are independent of the surrounding layout. The same
hosting controller and SwiftUI subtree remain alive through opening and returning.
Keep stateful controls at the same structural position when changing their appearance.

During an animated return, touches on the moving control or its inline slot reach
the same live content. The control can set the binding back to `true` to reopen
before the return finishes. Outside dismissal and background blocking end as
soon as the return starts.

After an animated return, a snapshot fades out above any overlapping toolbars
from full opacity to transparent over 0.1 seconds. The live control responds
immediately. To start at 80% opacity and fade over a quarter of a second, apply
`.liftFade(duration: 0.25, opacity: 0.8)` to `Lift`. Both parameters are optional.
A lower starting opacity reveals more of the toolbar immediately.

Use `.liftFade(.never)` to skip the fade. Reduce Motion or a zero duration or
opacity also skips it.

Use `.animation(_:value:)`, `withAnimation`, or a transaction. A nil animation or
disabled animations updates placement immediately. Reduce Motion also avoids movement.
Portal does not supply a separate animation modifier.

`Lift` is available on iOS 16 and later. On iOS 18+, placement follows the supplied
SwiftUI animation through UIKit's native bridge. On iOS 16–17, placement uses an
interruptible 0.35-second ease-in-out animation. The hosted SwiftUI content receives
the original transaction on every version.

Modifiers inside the content closure travel with the content. Modifiers outside
`Lift` configure its inline slot. Environment values are forwarded into the hosted
content on updates. A lift closes if its source is removed or moves to another window.

## Placement and dismissal

Apply `.liftConstrainedToWindow(.always)` to a `Lift` that expands near an edge.
Portal uses the hosted SwiftUI animation to interpolate the frame between the
live source and the expanded destination, fitting each step inside the window.
Resize the content around its center with the same animation. Portal centers
oversized content on any axis where it cannot fit. Use
`.liftConstrainedToWindow(.never)` to restore the default transition.

For a UIKit view that draws its own intermediate sizes, call
`context.environment.liftGeometry?.updateTransitionProgress(progress)` in
`updateUIView` with the same fraction used for drawing, from 0 inline to 1
expanded. Supply every update, including the inline state before opening.
Pass `nil` to resume automatic sampling.

The default placement aligns the source and expanded centers. `.liftPlacement(.source(anchor:
.topLeading))` preserves the top-leading point; `.liftPlacement(.centered)` centers
within the available window or display pane. A source offset provides a preferred
position before avoidance, for example `.liftPlacement(.source(offset: CGSize(width: 0, height: 36)))`
when a design deliberately calls for an offset. Offsets are optional; the toolbar
example uses the default source anchoring.

### Avoiding edges and occupied areas

Lift defaults to 16-point edge spacing and an 8-point clearance around the status
area, display cutouts, display divisions and keyboard. It checks individual regions,
so a status capsule in a corner leaves the rest of the top edge available.
Display occlusions, divisions and corner bar geometry use the system's iOS 27.1+
region APIs. Earlier systems use the status-bar frame and keyboard layout guide.

Safe-area avoidance is optional. Configure the policy on a lift or a containing view:

```swift
.liftAvoidance(.statusArea, .displayCutouts, .displayDivisions, .keyboard)
```

Add `.safeArea` to avoid the window's safe-area boundaries, or use `.automatic`
for the defaults and `.unrestricted` to omit system exclusions and edge spacing.
Tab-bar avoidance is opt-in:

```swift
.liftAvoidance(.automatic, .tabBar)
```

This avoids visible tab-bar regions rather than excluding the whole edge. A lift
aligned with a vertical tab bar stays in that column when its final size fits
between the status area and tab bar, moving along the column if needed. It moves
sideways when there is no clear fit there. Hidden bars do not reserve space.

Extra spacing is optional:

```swift
.liftAvoidance(.automatic, .safeArea,
    edgeInsets: EdgeInsets(top: 16, leading: 24, bottom: 16, trailing: 24),
    clearance: 12,
    excluding: []
)
```

`excluding` accepts additional rectangles in the source window's coordinates.
The measured control includes its caption and capsule. Custom UIKit content reports
its complete final size through `UIViewRepresentable.sizeThatFits`, while its drawing
can interpolate independently. No visual-overflow modifier or manual caption allowance
is needed.

Lift resolves that final geometry before starting a presentation and keeps the
result throughout the flight. Intermediate drawing/layout samples do not choose a
new destination. Changing `liftPlacement` while opening measures the new content
and retargets the lift with the new transaction. Changes to the source, window,
keyboard or excluded regions also update placement. Ordinary value changes
preserve the animation.

Placement chooses the nearest position that fits the visible content and avoids
the excluded regions, keeping it on its source's side of a display division.
It preserves content size. If no position fits, it minimizes overlap without
shrinking the view. Regions are queried again as the window, keyboard or toolbar moves.

`.liftDismissal(.outsideInteraction)` closes on outside taps and scrolling. Taps are
consumed; scrolling continues in the underlying interface. Choose `.outsideTap`,
`.outsideScroll`, or `.disabled` to control these behaviors. Accessibility Escape
closes an active lift. Programmatic dismissal sets the binding to false.

Use `.liftDismissal([.outsideTap, .blocksBackgroundInteraction])` to close
on a tap while keeping drags outside the lift from scrolling the underlying view.

The standard environment `dismiss` remains owned by the enclosing SwiftUI
presentation. Set the lift's binding to close just the lift.

## Inline geometry for custom UIKit content

On iOS the content closure can accept the inline geometry directly. Pass a
frame lookup to a control that needs to track its original touch area during a drag.

```swift
Lift(isPresented: $expanded) { geometry in
    MyControl(sourceFrame: { view in
        geometry.sourceFrame(in: view, presentation: true)
    })
}
```

The zero-argument closure still works. Lift also supplies the same geometry through
`EnvironmentValues.liftGeometry`. A
`UIViewRepresentable` can read `context.environment.liftGeometry` and call
`sourceFrame(in: view)` to convert the original inline bounds into its own coordinate
space, including while it is lifted. Use this model geometry to calculate layout
and animation targets. For hit testing or gesture tracking during an animation,
use `sourceFrame(in: view, presentation: true)` to follow the visible position.
Those coordinates match the destination's presentation state, which can differ
from newly updated layout bounds. Custom drawing should use the same animation
progress for both its size and its internal positions. The result is nil for detached views
or views in different windows. Queries do not trigger SwiftUI updates when the source moves.

Call `availableBounds(in: view)` before or during a lift to measure the space
in the source pane. Compare it with `sourceFrame(in: view)` to choose which
way a gesture should expand. The bounds include the lift's edge insets and
any requested safe-area limits. Portal fits the measured view around individual
obstacles such as the keyboard and tab bars when it places the lift.

`sourceView` provides read-only access to the package-owned inline anchor for UIKit
coordinate-space and ancestor inspection. Leave its layout and ownership to Portal.
The content decides how to use this information for its own drawing or gestures;
no extra anchor view or source object is needed at the call site.

## Validation examples

The example app's `Screens/LiftExample.swift` includes horizontal and vertical
scrolling wheels, direct number entry, an independent scale effect, and a scrolling
parent. Exercise it on a device to check
gesture continuity, keyboard focus, outside scrolling, rapid reversal, and rotation
with your content.
