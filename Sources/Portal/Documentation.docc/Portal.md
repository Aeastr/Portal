# ``Portal``

Lift live content, transition shared elements, and collapse scrolling headers into navigation items.

## Overview

Portal 7 provides three independent components in one product and target:

- ``Lift`` retains one live subtree while it occupies the window's presentation layer.
- ``SwiftUICore/View/sharedElementSource(id:in:hidesWhilePresented:)`` and ``SwiftUICore/View/sharedElementDestination(id:in:)``
  connect elements across navigation and sheet presentations on iOS. On iOS, macOS and visionOS, you can also drive custom transitions with a Boolean or continuous progress.
- ``CollapsingHeader`` flows a scrolling title and optional accessory into its owning navigation item.

Lift and shared elements require iOS/iPadOS 16+, macOS 15+ or visionOS 2+. CollapsingHeader requires iOS/iPadOS 18+.

Portal installs presentation surfaces as needed. On macOS a lift can leave its window and explicit shared elements can span windows. Headers use their navigation container so presented
sheets retain their normal stacking order. No root wrapper is required. For a menu bar item on macOS 15+, `StatusItemSelection` can fade its highlight alongside a transition.

The manifest uses Swift tools 6.2. Building for iOS requires the iOS 27.2 SDK
(Xcode 27.2 or later) for the navigation title alignment trait.
The manifest declares iOS 12, macOS 10.15 and visionOS 2 as its minimum versions.
Xcode 27.2 supports iOS app deployment targets starting at iOS 15.
Portal uses UIKit on iOS and visionOS and AppKit on macOS. Use availability checks such as
`if #available(iOS 16, *)` before constructing components on older iOS deployment
targets, keeping your existing interface as the fallback. Native macOS header support
from 6.1 is retired in Portal 7.

## Topics

### Spatial presentations

- <doc:SpatialPresentations>

### Lift Content

- <doc:LiftingContent>
- ``Lift``
- ``LiftPlacement``
- ``LiftAvoidance``
- ``LiftDismissal``

### Connect Screens

- <doc:SharedElements>
- <doc:MenuBar>

### Collapse Headers

- <doc:CollapsingHeaders>
- ``CollapsingHeader``
- ``CollapsingHeaderCompact``
- ``CollapsingHeaderAccessoryLayout``
- ``CollapsingHeaderSnapping``

### Upgrade

- <doc:MigratingFrom6>
