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
appearance inside the accessory closure. The subtitle stays in the scroll view.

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
be added normally. Use one header per navigation screen and put it in a regular `VStack`
or directly in `ScrollView` so the header remains mounted while scrolled offscreen.
Lazy containers that discard the header also end its registration. Nested scroll views
attach to the nearest containing scroll view; separate navigation stacks remain independent.

The Headers tab in the example app includes side-by-side and stacked compact layouts, image-size and long-title controls,
programmatic scrolling, and a second page for push/pop checks. Open in Sheet presents
the same demo in a separate navigation stack with its own header state. On iOS 27 and later,
the demo disables system navigation-bar minimization so the header's collapse can be tested independently.
