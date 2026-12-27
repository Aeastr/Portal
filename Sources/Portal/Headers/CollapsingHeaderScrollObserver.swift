#if canImport(UIKit) && !os(visionOS)
import UIKit

/// Observes every offset, including restoration and programmatic scrolling, without
/// replacing SwiftUI's scroll delegate. Scroll phases are needed only for optional snapping.
@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderScrollObserver: NSObject {
    private(set) weak var scrollView: UIScrollView?
    var onChange: (() -> Void)?
    var onDrag: (() -> Void)?
    private var observations: [NSKeyValueObservation] = []

    func attach(to scroll: UIScrollView) {
        guard scrollView !== scroll else { return }
        detach()
        scrollView = scroll
        observations = [
            scroll.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.onChange?() }
            },
            scroll.observe(\.contentSize, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.onChange?() }
            },
            scroll.observe(\.contentInset, options: [.new]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.onChange?() }
            }
        ]
        scroll.panGestureRecognizer.addTarget(self, action: #selector(dragChanged))
    }

    var offset: CGFloat {
        guard let scrollView else { return 0 }
        return scrollView.contentOffset.y + scrollView.adjustedContentInset.top
    }

    var maximumOffset: CGFloat {
        guard let scrollView else { return 0 }
        return max(0, scrollView.contentSize.height + scrollView.adjustedContentInset.top +
                   scrollView.adjustedContentInset.bottom - scrollView.bounds.height)
    }

    @objc private func dragChanged() { onDrag?(); onChange?() }

    // Detach explicitly when changing scroll views. At destruction the KVO
    // tokens invalidate automatically and the recognizer does not own its target.
    func detach() {
        observations.removeAll()
        scrollView?.panGestureRecognizer.removeTarget(self, action: #selector(dragChanged))
        scrollView = nil
    }

    static func containing(_ source: UIView) -> UIScrollView? {
        var ancestor = source.superview
        while let view = ancestor {
            if let scroll = view as? UIScrollView { return scroll }
            ancestor = view.superview
        }
        return nil
    }
}
#endif
