// Unavailable declarations guide 6.1 migrations after changing the import to Portal.
// All three components are implemented by the single Portal target.
import SwiftUI

@available(*, unavailable, message: "Remove PortalContainer. Import Portal and use Lift or sharedElementSource/sharedElementDestination; the presentation layer is installed automatically.")
@available(iOS 13.0, macOS 10.15, *)
public struct PortalContainer<Content: View>: View {
    public init(hideStatusBar: Bool = false, @ViewBuilder content: () -> Content) {}
    public var body: some View { EmptyView() }
}

@available(*, unavailable, message: "Remove PortalContainerModern. Portal 7 installs the presentation layer automatically.")
public typealias PortalContainerModern<Content: View> = PortalContainer<Content>

@available(*, unavailable, message: "CrossModel has been removed. Navigation drives shared element transitions; a Binding<Bool> drives Lift.")
public final class CrossModel { public init() {} }

@available(*, unavailable, message: "PortalInfo is now internal presentation state. Use Lift or sharedElementSource/sharedElementDestination.")
public struct PortalInfo {}

@available(*, unavailable, message: "Use sharedElementSource(id:in:) or sharedElementDestination(id:in:).")
public enum PortalRole { case source, destination }

@available(*, unavailable, message: "For one live subtree use Lift(isPresented:content:). For screen transitions use sharedElementSource(id:in:) and sharedElementDestination(id:in:).")
@available(iOS 14.0, macOS 11.0, *)
public struct Portal<Content: View>: View {
    public init<ID: Hashable>(id: ID, source: Bool = true, namespace: Namespace.ID,
                              groupID: String? = nil, @ViewBuilder content: () -> Content) {}
    public var body: some View { EmptyView() }
}

@available(iOS 13.0, macOS 10.15, *)
public extension View {
    @available(*, unavailable, message: "Replace .portal(..., as: .source) with .sharedElementSource(id:in:) and .destination with .sharedElementDestination(id:in:). Import Portal.")
    func portal<ID: Hashable>(id: ID, groupID: String? = nil, as role: PortalRole, in namespace: Namespace.ID) -> some View { self }

    @available(*, unavailable, message: "Use .sharedElementSource(id: item.id, in:) or .sharedElementDestination(id: item.id, in:). Import Portal.")
    func portal<Item: Identifiable>(item: Item, groupID: String? = nil, as role: PortalRole, in namespace: Namespace.ID) -> some View { self }

    @available(*, unavailable, message: "Remove .portalTransition and its layer builder. Matching sharedElementSource/sharedElementDestination markers follow navigation. Use Lift(isPresented:) for persistent lifted content.")
    func portalTransition<ID: Hashable, Layer: View>(id: ID, in namespace: Namespace.ID,
                                                     isActive: Binding<Bool>, animation: Animation = .default,
                                                     completion: @escaping (Bool) -> Void = { _ in }, @ViewBuilder layerView: () -> Layer) -> some View { self }

    @available(*, unavailable, message: "Remove .portalTransition and its layer builder. Apply sharedElementSource/sharedElementDestination using the item's ID; presentation drives the transition.")
    func portalTransition<Item: Identifiable, Layer: View>(item: Binding<Item?>, in namespace: Namespace.ID,
                                                           animation: Animation = .default, completion: @escaping (Bool) -> Void = { _ in },
                                                           @ViewBuilder layerView: (Item) -> Layer) -> some View { self }
}
