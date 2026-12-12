# Collapsing headers

Move a screen's title and accessory from its scroll content into its navigation item.

## Create a header

Use `import Portal` and place one `CollapsingHeader` in each navigation screen's scroll view.
Headers require iOS or iPadOS 18 or later.

```swift
NavigationStack {
    ScrollView {
        VStack(spacing: 24) {
            CollapsingHeader("Photos", subtitle: "My Collection", compact: .titleAndAccessory) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 64))
                    .foregroundStyle(.blue)
            }
            PhotoGrid()
        }
    }
}
```

For a title without an accessory, use `CollapsingHeader("Photos", subtitle: "My Collection")`.
Pass localized strings with `String(localized:)` when using a string catalog.

## Choose compact content

`compact` selects `.title` (the default), `.titleAndAccessory`, or `.accessory`.
An accessory omitted from compact content stays in the scroll hierarchy. Its measured
height still determines when the title can begin moving toward the bar.
`layout: .horizontal` places a compact accessory beside the title; `.vertical` stacks them
within the navigation item's available height. The expanded title allows two lines and
both endpoints follow Dynamic Type. The compact title uses the width UIKit assigns between
toolbar items. It wraps onto a second line when there is room and can reduce its font by
up to 20% before truncating. A stacked accessory shares the available height with the title.

The accessory keeps the same hosting controller and SwiftUI state throughout the collapse.
It is measured at its expanded size and scaled to the compact slot. Set its expanded
appearance inside the accessory closure.

## Choose title fonts or a custom view

By default the expanded title uses a semibold system title and the compact title
uses the system headline. Set both fonts to match the rest of your app. On iOS 26
and later, SwiftUI fonts resolve in the header's environment.

```swift
CollapsingHeader("New Assignment")
    .titleFonts(expanded: .system(.title, design: .rounded, weight: .semibold),
                compact: .system(.headline, design: .rounded),
                minimumScaleFactor: 1)
```

On all supported versions you can also pass two `UIFont` values. Supply updated
fonts when the preferred text size changes. The default `minimumScaleFactor` is
0.8. Use 1 to keep the compact font at its chosen size between toolbar buttons.
Long titles can still wrap or truncate, and the bar height limits their size.

Use `titleView` for styled `Text` or a custom SwiftUI composition. The string
continues to name the navigation item and the accessible heading.

```swift
CollapsingHeader("Photos") {
    Image(systemName: "photo.stack")
}
.titleView {
    HStack(spacing: 6) {
        Text("Photos")
        Image(systemName: "checkmark.seal.fill").foregroundStyle(.blue)
    }
}
```

The same view moves into the bar with its state intact. It inherits the expanded
font and scales as a unit using the ratio of the two point sizes. A custom view
scales further if needed to fit the slot. The text shrink limit applies to the
built-in string title.

## Show a navigation subtitle

Use `subtitle` for a description in the scroll view and `navigationSubtitle`
for a short second line in the bar. Each is optional.

```swift
CollapsingHeader("Photos", subtitle: "My Collection", navigationSubtitle: "24 photos")
```

On iOS 26 and later, omitting `navigationSubtitle` uses the navigation item's
subtitle text when available. Pass an empty string to suppress that fallback.
Portal leaves the original item subtitle intact and gives a custom
`subtitleView` priority. On earlier systems, supply `navigationSubtitle` directly.
The subtitle appears only when the title moves into the bar and both lines fit.

## Scrolling and navigation

The actual scroll offset drives the header directly. Programmatic scrolling, restored
offsets, and reversals use the same geometry as dragging. Transition distance comes from
the expanded content and navigation item, including accessory size and title metrics.

Continuous movement is the default. Use `snapping: .nearest` or `.directional` to settle
after a drag. Snapping scrolls the content to the selected endpoint; it is skipped when
short content cannot reach that endpoint. Reduce Motion disables animated snapping.

A partially collapsed header uses a temporary surface owned by its navigation screen.
During navigation it carries its current arrangement with that page's rendered movement,
including interactive cancellation. Once settled, content lives in the actual source or
navigation item. The temporary surface passes touches through to the underlying interface.

The header owns the navigation item's title area. Leading and trailing toolbar items can
be added normally. Use one header per navigation screen. Place it above a lazy stack
of rows to keep its source mounted and receiving updates throughout the scroll.

If a lazy container removes the source during or after collapse, the screen keeps
its compact content and continues tracking the scroll offset from the last measured
source position. A returning header with the same accessory type in the same scroll
view reconnects to the live title and accessory. Removing the scroll view or returning
to the expanded position without a header releases the slot. An explicit replacement
title view keeps priority. Nested scroll views use the nearest containing scroll view
and separate navigation stacks remain independent.

The Headers tab in the example app includes side-by-side and stacked compact layouts, image-size, long-title and navigation subtitle controls,
programmatic scrolling, and a second page for push/pop checks. Open in Sheet presents
the same demo in a separate navigation stack with its own header state. On iOS 27 and later,
the demo disables system navigation-bar minimization so the header's collapse can be tested independently.
