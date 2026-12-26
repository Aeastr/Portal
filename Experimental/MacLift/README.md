# Experimental Lift on macOS

This demo imports the root Portal product.

This standalone app compares two ways to present one live control. Run `./run.sh` for Wheels or `./run.sh --date` for Date from this folder with Xcode 27.1 or later selected. Use `./run.sh --build` to build `../../.build/Experimental/MacLift/Lift.app` without launching it. The demo targets macOS 15+.

## Compare the boundaries

Choose a boundary in the footer, then open the date at the trailing edge of the toolbar.

- **Screen** is the default. The strip grows around the date and can extend beyond the app window. Click tomorrow on the overhanging part. Move the app near the edge of the display to see the strip shift inward.
- **Window** fits the strip below the toolbar. The selected day stays aligned with the original slot as the strip opens toward the leading edge.

In **Wheels**, drag Target or Result horizontally and kg vertically. Click a neighbouring number to select it, or click the selected number to type a value from 0 to 100 and press Return. In **Date**, drag across a month boundary or click a day and let the strip settle. Today resets the date. Escape, an outside click or an outside scroll dismisses either wheel.

## Implementation

[Lift.swift](../../Sources/Portal/Mac/MacLift.swift) retains one NSHostingController and freezes its inline footprint before updating the expanded content. Both modes use Portal’s PresentationPlacementPlan and PresentationLifetime. Positions and drag deltas go through screen coordinates so the same press can continue after the control changes windows.

Window mode moves the host into a transparent view in the original window. Screen mode uses a tightly sized borderless NSPanel [attached above the parent window](https://developer.apple.com/documentation/appkit/nswindow/addchildwindow(_:ordered:)). It follows the parent and fits the control within the display’s visible frame. The panel can take keyboard focus for number entry. The original window keeps the background blur. Both modes remove the presentation surface after the return.

[ExampleWheel.swift](ExampleWheel.swift) adapts the [iOS number wheel](../../Examples/PortalExample/Screens/ExampleWheel.swift) and [toolbar date](../../Examples/PortalExample/Screens/ExampleDateWheel.swift) to Mac control sizes. The numeric wheels keep the 42 × 32 point Mac footprint and use thin material. They share [selection geometry, caption layout and spring settings](../../Examples/PortalExample/Screens/ExampleWheelGeometry.swift) with iOS. Only the date uses Liquid Glass on macOS 26 and later.

The example keeps the scrollable list in its own hosting view. A feathered alpha mask reduces that list’s opacity near the capsule and caption, revealing the background underneath. For the date, a low-opacity [visual effect mask](https://developer.apple.com/documentation/appkit/nsvisualeffectview/maskimage) softens the remaining details. Both effects stay behind the picker. Neither needs a sampled background colour. The lift itself can be used without this list treatment.

The wheel reports its final size during measurement, then follows the animated host’s proposed size during layout. The same progress drives the caption, selection, neighbouring values and blur. The date uses the iOS ExampleDateWheelGeometry with an offset calculated from the final placement before the animation starts.

## Checks

- `./run.sh --check` exercises host identity, state, first responder and selection, resizing, hit testing, reversal and cleanup in Window mode.
- `./run.sh --check-examples` exercises the SwiftUI app in Window mode.
- `./run.sh --check-examples --screen` repeats the interactions across windows and selects a day outside the parent frame.

Add `--secondary` to run either example check on the first secondary display. Add `--dark` to either example check to exercise dark appearance. The example checks use synthetic mouse events and sample layout and opacity during animation. They also check the rendered date, the transparent numeric ink layer and mask coverage. They require motion enabled. They do not measure the visual strength of system blur.

The demo assumes one active lift. Before package integration, test hardware trackpad momentum, multiple displays and Spaces, VoiceOver, and transfers of an already active text editor between windows. The full iOS modifier set and simulated inertial mouse flicks are outside this experiment.
