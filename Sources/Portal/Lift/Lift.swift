#if canImport(UIKit)
import SwiftUI

/// Keeps one live SwiftUI subtree while lifting it above its surrounding interface.
///
/// The inline layout retains its footprint until the content returns. Use ordinary
/// `frame`, `scaleEffect`, and `animation(_:value:)` modifiers to describe the change.
/// Modifiers inside `Lift` travel with the content; modifiers outside size its inline slot.
@available(iOS 16.0, *)
public struct Lift<Content: View>: View {
    @Binding private var isPresented: Bool
    private let content: Content
    @Environment(\.liftDismissal) private var dismissal
    @Environment(\.liftPlacement) private var placement
    @Environment(\.liftAvoidance) private var avoidance

    public init(isPresented: Binding<Bool>, @ViewBuilder content: () -> Content) {
        _isPresented = isPresented
        self.content = content()
    }

    public var body: some View {
        LiftRepresentable(isPresented: $isPresented, content: content,
                          dismissal: dismissal, placement: placement, avoidance: avoidance)
    }
}

/// Outside interactions that dismiss a lift. Accessibility Escape also closes the lift.
@available(iOS 16.0, *)
public struct LiftDismissal: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Consumes an outside tap and closes the lift.
    public static let outsideTap = Self(rawValue: 1 << 0)
    /// Closes the lift while allowing the underlying scroll gesture to continue.
    public static let outsideScroll = Self(rawValue: 1 << 1)
    /// Captures outside touches on the presentation layer. Combine with
    /// `.outsideTap` to dismiss on tap and keep background scrolling still.
    public static let blocksBackgroundInteraction = Self(rawValue: 1 << 2)
    public static let outsideInteraction: Self = [.outsideTap, .outsideScroll]
    public static let disabled: Self = []
}

/// Where lifted content is placed in its window's presentation layer.
@available(iOS 16.0, *)
public enum LiftPlacement: Equatable, Sendable {
    /// Aligns the same point in the inline and lifted frames, then fits the window.
    case source(anchor: UnitPoint = .center, offset: CGSize = .zero)
    /// Centers the content in the window's usable area.
    case centered
}

@available(iOS 16.0, *)
private struct LiftDismissalKey: EnvironmentKey {
    static let defaultValue: LiftDismissal = .outsideInteraction
}

@available(iOS 16.0, *)
private struct LiftPlacementKey: EnvironmentKey {
    static let defaultValue: LiftPlacement = .source()
}

@available(iOS 16.0, *)
extension EnvironmentValues {
    var liftDismissal: LiftDismissal {
        get { self[LiftDismissalKey.self] }
        set { self[LiftDismissalKey.self] = newValue }
    }
    var liftPlacement: LiftPlacement {
        get { self[LiftPlacementKey.self] }
        set { self[LiftPlacementKey.self] = newValue }
    }
}

@available(iOS 16.0, *)
public extension View {
    /// Configures outside dismissal for lifts in this view.
    func liftDismissal(_ behavior: LiftDismissal) -> some View {
        environment(\.liftDismissal, behavior)
    }

    /// Configures placement for lifts in this view.
    func liftPlacement(_ placement: LiftPlacement) -> some View {
        environment(\.liftPlacement, placement)
    }
}
#endif
