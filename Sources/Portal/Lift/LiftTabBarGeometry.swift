#if canImport(UIKit)
import UIKit

/// Reads the occupied bar rectangles, not a container's full safe-area strip.
/// Also recognizes containers exposing the public tab-bar accessibility trait,
/// so discovery does not depend on UIKit's internal view class names.
@available(iOS 16.0, *)
@MainActor
enum LiftTabBarGeometry {
    static func frames(in surface: UIView, window: UIWindow) -> [CGRect] {
        var frames: [CGRect] = []

        func visit(_ view: UIView, clippedTo clip: CGRect, opacity: CGFloat) {
            guard view !== surface, !view.isHidden else { return }
            let opacity = opacity * view.alpha
            guard opacity > 0.01 else { return }
            var childClip = clip
            let isBar = view is UITabBar || view.accessibilityTraits.contains(.tabBar)
            if isBar || view.clipsToBounds {
                let visibleFrame = view.convert(view.bounds, to: surface).intersection(clip)
                if isBar, PresentationGeometry.isUsable(visibleFrame) {
                    frames.append(visibleFrame)
                    return
                }
                if view.clipsToBounds { childClip = visibleFrame }
            }
            guard PresentationGeometry.isUsable(childClip) else { return }
            for child in view.subviews { visit(child, clippedTo: childClip, opacity: opacity) }
        }

        let windowFrame = window.convert(window.bounds, to: surface)
        for view in window.subviews { visit(view, clippedTo: windowFrame, opacity: 1) }
        return frames
    }
}
#endif
