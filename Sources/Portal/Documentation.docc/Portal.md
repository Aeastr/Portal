# ``Portal``

Lift live content, transition shared elements, and collapse scrolling headers into navigation items.

## Overview

Portal 7 provides three independent components in one product and target:

- ``Lift`` retains one live subtree while it occupies the window's presentation layer.
- ``SwiftUICore/View/sharedElementSource(id:in:hidesWhilePresented:)`` and ``SwiftUICore/View/sharedElementDestination(id:in:)``
  connect elements across navigation and sheet presentations.
- ``CollapsingHeader`` flows a scrolling title and optional accessory into its owning navigation item.

Lift and shared elements require iOS/iPadOS 16+. CollapsingHeader requires iOS/iPadOS 18+.

Presentation surfaces are installed automatically in the existing window or navigation
container and removed when empty. Headers use their navigation container so presented
sheets retain their normal stacking order. No root wrapper is required.

The manifest uses Swift tools 6.2. Building for iOS requires the iOS 27.1 SDK
(Xcode 27.1 or later) for Lift's display-region APIs.
The manifest declares iOS 12 and macOS 10.15 as its minimum versions.
Xcode 27.1 supports iOS app deployment targets starting at iOS 15.
Portal's components use UIKit. Use availability checks such as
`if #available(iOS 16, *)` before constructing components on older iOS deployment
targets, keeping your existing interface as the fallback. Native macOS header support
from 6.1 is retired in Portal 7.

## Topics

### Lift Content

- <doc:LiftingContent>
- ``Lift``
- ``LiftPlacement``
- ``LiftAvoidance``
- ``LiftDismissal``

### Connect Screens

- <doc:SharedElements>

### Collapse Headers

- <doc:CollapsingHeaders>
- ``CollapsingHeader``
- ``CollapsingHeaderCompact``
- ``CollapsingHeaderAccessoryLayout``
- ``CollapsingHeaderSnapping``

### Upgrade

- <doc:MigratingFrom6>
