#if canImport(UIKit)
import SwiftUI
import UIKit

@available(iOS 16.0, *)
struct HostedContentRoot<Content: View>: View {
    let content: Content
    let environment: EnvironmentValues
    var transaction: Transaction?
    var animationID: UUID?
    #if os(visionOS)
    var flightProgress: CGFloat = 0
    #endif
    private let updateID = UUID()

    var body: some View {
        Group {
            // Before 16.4 the hosting controller cannot disable safe-area regions.
            // Placement and keyboard avoidance are managed by the presentation layer.
            if #available(iOS 16.4, *) {
                content.environment(\.self, environment)
            } else {
                content.environment(\.self, environment).ignoresSafeArea()
            }
        }
        #if os(visionOS)
        .offset(z: environment.portalFlightDepth.offset(at: flightProgress, reduceMotion: environment.accessibilityReduceMotion))
        #endif
        // Root updates are evaluated outside the caller's withTransaction scope.
        // Key this to a root update so local state keeps its own animation behavior.
        .animation(transaction?.disablesAnimations == true ? nil : transaction?.animation,
                   value: animationID ?? updateID)
    }
}

@available(iOS 16.0, *)
@MainActor
class HostedContentController<Content: View>: UIViewController {
    let anchor = PresentationAnchorView()
    let hosting: UIHostingController<Content>
    var isFloating = false
    var lastInlineSize: CGSize = .zero
    var transaction = Transaction()
    var onWindowChange: (() -> Void)?
    var onLayout: (() -> Void)?
    var onAppearance: ((Bool) -> Void)?
    var onContentSizeChange: (() -> Void)?

    init(content: Content) {
        hosting = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func loadView() {
        view = anchor
        anchor.backgroundColor = .clear
        anchor.clipsToBounds = false
        anchor.windowChanged = { [weak self] in self?.onWindowChange?() }
        anchor.layoutChanged = { [weak self] in self?.layoutHostedContent() }
        addChild(hosting)
        if #available(iOS 16.4, *) { hosting.safeAreaRegions = [] }
        hosting.sizingOptions = [.preferredContentSize]
        hosting.view.backgroundColor = .clear
        hosting.view.clipsToBounds = false
        anchor.addSubview(hosting.view)
        hosting.didMove(toParent: self)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        onAppearance?(true)
    }

    override func viewWillDisappear(_ animated: Bool) {
        onAppearance?(false)
        super.viewWillDisappear(animated)
    }

    func update(content: Content, transaction: Transaction) {
        self.transaction = transaction
        withTransaction(transaction) { hosting.rootView = content }
    }

    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        if isFloating, lastInlineSize != .zero { return lastInlineSize }
        let size = hosting.sizeThatFits(in: CGSize(
            width: proposal.width ?? UIView.layoutFittingExpandedSize.width,
            height: proposal.height ?? UIView.layoutFittingExpandedSize.height
        ))
        return CGSize(width: max(0, size.width), height: max(0, size.height))
    }

    func layoutHostedContent() {
        if !isFloating {
            hosting.view.frame = anchor.bounds
            if !anchor.bounds.isEmpty { lastInlineSize = anchor.bounds.size }
        }
        onLayout?()
    }

    /// The window presentation layer has no owning view controller. End inline
    /// containment before moving the retained hosting view into that hierarchy.
    func detachHostingForPresentation() {
        isFloating = true
        guard hosting.parent != nil else { return }
        hosting.willMove(toParent: nil)
        hosting.view.removeFromSuperview()
        hosting.removeFromParent()
    }

    func returnInline() {
        loadViewIfNeeded()
        let needsContainment = hosting.parent !== self
        if needsContainment {
            hosting.view.removeFromSuperview()
            addChild(hosting)
        }
        isFloating = false
        hosting.view.transform = .identity
        anchor.addSubview(hosting.view)
        hosting.view.frame = anchor.bounds
        hosting.view.alpha = 1
        if needsContainment { hosting.didMove(toParent: self) }
        anchor.setNeedsLayout()
    }

    override func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        anchor.invalidateIntrinsicContentSize()
        onContentSizeChange?()
        anchor.setNeedsLayout()
    }

    var enclosingTransition: (any UIViewControllerTransitionCoordinator)? {
        var controller: UIViewController? = self
        while let current = controller {
            if let transition = current.transitionCoordinator { return transition }
            controller = current.parent
        }
        return nil
    }
}

/// CADisplayLink retains its target; this proxy keeps presentation owners weak.
@available(iOS 16.0, *)
@MainActor
final class PresentationDisplayLink {
    @MainActor private final class Target: NSObject {
        var tick: (() -> Void)?
        @objc func update() { tick?() }
    }
    private let target = Target()
    private var invalidate: (@MainActor @Sendable () -> Void)?

    func start(_ tick: @escaping () -> Void) {
        guard invalidate == nil else { return }
        target.tick = tick
        let link = CADisplayLink(target: target, selector: #selector(Target.update))
        link.add(to: .main, forMode: .common)
        invalidate = { link.invalidate() }
    }

    func stop() {
        invalidate?()
        invalidate = nil
        target.tick = nil
    }

    deinit {
        if let invalidate { performPresentationCleanup(invalidate) }
    }
}

// Avoid the back-deployed isolated deinit runtime on iOS 18. Capture only
// the resources being released, never the object being destroyed.
@available(iOS 16.0, *)
func performPresentationCleanup(_ cleanup: @escaping @MainActor @Sendable () -> Void) {
    if Thread.isMainThread {
        MainActor.assumeIsolated { cleanup() }
    } else {
        DispatchQueue.main.async(execute: cleanup)
    }
}
#endif
