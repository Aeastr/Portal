# ``Portal``

Lift live content, transition shared elements, and collapse scrolling headers into navigation items.

## Overview

Portal 7 provides three independent components in one product and target:

- ``Lift`` retains one live subtree while it occupies the window's presentation layer.
- ``SwiftUI/View/sharedElementSource(id:in:hidesWhilePresented:)`` and ``SwiftUI/View/sharedElementDestination(id:in:)``
  connect elements across navigation and sheet presentations.
- ``CollapsingHeader`` flows a scrolling title and optional accessory into its owning navigation item.

Lift and shared elements require iOS/iPadOS 16+. CollapsingHeader requires iOS/iPadOS 18+.

Presentation surfaces are installed automatically in the existing window or navigation
container and removed when empty. Headers use their navigation container so presented
sheets retain their normal stacking order. No root wrapper is required.

Apps targeting iOS 12 and later can add and import the package. Use availability
checks before constructing these components on an older deployment target.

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
