# Portal Examples

In Xcode 27.2 or later, open [PortalExample.xcworkspace](PortalExample.xcworkspace), choose the **PortalExample**
scheme, and select an iPhone running iOS 16 or later or Apple Vision Pro running visionOS 2 or later.

## visionOS record shelf

[SpatialRecords.swift](Screens/SpatialRecords.swift) uses the same album artwork as the iOS example.
Select a record, then try these interactions.

- Tap or drag the **Level** wheel. The same numbered strip widens as it lifts. Scroll the wheel, then tap outside and check that the selection stays centered as it contracts.
- Use **Show cover** and **Return** or scrub the artwork slider in both directions. Check the midpoint from an angle. With Reduce Motion enabled, the cover switches endpoints.
- Start the silent playback timer in the bottom ornament. Check that it stays below the window as you resize it and keeps running while you adjust the wheel.
- Choose **Inspect vinyl**, drag the record to rotate it, and close the volume with its system control. Check the source button resets. Try two different albums and close them independently.

Build without a headset from the repository root.

```sh
xcodebuild -workspace Examples/PortalExample/PortalExample.xcworkspace \
  -scheme PortalExample -destination 'generic/platform=visionOS' CODE_SIGNING_ALLOWED=NO build
```

## Wheels

The Wheels tab shows one dumbbell-press card, using the set-table structure from JIM.
Each of the three set rows has horizontal Target and Result wheels, a vertical kg
wheel, and a completion button. Values are independent and remain editable after completion.

Tap or drag a wheel to open it, flick to test momentum and snapping, or tap a
neighbouring number to select it. Tap the selected number again to type, then use
Done above the keyboard. With Lift, scrolling or tapping outside dismisses the wheel.
The same scroll view stays alive through expansion.

The compact table cells show the value at rest. On expansion, the capsule grows
and its label appears above it with a 13-point gap.
A feathered system-background tint extends 90 points around the capsule and title.

Wheels currently uses **Portal Lift**. The comparison menu and switching logic are
commented out in `LiftExample.swift` and `LiftExerciseCard.swift`; restore the marked
comparison blocks together to demonstrate these three modes:

- **SwiftUI inline:** the wheels resize in normal layout. When necessary, the row
  stacks its controls vertically to make room.
- **SwiftUI overlay:** a fixed-size slot, `overlay`, and `zIndex` preserve the layout.
  Both wheels expand from the center of their table cells.
  The card adds no clipping.
- **Portal Lift:** the wheel moves into the window's presentation layer with the same
  alignment, preserving its inline footprint.

All modes reuse the UIKit-backed `ExampleWheel`. The native presentation uses SwiftUI
layout and overlays; the wheel's optional Lift geometry is populated only in Lift mode.
The native overlay can cover nearby content within its view hierarchy. Covering
navigation bars or other enclosing containers requires placing that overlay higher
and forwarding its source position. The comparison preserves entered values when
switching modes and closes any open wheel.

Guidance stays in a bottom `safeAreaBar` on iOS 26+, with a material safe-area inset
on earlier versions. The same treatment is used for date and navigation examples.

## Toolbar date

The Date tab adapts Kyo’s compact weekday/day control into a Lift example.
The actual `ToolbarItem` contains `Lift` and one live `ExampleDateWheel`; there is
no screen-level overlay host. The picker uses the trailing toolbar position so the inline large title stays visible.
It uses a horizontal strip on a normal iPhone and an open Duo in portrait; closing
the Duo enables vertical toolbar participation and a vertical strip. Selection
tracks the original toolbar slot's visible position during animation.

The example uses default source anchoring. Portal handles status regions, display
cutouts, divisions, keyboard avoidance and edge spacing through `liftAvoidance`.
Both controls measure their complete final geometry, including the capsule's scale
and the wheel's caption. Safe-area avoidance can be enabled separately.

Swipe to browse dates, tap a neighbouring date to select it, or tap the selected
date to close. After a swipe or date selection settles, the strip closes after
700 ms; another touch cancels that dismissal. An opening tap leaves it open.
The strip uses native scrolling with snapping and recenters its date buffer near
the buffer’s edges. The timetable stays fixed while browsing so the toolbar remains the focus;
Today returns to the current date. Outside taps and scrolls dismiss the lift.
VoiceOver can adjust the date in either state and disables automatic dismissal.

This example uses public UIKit APIs for the date strip, with a glass surface on
iOS 26+ and a material surface on earlier versions. Portal supplies the presentation
layer, placement and dismissal. Check opening with a continuous drag, scrolling
across month boundaries, and returning to the toolbar while the strip is moving.

## Transitions

Navigation opens on an adaptive album grid. The toolbar menu switches to a list of the same albums, with matching covers,
titles, and artists. Both layouts have Navigation and Sheet sections: Blue Hour and Soft Focus push
a page; Afterimage and Still Life open a sheet. Four original
640-pixel JPEG covers are bundled in `Screens/Albums.xcassets`.
Try the back button, interactive back gestures, cancelled back gestures, and sheet
dismissal. The source and destination markers are the complete transition setup.
The cover grows and its corners change during the flight. Check both the
forward and return animations, including a cancelled back gesture; the tile should
stay opaque throughout.

All examples live in this app's `Screens` folder. The app links to the local
Portal package at the repository root.

## Fade

Tap the sun to open the moon, then tap the moon or drag down to return.
Each disc keeps its artwork during movement. Compare **Always** with **Never**
to see the overlay fade away or disappear immediately at the end. Choose one
direction or change the two colours. The arriving disc stays fully opaque.
The initial settings match Portal’s defaults.

## Toolbar profile

In the **Profile** tab, tap the 40-point toolbar avatar to expand it into a sheet
with an 80% detent. Tap the dimmed background, tap the large avatar, or drag down
to dismiss. Reverse a partial drag to check cancellation. A quick flick should
let the avatar spring back to its toolbar position without a jump.

## Headers

The **Headers** tab appears on iOS/iPadOS 18+. Compare title-only, image-only, and combined
compact content; choose **Side by side** or **Stacked** for the combined layout, and change
the image size and title length. System navigation-bar minimization is disabled on iOS 27+
so the toolbar stays visible while testing the header. Use the toolbar's Scroll menu
to check programmatic movement. **Open in Sheet** presents the same demo in its own
navigation stack, with independent collapse state and controls. Push into a collection
inside the sheet, return, and use **Done** or drag down to dismiss it.

Start a push or interactive back gesture while the header
is partially collapsed, then cancel. Also check Dynamic Type, rotation, returning to a
previous scroll position, and switching tabs while a header is partially collapsed.

## Command-line device build

```sh
xcodebuild -workspace Examples/PortalExample/PortalExample.xcworkspace \
  -scheme PortalExample -configuration Debug \
  -destination 'generic/platform=iOS' build \
  CODE_SIGNING_ALLOWED=NO
```

An unsigned build verifies compilation. Use Xcode with your signing team to install it.
Choose Product → Test with a connected iPhone running iOS 17+ to run the package's XCTest suite
in the example app.
