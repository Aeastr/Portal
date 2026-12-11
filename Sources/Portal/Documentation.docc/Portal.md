# ``Portal``

Lift live content above its layout and transition shared elements between screens.

## Overview

Portal 7 provides two components for iOS and iPadOS 16 and later:

- ``Lift`` retains one live subtree while it occupies the window's presentation layer.
- ``SwiftUI/View/sharedElementSource(id:in:hidesWhilePresented:)`` and ``SwiftUI/View/sharedElementDestination(id:in:)``
  connect elements across navigation and sheet presentations.

The presentation layer is a temporary view in the source's existing window.
It is installed automatically and removed when empty. No root wrapper, additional
window, or app-wide environment model is required.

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

### Upgrade

- <doc:MigratingFrom6>
