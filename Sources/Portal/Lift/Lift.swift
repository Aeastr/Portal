#if canImport(UIKit) || os(macOS)
import SwiftUI

/// Keeps one live SwiftUI subtree while lifting it above its surrounding interface.
///
/// The inline layout retains its footprint until the content returns. Use ordinary
/// `frame`, `scaleEffect`, and `animation(_:value:)` modifiers to describe the change.
/// The control can receive touches during its return and set the binding back to true.
/// Modifiers inside `Lift` travel with the content; modifiers outside size its inline slot.
@available(iOS 16, macOS 15, *)
public struct Lift<Content: View>: View {
    @Binding private var isPresented: Bool
    private let content: Content
    #if os(macOS)
    private var boundary: LiftBoundary = .window

    public init(isPresented: Binding<Bool>, boundary: LiftBoundary, @ViewBuilder content: () -> Content) {
        self.init(isPresented: isPresented, content: content)
        self.boundary = boundary
    }
    #else
    /// Builds content with the live geometry of its inline slot.
    /// Query the geometry during layout or gesture handling as the lift moves.
    public init<BodyContent: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping @MainActor (LiftGeometry) -> BodyContent
    ) where Content == LiftGeometryReader<BodyContent> {
        _isPresented = isPresented
        self.content = LiftGeometryReader(content: content)
    }

    #if os(visionOS)
    @Environment(\.portalLiftDepth) private var depth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif
    @Environment(\.liftDismissal) private var dismissal
    @Environment(\.liftPlacement) private var placement
    @Environment(\.liftAvoidance) private var avoidance
    @Environment(\.liftConstrainedToWindow) private var constrained

    #endif

    public init(isPresented: Binding<Bool>, @ViewBuilder content: () -> Content) {
        _isPresented = isPresented
        self.content = content()
    }

    public var body: some View {
        #if os(macOS)
        LiftRepresentable(isPresented: $isPresented, content: content, boundary: boundary)
        #else
        let progress: CGFloat = isPresented ? 1 : 0
        #if os(visionOS)
        let elevation = SpatialMotion.elevation(depth, presented: isPresented, reduceMotion: reduceMotion)
        let presentedContent = content.modifier(LiftElevation(points: elevation))
        #else
        let presentedContent = content
        #endif
        return LiftRepresentable(isPresented: $isPresented, content: presentedContent.background {
            if constrained == .always {
                LiftMotion(progress: progress)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }, dismissal: dismissal, placement: placement, avoidance: avoidance)
        #endif
    }
}
#endif

#if canImport(UIKit)
// Sample the same SwiftUI transaction as the resizing content. The hosting
// viewport switches to its final size before the visible content gets there.
@available(iOS 16.0, *)
private struct LiftMotion: View, Animatable {
    nonisolated var progress: CGFloat
    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View { LiftMotionSample(progress: progress) }
}

@available(iOS 16.0, *)
private struct LiftMotionSample: UIViewRepresentable {
    let progress: CGFloat
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) {
        context.environment.liftGeometry?.sampleTransitionProgress(progress)
    }
}

/// Controls the handoff back to the inline view after an animated return.
@available(iOS 16.0, *)
public enum LiftFade: Hashable, Sendable {
    case always
    case never
}

@available(iOS 16.0, *)
struct LiftFadeConfiguration: Sendable {
    let duration: TimeInterval
    let opacity: Double

    init?(_ mode: LiftFade, duration: TimeInterval, opacity: Double) {
        guard mode == .always, duration.isFinite, duration > 0,
              opacity.isFinite, opacity > 0 else { return nil }
        self.duration = duration
        self.opacity = min(opacity, 1)
    }
}

@available(iOS 16.0, *)
private struct LiftFadeKey: EnvironmentKey {
    static let defaultValue = LiftFadeConfiguration(.always, duration: 0.1, opacity: 1)
}

/// Controls how a lift moves between its inline and presented frames.
@available(iOS 16.0, *)
public enum LiftWindowConstraint: Equatable, Sendable {
    /// Fit each interpolated frame inside the window.
    case always
    /// Allow the transition to extend beyond the window edges.
    case never
}

@available(iOS 16.0, *)
private struct LiftWindowKey: EnvironmentKey {
    static let defaultValue = LiftWindowConstraint.never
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
    var liftFade: LiftFadeConfiguration? {
        get { self[LiftFadeKey.self] }
        set { self[LiftFadeKey.self] = newValue }
    }

    var liftConstrainedToWindow: LiftWindowConstraint {
        get { self[LiftWindowKey.self] }
        set { self[LiftWindowKey.self] = newValue }
    }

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
    /// Fades a snapshot over the live inline view after an animated return.
    /// Apply to Lift or an ancestor. Duration is in seconds. Opacity sets the
    /// snapshot's starting opacity from 0 to 1. Zero for either skips the fade.
    func liftFade(_ mode: LiftFade = .always, duration: TimeInterval = 0.1,
                  opacity: Double = 1) -> some View {
        environment(\.liftFade, LiftFadeConfiguration(mode, duration: duration, opacity: opacity))
    }

    /// Controls whether a lift stays inside its window during presentation and return.
    /// Apply to Lift. Content should resize about its center with the lift's animation.
    /// Oversized frames are centered along the affected axis. Defaults to `.never`.
    func liftConstrainedToWindow(_ constraint: LiftWindowConstraint) -> some View {
        environment(\.liftConstrainedToWindow, constraint)
    }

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
