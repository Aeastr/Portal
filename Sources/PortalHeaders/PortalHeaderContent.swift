//
//  PortalHeaderContent.swift
//  Portal
//
//  Created by Aether, 2025.
//
//  Copyright © 2025 Aether. All rights reserved.
//  Licensed under the MIT License.
//

import SwiftUI

/// Layout style for accessory view positioning in the navigation bar.
@available(iOS 16.0, macOS 15.0, *)
public enum AccessoryLayout: Sendable {
    /// Accessory positioned horizontally (side by side with title)
    case horizontal
    /// Accessory positioned vertically (stacked on top of title)
    case vertical
}

/// Snapping behavior when scrolling stops in the transition zone.
@available(iOS 16.0, macOS 15.0, *)
public enum SnappingBehavior: Sendable {
    /// Snap to nearest position (0.0 or 1.0) based on midpoint (0.5)
    case nearest
    /// Snap based on scroll direction: down → 1.0, up → 0.0
    case directional
    /// No snapping - header stays at current progress
    case none
}

/// Scroll direction for tracking user intent.
@available(iOS 16.0, macOS 15.0, *)
private enum ScrollDirection {
    /// Scrolling downward (increasing offset)
    case down
    /// Scrolling upward (decreasing offset)
    case up

    var isDown: Bool {
        self == .down
    }
}

/// Components that can be displayed and transitioned in a flowing header.
@available(iOS 16.0, macOS 15.0, *)
public enum PortalHeaderDisplayComponent: Hashable, Sendable {
    /// The title text component
    case title
    /// The accessory view component
    case accessory
}

/// Configuration for a flowing header, provided via environment.
@available(iOS 16.0, macOS 15.0, *)
public struct PortalHeaderContent: Sendable {
    /// Unique identifier for this header configuration
    public let id: String

    /// The main title text
    public let title: String

    /// Secondary subtitle text
    public let subtitle: String

    /// Components to display in the navigation bar destination
    public let displays: Set<PortalHeaderDisplayComponent>

    /// Layout style for navigation bar (horizontal or vertical)
    public let layout: AccessoryLayout

    /// Snapping behavior when scrolling stops
    public let snappingBehavior: SnappingBehavior

    /// Endpoint fonts resolve in their own environments before point-size interpolation.
    public let sourceTitleFont: Font
    public let destinationTitleFont: Font

    public init(
        id: String = "default",
        title: String,
        subtitle: String,
        displays: Set<PortalHeaderDisplayComponent> = [.title],
        layout: AccessoryLayout = .horizontal,
        snappingBehavior: SnappingBehavior = .directional,
        sourceTitleFont: Font = .title.weight(.semibold),
        destinationTitleFont: Font = .headline
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.displays = displays
        self.layout = layout
        self.snappingBehavior = snappingBehavior
        self.sourceTitleFont = sourceTitleFont
        self.destinationTitleFont = destinationTitleFont
    }
}

// MARK: - Equatable Conformance

@available(iOS 16.0, macOS 15.0, *)
extension PortalHeaderContent: Equatable {
    public static func == (lhs: PortalHeaderContent, rhs: PortalHeaderContent) -> Bool {
        lhs.id == rhs.id &&
        lhs.title == rhs.title &&
        lhs.subtitle == rhs.subtitle &&
        lhs.displays == rhs.displays &&
        lhs.layout == rhs.layout &&
        lhs.snappingBehavior == rhs.snappingBehavior &&
        lhs.sourceTitleFont == rhs.sourceTitleFont &&
        lhs.destinationTitleFont == rhs.destinationTitleFont
    }
}

// MARK: - Environment Keys

@available(iOS 16.0, macOS 15.0, *)
private struct PortalHeaderContentKey: EnvironmentKey {
    static let defaultValue: PortalHeaderContent? = nil
}

/// Environment key for the accessory view.
///
/// - Note: Uses `AnyView` for type erasure to simplify the API. This allows
///   users to provide any accessory view type without threading generics through
///   the entire view hierarchy. The performance impact is minimal since this is
///   a single view rendered in the navigation bar.
@available(iOS 16.0, macOS 15.0, *)
private struct PortalHeaderAccessoryViewKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: AnyView? = nil
}

@available(iOS 16.0, macOS 15.0, *)
public extension EnvironmentValues {
    /// The current flowing header configuration
    var portalHeaderContent: PortalHeaderContent? {
        get { self[PortalHeaderContentKey.self] }
        set { self[PortalHeaderContentKey.self] = newValue }
    }

    /// The custom accessory view for flowing headers
    var portalHeaderAccessoryView: AnyView? {
        get { self[PortalHeaderAccessoryViewKey.self] }
        set { self[PortalHeaderAccessoryViewKey.self] = newValue }
    }
}

// MARK: - Modifier

/// A view modifier that configures a flowing header via environment and applies transitions.
@available(iOS 16.0, macOS 15.0, *)
private struct PortalHeaderModifier<AccessoryContent: View>: ViewModifier {
    let config: PortalHeaderContent
    let accessoryContent: AccessoryContent?

    // Cache the type-erased accessory view to avoid recreating AnyView on every body call
    private let accessoryAnyView: AnyView?

    init(config: PortalHeaderContent, accessoryContent: AccessoryContent?) {
        self.config = config
        self.accessoryContent = accessoryContent
        self.accessoryAnyView = accessoryContent.map { AnyView($0) }
    }

    @State private var titleProgress: Double = 0.0
    @State private var isScrolling = false
    @State private var scrollOffset: CGFloat = 0
    @State private var lastScrollDirection: ScrollDirection = .down
    @State private var hasSnapped = false
    @State private var snappedValue: Double = 0.0
    @State private var accessoryFlowing = false
    @State private var accessorySourceHeight: CGFloat = 0

    @State private var titleFonts: [AnchorKeyID: PortalHeaderResolvedFont] = [:]

    @State private var lastKnownTitleSourceRect: CGRect = .zero
    @State private var lastKnownAccessorySourceRect: CGRect = .zero

    @ViewBuilder
    func body(content: Content) -> some View {
        let configured = content
            .environment(\.portalHeaderContent, config)
            .environment(\.portalHeaderAccessoryView, accessoryAnyView)
            .environment(\.portalHeaderLayout, config.layout)
            .environment(\.titleProgress, titleProgress)
            .environment(\.accessoryFlowing, accessoryFlowing)
            .onPreferenceChange(PortalHeaderFontKey.self) { fonts in
                titleFonts.merge(fonts, uniquingKeysWith: { _, new in new })
            }
            .onPreferenceChange(AccessorySourceHeightKey.self) { height in
                accessorySourceHeight = height
            }
            .overlayPreferenceValue(AnchorKey.self) { anchors in
                renderTransition(anchors: anchors)
            }
        if #available(iOS 18.0, macOS 15.0, *) {
            configured
                .onScrollPhaseChange { _, phase in
                    scrollActivityChanged(phase == .interacting || phase == .decelerating)
                }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
                    scrollOffsetChanged(offset)
                }
        } else {
            #if canImport(UIKit)
            configured.background {
                PortalHeaderScrollObserver(onOffset: scrollOffsetChanged, onChange: scrollActivityChanged)
            }
            #else
            configured
            #endif
        }
    }

    private func scrollActivityChanged(_ scrolling: Bool) {
        let wasScrolling = isScrolling
        isScrolling = scrolling

        // When scrolling stops, snap based on configured behavior
        // Only snap if we're in the transition zone (progress between 0 and 1)
        if wasScrolling && !isScrolling && titleProgress > 0.0 && titleProgress < 1.0 {
            let snapTarget: Double?

            switch config.snappingBehavior {
            case .directional:
                // Snap based on scroll direction: down → 1.0, up → 0.0
                let target = lastScrollDirection.isDown ? 1.0 : 0.0
                snapTarget = target

            case .nearest:
                // Snap to nearest position based on midpoint
                let target = titleProgress > 0.5 ? 1.0 : 0.0
                snapTarget = target

            case .none:
                // No snapping
                snapTarget = nil
            }

            if let snapTarget = snapTarget {
                withAnimation(headerAnimation(duration: PortalHeaderTokens.transitionDuration)) {
                    titleProgress = snapTarget
                }

                // Remember that we've snapped (for directional behavior persistence)
                hasSnapped = true
                snappedValue = snapTarget
            }
        }
    }

    private func headerAnimation(duration: Double) -> Animation {
        if #available(iOS 17.0, *) { return .smooth(duration: duration) }
        return .easeInOut(duration: duration)
    }

    private func scrollOffsetChanged(_ newOffset: CGFloat) {
        let currentDirection: ScrollDirection = newOffset > scrollOffset ? .down : .up

        // Track direction during scroll (ignore tiny movements to prevent jitter)
        if abs(newOffset - scrollOffset) > PortalHeaderTokens.scrollDirectionThreshold {
            lastScrollDirection = currentDirection
        }

        scrollOffset = newOffset

        // If accessory is flowing, start earlier (when it's partially scrolled)
        // Otherwise use full height or fallback
        let hasFlowingAccessory = config.displays.contains(.accessory)
        let startAt: CGFloat

        if hasFlowingAccessory && accessorySourceHeight > 0 {
            startAt = accessorySourceHeight / PortalHeaderTokens.accessoryStartDivisor
        } else {
            startAt = accessorySourceHeight > 0 ? accessorySourceHeight : PortalHeaderTokens.fallbackStartOffset
        }

        let progress = PortalHeaderCalculations.calculateProgress(
            scrollOffset: newOffset,
            startAt: startAt,
            range: PortalHeaderTokens.transitionRange
        )

        // Only update progress while actively scrolling
        if isScrolling {
            // If we've snapped and user continues scrolling in same direction, keep it snapped
            if hasSnapped {
                let shouldKeepSnapped = (snappedValue == 1.0 && currentDirection.isDown) || (snappedValue == 0.0 && !currentDirection.isDown)

                if shouldKeepSnapped {
                    // Keep snapped, don't update progress
                    return
                } else {
                    // User reversed direction, reset snap state
                    hasSnapped = false
                }
            }

            withAnimation(headerAnimation(duration: PortalHeaderTokens.scrollAnimationDuration)) {
                titleProgress = progress
            }
        }
    }

    @ViewBuilder
    private func renderTransition(anchors: [AnchorKeyID: Anchor<CGRect>]) -> some View {
        GeometryReader { geometry in
            let titleSrcKey = AnchorKeyID(kind: "source", id: config.id, type: "title")
            let titleDstKey = AnchorKeyID(kind: "destination", id: config.id, type: "title")
            let accessorySrcKey = AnchorKeyID(kind: "source", id: config.id, type: "accessory")
            let accessoryDstKey = AnchorKeyID(kind: "destination", id: config.id, type: "accessory")

            // titleProgress is already clamped 0-1 by PortalHeaderCalculations.calculateProgress
            let progress = CGFloat(titleProgress)
            let hasBothAccessoryAnchors = anchors[accessorySrcKey] != nil && anchors[accessoryDstKey] != nil

            // Update accessoryFlowing based on whether both anchors exist
            // onAppear: Set initial state when view first renders
            // onChange: Update state when anchors change (e.g., during navigation or config changes)
            Color.clear
                .onAppear {
                    accessoryFlowing = hasBothAccessoryAnchors
                }
                .onChange(of: hasBothAccessoryAnchors) { newValue in
                    accessoryFlowing = newValue
                }

            // Resolve each source once so anchor removal does not replace the rendered
            // transition view. Keep using the last measured source bounds until progress
            // reaches the destination.
            if let titleDst = anchors[titleDstKey] {
                let destinationRect = geometry[titleDst]
                let sourceRect = anchors[titleSrcKey].map { geometry[$0] }
                    ?? (lastKnownTitleSourceRect != .zero ? lastKnownTitleSourceRect : destinationRect)
                renderTitle(sourceRect: sourceRect, destinationRect: destinationRect, progress: progress)
            }

            if let accessoryDst = anchors[accessoryDstKey] {
                let destinationRect = geometry[accessoryDst]
                let sourceRect = anchors[accessorySrcKey].map { geometry[$0] }
                    ?? (lastKnownAccessorySourceRect != .zero ? lastKnownAccessorySourceRect : destinationRect)
                renderAccessory(sourceRect: sourceRect, destinationRect: destinationRect, progress: progress)
            }
        }
    }

    @ViewBuilder
    private func renderTitle(sourceRect: CGRect, destinationRect: CGRect, progress: CGFloat) -> some View {
        if let sourceFont = titleFonts[AnchorKeyID(kind: "source", id: config.id, type: "title")],
           let destinationFont = titleFonts[AnchorKeyID(kind: "destination", id: config.id, type: "title")] {
            PortalHeaderTitleTransition(
                title: config.title,
                sourceFont: sourceFont,
                destinationFont: destinationFont,
                sourceRect: sourceRect,
                destinationRect: destinationRect,
                progress: Double(progress)
            )
            .onChange(of: sourceRect) { newRect in
                cacheTitleSourceRect(newRect)
            }
            .onAppear {
                cacheTitleSourceRect(sourceRect)
            }
        }
    }

    private func cacheTitleSourceRect(_ rect: CGRect) {
        guard rect != .zero else { return }
        lastKnownTitleSourceRect = rect
    }

    @ViewBuilder
    private func renderAccessory(sourceRect: CGRect, destinationRect: CGRect, progress: CGFloat) -> some View {
        if let accessory = accessoryContent {
            let position = PortalHeaderCalculations.calculatePosition(
                sourceRect: sourceRect,
                destinationRect: destinationRect,
                progress: progress
            )
            let destinationScale = min(
                destinationRect.width / max(sourceRect.width, 1),
                destinationRect.height / max(sourceRect.height, 1)
            )
            let scale = 1 + (destinationScale - 1) * progress

            accessory
                .frame(width: sourceRect.width, height: sourceRect.height)
                .scaleEffect(scale)
                .position(x: position.x, y: position.y)
                .modifier(PortalHeaderVisibility(progress: titleProgress, layer: .transition))
                .onChange(of: sourceRect) { newRect in
                    cacheAccessorySourceRect(newRect)
                }
                .onAppear {
                    cacheAccessorySourceRect(sourceRect)
                }
        }
    }

    private func cacheAccessorySourceRect(_ rect: CGRect) {
        guard rect != .zero else { return }
        lastKnownAccessorySourceRect = rect
    }
}

@available(iOS 16.0, macOS 15.0, *)
public extension View {
    /// Configures a flowing header with title and subtitle only.
    ///
    /// Apply this modifier to a NavigationStack to provide configuration for
    /// PortalHeaderView and portalHeaderDestination modifiers within.
    ///
    /// ## Usage
    ///
    /// ```swift
    /// NavigationStack {
    ///     ScrollView {
    ///         PortalHeaderView()
    ///     }
    ///     .portalHeaderDestination()
    /// }
    /// .portalHeader(title: "Profile", subtitle: "Settings")
    /// ```
    ///
    /// - Parameters:
    ///   - id: Optional identifier for multiple headers (default: "default")
    ///   - title: The main title text
    ///   - subtitle: Secondary subtitle text
    ///   - displays: Components to show in nav bar (default: [.title])
    ///   - layout: Layout style for nav bar (default: .horizontal)
    ///   - snappingBehavior: How to snap when scrolling stops (default: .directional)
    ///   - sourceTitleFont: Source font, including semantic presets (default: semibold title)
    ///   - destinationTitleFont: Toolbar font (default: headline)
    func portalHeader(
        id: String = "default",
        title: String,
        subtitle: String,
        displays: Set<PortalHeaderDisplayComponent> = [.title],
        layout: AccessoryLayout = .horizontal,
        snappingBehavior: SnappingBehavior = .directional,
        sourceTitleFont: Font = .title.weight(.semibold),
        destinationTitleFont: Font = .headline
    ) -> some View {
        let config = PortalHeaderContent(
            id: id,
            title: title,
            subtitle: subtitle,
            displays: displays,
            layout: layout,
            snappingBehavior: snappingBehavior,
            sourceTitleFont: sourceTitleFont,
            destinationTitleFont: destinationTitleFont
        )
        return modifier(PortalHeaderModifier<EmptyView>(config: config, accessoryContent: nil))
    }

    /// Configures a flowing header with title, subtitle, and custom accessory.
    ///
    /// Apply this modifier to a NavigationStack to provide configuration for
    /// PortalHeaderView and portalHeaderDestination modifiers within.
    ///
    /// ## Usage
    ///
    /// ```swift
    /// NavigationStack {
    ///     ScrollView {
    ///         PortalHeaderView()
    ///     }
    ///     .portalHeaderDestination(displays: [.title, .accessory])
    /// }
    /// .portalHeader(
    ///     title: "Profile",
    ///     subtitle: "Settings",
    ///     displays: [.title, .accessory]
    /// ) {
    ///     Image(systemName: "person.circle")
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - id: Optional identifier for multiple headers (default: "default")
    ///   - title: The main title text
    ///   - subtitle: Secondary subtitle text
    ///   - displays: Components to show in nav bar (default: [.title, .accessory])
    ///   - layout: Layout style for nav bar (default: .horizontal)
    ///   - snappingBehavior: How to snap when scrolling stops (default: .directional)
    ///   - sourceTitleFont: Source font, including semantic presets (default: semibold title)
    ///   - destinationTitleFont: Toolbar font (default: headline)
    ///   - accessory: View builder for custom accessory content
    func portalHeader<AccessoryContent: View>(
        id: String = "default",
        title: String,
        subtitle: String,
        displays: Set<PortalHeaderDisplayComponent> = [.title, .accessory],
        layout: AccessoryLayout = .vertical,
        snappingBehavior: SnappingBehavior = .directional,
        sourceTitleFont: Font = .title.weight(.semibold),
        destinationTitleFont: Font = .headline,
        @ViewBuilder accessory: () -> AccessoryContent
    ) -> some View {
        let config = PortalHeaderContent(
            id: id,
            title: title,
            subtitle: subtitle,
            displays: displays,
            layout: layout,
            snappingBehavior: snappingBehavior,
            sourceTitleFont: sourceTitleFont,
            destinationTitleFont: destinationTitleFont
        )
        return modifier(PortalHeaderModifier(config: config, accessoryContent: accessory()))
    }
}
