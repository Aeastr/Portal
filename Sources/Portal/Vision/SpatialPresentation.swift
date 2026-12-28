#if os(visionOS)
import SwiftUI

/// The depth of a shared element relative to its window during a transition.
public enum SharedElementDepth: Sendable, Equatable {
    /// Rise to this many points at halfway and settle at either endpoint.
    case arc(CGFloat)

    func offset(at progress: CGFloat, reduceMotion: Bool) -> CGFloat {
        switch self {
        case let .arc(peak): SpatialMotion.arc(peak, progress: progress, reduceMotion: reduceMotion)
        }
    }
}

// Keep the inline depth through the first measurement after reparenting.
// Otherwise visionOS commits the final z offset before the resize starts.
struct LiftElevation: ViewModifier {
    let points: CGFloat
    @State private var displayed: CGFloat = 0
    @Environment(\.portalLiftAnimation) private var animation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.offset(z: displayed)
            .onChange(of: points, initial: true) { _, target in
                withAnimation(reduceMotion ? nil : animation) { displayed = target }
            }
    }
}

private enum LiftAnimationKey: EnvironmentKey {
    static let defaultValue: Animation? = nil
}

private enum LiftDepthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

private enum FlightDepthKey: EnvironmentKey {
    static let defaultValue = SharedElementDepth.arc(0)
}

extension EnvironmentValues {
    var portalLiftAnimation: Animation? {
        get { self[LiftAnimationKey.self] }
        set { self[LiftAnimationKey.self] = newValue }
    }

    var portalLiftDepth: CGFloat {
        get { self[LiftDepthKey.self] }
        set { self[LiftDepthKey.self] = newValue }
    }

    var portalFlightDepth: SharedElementDepth {
        get { self[FlightDepthKey.self] }
        set { self[FlightDepthKey.self] = newValue }
    }
}

public extension View {
    /// Moves the live content forward in its window while presented. Defaults to zero.
    /// Apply outside Lift. Reduce Motion suppresses the offset.
    func liftDepth(_ points: CGFloat) -> some View {
        environment(\.portalLiftDepth, points)
    }

    /// Apply after the destination marker or to a common ancestor. Defaults to a flat path.
    func sharedElementDepth(_ depth: SharedElementDepth) -> some View {
        environment(\.portalFlightDepth, depth)
    }

    /// Replaces the inline controls with a native ornament while retaining their layout slot.
    /// Keep mutable state above both views. Provide a close control in the ornament.
    func liftOrnament<Controls: View>(
        isPresented: Binding<Bool>, attachmentAnchor: OrnamentAttachmentAnchor = .scene(.bottom),
        @ViewBuilder controls: () -> Controls
    ) -> some View {
        let presented = isPresented.wrappedValue
        return opacity(presented ? 0 : 1)
            .allowsHitTesting(!presented)
            .accessibilityHidden(presented)
            .ornament(visibility: presented ? .visible : .hidden, attachmentAnchor: attachmentAnchor) {
                controls()
            }
    }
}
#endif
