# Spatial presentations

Lift a live control, move artwork along an arc, or pin controls to a window edge on visionOS 2 and later.

## Lift a control in depth

`Lift` preserves one hosted subtree and its original layout slot. The window handles placement in two dimensions. SwiftUI applies the additional depth inside the hosted view.

```swift
Lift(isPresented: $expanded) {
    ExampleWheel("Level", value: $level, isExpanded: $expanded, vertical: false)
}
.liftDepth(24)
.animation(.smooth, value: expanded)
```

`ExampleWheel` comes from the example app. Its press and scroll gestures set the binding. One animation drives the capsule width, selection highlight and caption position. Keep the control mounted throughout so the gesture and selected value survive the lift.

Depth is measured in points relative to the window. Choose a distance that fits the window’s available depth, including any depth used by the content itself. The system can clip content outside the window. Depth defaults to zero. Negative and nonfinite values produce no elevation. Reduce Motion suppresses the offset. The automatic avoidance policy uses the safe area and keyboard.

## Scrub an arc

Keep both markers laid out in one window and attach the driver to a persistent ancestor.

```swift
HStack {
    Thumbnail(album)
        .sharedElementSource(id: album.id, in: artwork)
    Cover(album)
        .sharedElementDestination(id: album.id, in: artwork)
}
.sharedElementTransition(progress: progress, in: artwork)
.sharedElementDepth(.arc(32))
```

The cover rises from zero to 32 points at halfway and returns to zero as it lands. Reversing progress retraces the path. Reduce Motion switches endpoints at halfway. Use a common ancestor so both endpoints inherit the same setting.

## Keep playback controls below a window

Use a native ornament for persistent controls. Attach it to the window content so it follows the window as it moves.

```swift
RecordLibrary()
    .ornament(attachmentAnchor: .scene(.bottom), contentAlignment: .top) {
        PlaybackControls().padding().glassBackgroundEffect(in: .capsule)
            .padding(.top, 14)
    }
```

## Move optional controls from an inline slot

```swift
PlayerControls(player: player, pinned: $pinned)
    .liftOrnament(isPresented: $pinned, attachmentAnchor: .scene(.bottom)) {
        PlayerControls(player: player, pinned: $pinned)
            .padding()
            .glassBackgroundEffect(in: .capsule)
    }
```

The native ornament follows the window. The inline view keeps its space and stops receiving input and accessibility focus while pinned. The two views have separate identities. Store edits and playback state in a shared model and include a control that clears the binding. Attach the modifier to a persistent view so the ornament survives scrolling.
