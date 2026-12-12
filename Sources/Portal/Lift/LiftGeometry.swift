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

    init(source: UIView) { self.source = source }

    /// The inline layout anchor, including while the content is lifted.
    ///
    /// UIKit integrations may inspect its coordinate space and ancestors. Portal
    /// owns this view; do not reparent it or change its layout or appearance.
    public var sourceView: UIView? { source }

    /// The inline bounds converted into a view's coordinate space.
    /// Returns nil when either view is detached or belongs to a different window.
    /// Use the default model geometry to calculate layout and animation targets.
    /// Set `presentation` to track visible geometry, such as hit testing during a
    /// UIKit animation. Its coordinates match the destination's presentation state,
    /// which can differ from bounds just updated during layout.
    public func sourceFrame(in view: UIView, presentation: Bool = false) -> CGRect? {
        guard let source, let window = source.window, view.window === window else { return nil }
        if presentation, let sourceLayer = source.layer.presentation(), let destinationLayer = view.layer.presentation() {
            return sourceLayer.convert(sourceLayer.bounds, to: destinationLayer)
        }
        return source.convert(source.bounds, to: view)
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
