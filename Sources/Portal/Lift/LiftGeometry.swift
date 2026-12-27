#if canImport(UIKit)
import SwiftUI
import UIKit

/// Live access to a lift's original inline position for custom UIKit content.
///
/// Read this from `EnvironmentValues.liftGeometry` inside a lift. Queries use the
/// current layout; they do not publish SwiftUI updates when the source moves.
@available(iOS 16.0, *)
@MainActor
public final class LiftGeometry {
    var onProgress: ((CGFloat) -> Void)?
    private var contentProgress: CGFloat?

    /// Supply the visible resize fraction from custom animatable content, including
    /// both endpoints. Pass nil to resume automatic sampling. This value only
    /// affects lifts using `.liftConstrainedToWindow(.always)`.
    public func updateTransitionProgress(_ progress: CGFloat?) {
        contentProgress = progress
        if let progress { onProgress?(progress) }
    }

    func sampleTransitionProgress(_ progress: CGFloat) {
        // A background can receive the destination during expanded measurement,
        // before the visible content has rendered its first intermediate size.
        guard contentProgress == nil else { return }
        onProgress?(progress)
    }

    static func transitionCenter(from source: CGRect, to destination: CGRect,
                                 progress: CGFloat, in bounds: CGRect) -> CGPoint {
        let frame = PresentationGeometry.interpolate(from: source, to: destination,
                                                     progress: min(1, max(0, progress)))
        let fitted = PresentationGeometry.fitting(frame, inside: bounds)
        return CGPoint(x: fitted.midX, y: fitted.midY)
    }

    private weak var source: UIView?
    var avoidance = LiftAvoidanceConfiguration()

    init(source: UIView) { self.source = source }

    /// The inline layout anchor, including while the content is lifted.
    ///
    /// UIKit integrations may inspect its coordinate space and ancestors. Portal
    /// owns this view; do not reparent it or change its layout or appearance.
    public var sourceView: UIView? { source }

    /// The bounds proposed to expanded content, converted to the given view.
    ///
    /// Available before presentation and while lifted. Includes configured edge
    /// insets, display divisions and safe-area limits. Local obstacles such as
    /// tab bars affect placement within these bounds. Returns nil when the
    /// views are detached, in different windows or have no usable area.
    public func availableBounds(in view: UIView) -> CGRect? {
        guard let window = source?.window, view === window || view.window === window,
              let frame = sourceFrame(in: window), PresentationGeometry.isUsable(frame) else { return nil }
        let limits = LiftAvoidanceResolver.measurement(avoidance, in: window, window: window, source: frame)
        guard !limits.bounds.isEmpty, PresentationGeometry.isUsable(limits.bounds) else { return nil }
        return window.convert(limits.bounds, to: view)
    }

    /// The inline bounds converted into a view's coordinate space.
    /// Returns nil when either view is detached or belongs to a different window.
    /// Use the default model geometry to calculate layout and animation targets.
    /// Set `presentation` to track visible geometry, such as hit testing during a
    /// UIKit animation. Its coordinates match the destination's presentation state,
    /// which can differ from bounds just updated during layout.
    public func sourceFrame(in view: UIView, presentation: Bool = false) -> CGRect? {
        // A UIWindow is its own coordinate space even when its window property is nil.
        guard let source, let window = source.window, view === window || view.window === window else { return nil }
        if presentation, let sourceLayer = source.layer.presentation(), let destinationLayer = view.layer.presentation() {
            return sourceLayer.convert(sourceLayer.bounds, to: destinationLayer)
        }
        return source.convert(source.bounds, to: view)
    }
}

/// Resolves the nearest lift's geometry inside its hosted SwiftUI subtree.
@available(iOS 16.0, *)
public struct LiftGeometryReader<Content: View>: View {
    @Environment(\.liftGeometry) private var geometry
    private let content: @MainActor (LiftGeometry) -> Content

    init(content: @escaping @MainActor (LiftGeometry) -> Content) {
        self.content = content
    }

    public var body: some View {
        if let geometry { content(geometry) }
    }
}

@available(iOS 16.0, *)
private struct LiftGeometryKey: EnvironmentKey {
    static let defaultValue: LiftGeometry? = nil
}

@available(iOS 16.0, *)
public extension EnvironmentValues {
    /// Geometry for the nearest enclosing lift, or nil outside lifted content.
    internal(set) var liftGeometry: LiftGeometry? {
        get { self[LiftGeometryKey.self] }
        set { self[LiftGeometryKey.self] = newValue }
    }
}
#endif
