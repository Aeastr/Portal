import SwiftUI

@available(*, unavailable, message: "Use CollapsingHeader(title, subtitle:) inside your ScrollView. Remove .portalHeader() and .portalHeaderDestination(). Import Portal; headers require iOS 18+.")
@available(iOS 13.0, macOS 10.15, *)
public struct PortalHeaderView: View {
    public init(id: String = "default", displays: Set<PortalHeaderDisplayComponent>? = nil) {}
    public var body: some View { EmptyView() }
}

@available(*, unavailable, message: "Use CollapsingHeaderCompact: .title, .titleAndAccessory, or .accessory.")
public enum PortalHeaderDisplayComponent: Hashable, Sendable { case title, accessory }

@available(*, unavailable, message: "Use CollapsingHeaderAccessoryLayout.")
public enum AccessoryLayout: Sendable { case horizontal, vertical }

@available(*, unavailable, message: "Use CollapsingHeaderSnapping. Continuous movement (.none) is the default; snapping adjusts the scroll offset.")
public enum SnappingBehavior: Sendable { case nearest, directional, none }

@available(*, unavailable, message: "Pass title, subtitle and compact options directly to CollapsingHeader.")
public struct PortalHeaderContent {}

@available(iOS 13.0, macOS 10.15, *)
public extension View {
    @available(*, unavailable, message: "Remove .portalHeaderDestination(). CollapsingHeader installs its own navigation-item content.")
    func portalHeaderDestination(id: String = "default", displays: Set<PortalHeaderDisplayComponent>? = nil) -> some View { self }

    @available(*, unavailable, message: "Replace PortalHeaderView with CollapsingHeader(title, subtitle:) inside the scroll view and remove this root configuration.")
    func portalHeader(id: String = "default", title: String, subtitle: String,
                      displays: Set<PortalHeaderDisplayComponent> = [.title], layout: AccessoryLayout = .horizontal,
                      snappingBehavior: SnappingBehavior = .directional,
                      sourceTitleFont: Font = .title.weight(.semibold), destinationTitleFont: Font = .headline) -> some View { self }

    @available(*, unavailable, message: "Move the accessory closure into CollapsingHeader(title, subtitle:, compact: .titleAndAccessory) { ... } inside the scroll view.")
    func portalHeader<Accessory: View>(id: String = "default", title: String, subtitle: String,
                                       displays: Set<PortalHeaderDisplayComponent> = [.title], layout: AccessoryLayout = .horizontal,
                                       snappingBehavior: SnappingBehavior = .directional,
                                       sourceTitleFont: Font = .title.weight(.semibold), destinationTitleFont: Font = .headline,
                                       @ViewBuilder accessory: () -> Accessory) -> some View { self }
}
