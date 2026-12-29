# Transition from a menu bar item

Move artwork from a status item into your own AppKit panel on macOS 15 or later.

Keep the status item and panel in your app. Portal only needs two SwiftUI views, one namespace, and a transition value. The [Now Playing example](https://github.com/Aeastr/Portal/tree/main/Examples/MenuBar) also demonstrates scrubbing, switching tracks, and a custom selection highlight.

## Start with a standard status item

Retain an `NSStatusItem` and set its button's target and action. Give the item a fixed width so the slot stays put when the artwork disappears. For a SwiftUI source, add a centered `NSHostingView` to the button and let clicks reach the button. Give the button an accessibility label. A static `NSImage` alone has no SwiftUI marker for Portal to measure.

Here the same model is passed into two independent hosting views. Keep the namespace in a persistent SwiftUI owner, such as the status content. Pass its ID to the panel when creating the destination.

```swift
import SwiftUI
import Portal

@MainActor final class Playback: ObservableObject {
    @Published var progress: CGFloat = 0
    @Published var title = "Amber Coast"
    @Published var art = Image(systemName: "music.note")
}

struct StatusContent: View {
    @ObservedObject var player: Playback
    let preparePanel: (Namespace.ID) -> Void
    @Namespace private var artwork

    var body: some View {
        player.art.resizable().frame(width: 17, height: 17)
            .sharedElementSource(id: "cover", in: artwork)
            .sharedElementTransition(progress: player.progress, in: artwork)
            .onAppear { preparePanel(artwork) }
    }
}

struct PlayerContent: View {
    @ObservedObject var player: Playback
    let artwork: Namespace.ID

    var body: some View {
        HStack {
            player.art.resizable().frame(width: 57, height: 57)
                .sharedElementDestination(id: "cover", in: artwork)
            Text(player.title)
            Spacer()
        }
        .padding(14)
    }
}
```

In `preparePanel`, install an `NSHostingView(rootView: PlayerContent(player: player, artwork: id))` in the panel. Retain the panel across opens. Protect this setup against repeated appearances.

1. On click, convert the button's bounds to the window and then to the screen using `window.convertToScreen(button.convert(button.bounds, to: nil))`. Position your panel beneath it, clamp to the visible screen, and lay out the content.
2. Order the panel in. Animate `player.progress` to 1 using `withAnimation`, or supply a continuous value from a gesture or spring. Keep both markers mounted. Portal uses a temporary click-through screen window for the trip and returns the live artwork to its destination.
3. On dismissal, animate back to 0. Order the panel out after the return finishes. If the user reverses the gesture, cancel the pending dismissal. The app owns outside-click handling and keyboard dismissal.
4. If the panel expands further, hold the artwork progress at 1. The player now owns the artwork and can animate track changes normally.

Keep the layout anchor stationary while scaling the panel background. Applying the same scale to an ancestor of the marker also moves the measured destination.

## Optional selection fade

The system button draws its own pressed feedback. For a custom fade, the example draws a separate capsule whose opacity follows the **panel's** reveal progress. This is a visual approximation. It does not change the system highlight's animation.

Portal includes `StatusItemSelection` on macOS 15 and later. Configure the button's target, action and accessibility label first. Retain the helper alongside your status item. For a custom glyph, install the hosting view in the helper and give AppKit a fallback image.

```swift
let highlight = StatusItemSelection(item: item)
highlight.installContent(statusHost)
highlight.setImage(fallbackImage, contentOnly: true)
```

Set `highlight.progress = reveal` on each animation or gesture update. Use the panel's reveal fraction even if the artwork completes its transition sooner. Ignore events where `highlight.contains(event)` is true in your outside-click handler so a click on the item toggles the panel only once.

The helper installs your view inside the native status button so macOS can show it on each menu bar. It places a transparent nonactivating panel over the status item and forwards presses to its button. A separate click-through window draws the highlight. Portal measures the status window and menu bar thickness, aligns the highlight to display pixels and updates it when the item moves. Set `onMove` to reposition your own panel.

For an arrow that appears only on the display with the panel, call `highlight.setIndicatorImage(arrow)` and clear it with `highlight.setIndicatorImage(nil)` on dismissal. The indicator lives in the transparent panel, so AppKit never mirrors it to other menu bars.

AppKit handles native menus and Command-drag. Call `sync()` after changing the item's menu, visibility or enabled state. Release the helper to return to standard button feedback.
