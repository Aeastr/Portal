# ``PortalTransitions``

Migration diagnostics for Portal 6.1 applications.

Portal 7 replaces the previous window and `CrossModel` engine. Add the `Portal`
product and change `import PortalTransitions` to `import Portal`.

- Use `Lift(isPresented:content:)` to keep one live subtree above its original layout.
- Use `sharedElementSource(id:in:)` and `sharedElementDestination(id:in:)` for screen transitions.
- Remove `PortalContainer`, `.portalTransition`, and the separately constructed transition layer.
- Use SwiftUI's `withAnimation`, `.animation(_:value:)`, and transactions.

This compatibility product contains unavailable declarations with migration messages;
it does not retain the 6.1 implementation.
