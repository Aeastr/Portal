#if canImport(UIKit)
import UIKit

/// Controller identity and rendered coordinates shared by page-owned presentations.
@available(iOS 16.0, *)
@MainActor
enum PresentationNavigation {
    static func contains(_ child: UIViewController, in ancestor: UIViewController) -> Bool {
        var current: UIViewController? = child
        while let controller = current {
            if controller === ancestor { return true }
            current = controller.parent
        }
        return false
    }

    static func screen(containing child: UIViewController) -> UIViewController? {
        var current: UIViewController? = child
        while let controller = current {
            if controller.parent is UINavigationController { return controller }
            current = controller.parent
        }
        return nil
    }

    /// Prefer the presentation tree for both ends. Model frames can already be at
    /// their final positions while an interactive navigation transition is visible.
    static func convert(_ rect: CGRect, from source: UIView, to destination: UIView) -> CGRect {
        guard let window = source.window, destination.window === window else { return .null }
        if let sourceLayer = source.layer.presentation(), let destinationLayer = destination.layer.presentation() {
            return sourceLayer.convert(rect, to: destinationLayer)
        }
        if let sourceLayer = source.layer.presentation(), let windowLayer = window.layer.presentation() {
            return destination.convert(sourceLayer.convert(rect, to: windowLayer), from: window)
        }
        return source.convert(rect, to: destination)
    }

    /// Determines occlusion using the actual transition hierarchy, including
    /// container views inserted by UIKit, instead of assuming push/pop ordering.
    static func isAbove(_ candidate: UIView, _ other: UIView) -> Bool {
        var branch: UIView? = candidate
        while let view = branch, let parent = view.superview {
            if other.isDescendant(of: parent) {
                var otherBranch = other
                while let next = otherBranch.superview, next !== parent { otherBranch = next }
                guard otherBranch !== view,
                      let candidateIndex = parent.subviews.firstIndex(of: view),
                      let otherIndex = parent.subviews.firstIndex(of: otherBranch) else { return false }
                return candidateIndex > otherIndex
            }
            branch = parent
        }
        return false
    }
}
#endif
