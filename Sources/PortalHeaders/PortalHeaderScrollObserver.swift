#if canImport(UIKit)
import SwiftUI
import UIKit

/// Observes the header scroll view's native offset and drag/deceleration callbacks.
/// Other delegate callbacks continue to reach SwiftUI.
@available(iOS 13.0, *)
struct PortalHeaderScrollObserver: UIViewRepresentable {
    var onOffset: (CGFloat) -> Void
    var onChange: (Bool) -> Void


    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.proxy.onOffset = onOffset
        view.proxy.onChange = onChange
        view.scheduleAttachment()
    }

    static func dismantleUIView(_ view: Probe, coordinator: ()) {
        view.detach()
    }

    final class Probe: UIView {
        let proxy = DelegateProxy()
        private weak var scrollView: UIScrollView?
        private var attachmentPending = false
        private var isDismantled = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { releaseDelegate() }
            else { scheduleAttachment() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            scheduleAttachment()
        }

        func scheduleAttachment() {
            guard !isDismantled, !attachmentPending else { return }
            attachmentPending = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.attachmentPending = false
                guard !self.isDismantled, self.window != nil else { return }
                var ancestor = self.superview
                var target: UIScrollView?
                while let view = ancestor, target == nil {
                    target = self.findScrollView(in: view)
                    ancestor = view.superview
                }
                guard let scroll = target else { return }
                if self.scrollView !== scroll { self.releaseDelegate() }
                self.scrollView = scroll
                if scroll.delegate !== self.proxy {
                    self.proxy.original = scroll.delegate
                    scroll.delegate = self.proxy
                    self.proxy.onOffset?(scroll.contentOffset.y + scroll.adjustedContentInset.top)
                }
            }
        }

        private func findScrollView(in view: UIView) -> UIScrollView? {
            if view === self { return nil }
            if let scroll = view as? UIScrollView { return scroll }
            for child in view.subviews {
                if let scroll = findScrollView(in: child) { return scroll }
            }
            return nil
        }

        func detach() {
            isDismantled = true
            releaseDelegate()
            proxy.onOffset = nil
            proxy.onChange = nil
        }

        private func releaseDelegate() {
            if let scrollView, scrollView.delegate === proxy {
                scrollView.delegate = proxy.original
            }
            scrollView = nil
            proxy.original = nil
        }
    }

    final class DelegateProxy: NSObject, UIScrollViewDelegate {
        // Objective-C selector forwarding is nonisolated; delegate ownership is
        // still changed only by the main-actor scroll-view probe.
        nonisolated(unsafe) weak var original: (any UIScrollViewDelegate)?
        var onOffset: ((CGFloat) -> Void)?
        var onChange: ((Bool) -> Void)?

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            original?.scrollViewDidScroll?(scrollView)
            onOffset?(scrollView.contentOffset.y + scrollView.adjustedContentInset.top)
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            onChange?(true)
            original?.scrollViewWillBeginDragging?(scrollView)
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            original?.scrollViewDidEndDragging?(scrollView, willDecelerate: decelerate)
            onChange?(decelerate)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            original?.scrollViewDidEndDecelerating?(scrollView)
            onChange?(false)
        }

        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
            original?.scrollViewDidEndScrollingAnimation?(scrollView)
            onChange?(false)
        }

        override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || (original?.responds(to: selector) ?? false)
        }

        override func forwardingTarget(for selector: Selector!) -> Any? {
            if original?.responds(to: selector) == true { return original }
            return super.forwardingTarget(for: selector)
        }


    }
}
#endif
