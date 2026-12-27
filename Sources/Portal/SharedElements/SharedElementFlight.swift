#if canImport(UIKit)
import SwiftUI
import UIKit

/// A fixed window-sized canvas owns the entire flight. UIKit supplies progress;
/// SwiftUI owns geometry and styling, avoiding two simultaneous layout transforms.
@available(iOS 16.0, *)
@MainActor
final class SharedElementFlight {
    private let window: UIWindow
    private var source: (any SharedElementEndpoint)?
    private let destination: any SharedElementEndpoint
    private let sourceFrame: CGRect
    private var scrollOrigins: [ScrollOrigin] = []

    private struct ScrollOrigin {
        weak var view: UIScrollView?
        let offset: CGPoint
    }

    // Fallback for transitions that don't expose a matching source page.
    private func captureScrollOrigins() {
        scrollOrigins.removeAll()
        var ancestor = source?.anchor.superview
        while let view = ancestor {
            if let scroll = view as? UIScrollView {
                scrollOrigins.append(ScrollOrigin(view: scroll, offset: scroll.contentOffset))
            }
            ancestor = view.superview
        }
    }

    // Measure inside the source page, excluding UIKit's animated page transform.
    // A navigation page rests in its container. A full-window presenter can be
    // scaled behind a sheet, so use the window's unscaled bounds in that case.
    static func restingFrame(of endpoint: any SharedElementEndpoint, in window: UIWindow,
                             transition: SharedElementTransition, pageKey: UITransitionContextViewControllerKey) -> CGRect? {
        let anchor = endpoint.anchor
        guard anchor.window === window, let coordinator = transition.activeCoordinator,
              let page = coordinator.viewController(forKey: pageKey)?.viewIfLoaded,
              anchor.isDescendant(of: page), page !== anchor else { return nil }
        let local = anchor.convert(anchor.bounds, to: page)
        guard PresentationGeometry.isUsable(local) else { return nil }
        let relative = local.offsetBy(dx: -page.bounds.minX, dy: -page.bounds.minY)
        let container = coordinator.containerView
        if transition.presentationStyle == .none, container.window === window,
           container.bounds.size == page.bounds.size {
            return container.convert(relative.offsetBy(dx: container.bounds.minX, dy: container.bounds.minY), to: window)
        }
        guard page.bounds.size == window.bounds.size else { return nil }
        return relative.offsetBy(dx: window.bounds.minX, dy: window.bounds.minY)
    }

    private var landingFrame: CGRect {
        if let source, let nativeTransition,
           let current = Self.restingFrame(of: source, in: window, transition: nativeTransition, pageKey: .to) {
            return current
        }
        return scrollOrigins.reduce(sourceFrame) { frame, origin in
            guard let offset = origin.view?.contentOffset else { return frame }
            return frame.offsetBy(dx: origin.offset.x - offset.x, dy: origin.offset.y - offset.y)
        }
    }

    var resolveSource: (() -> (any SharedElementEndpoint)?)?
    private let contentReturning: Bool
    private(set) var returning: Bool
    private let entryID = UUID()
    private let displayLink = PresentationDisplayLink()
    private let progress = SharedElementProgress()
    private let progressView = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    private var layer: PresentationLayer?
    private var hosting: UIHostingController<SharedElementTransitionRoot>?
    private var hiddenEndpoints: [SharedElementVisibility.Lease] = []
    private var nativeTransition: SharedElementTransition?
    private var handoffProgress: SharedElementHandoffProgress?
    private var pendingHandoff: DispatchWorkItem?
    private var frozenEndFrame: CGRect?
    private var lastEndFrame = CGRect.zero
    private var geometryOnly = false
    private var startFrame = CGRect.zero
    private var initialContent: AnyView?
    private var initialEnvironment = EnvironmentValues()
    private var contentAnimation: Animation?
    private var geometryAnimation: Animation?
    private var geometryPath = SharedElementFlightGeometry.Path(start: .zero, end: .zero)
    private var animationInstalled = false
    private var finished = false
    private(set) var renderedFrame = CGRect.zero
    private(set) var renderedProgress = 0.0
    private(set) var rootUpdateCount = 0
    var completion: ((Bool) -> Void)?
    var onFadeFinished: (() -> Void)?
    var onFade: ((SharedElementFlight) -> Void)?

    init(window: UIWindow, source: (any SharedElementEndpoint)?, destination: any SharedElementEndpoint,
         sourceFrame: CGRect, returning: Bool) {
        self.window = window
        self.source = source
        self.destination = destination
        self.sourceFrame = sourceFrame
        self.returning = returning
        self.contentReturning = returning
    }

    func contains(_ endpoint: any SharedElementEndpoint) -> Bool {
        source === endpoint || destination === endpoint
    }

    func start(transition: SharedElementTransition?) {
        guard !finished else { return }
        guard !destination.reduceMotion else { finish(cancelled: false); return }
        if let result = transition?.result { finish(cancelled: result); return }
        PortalDiagnosticsRecorder.record("flightPrepare", [
            "flight": entryID.uuidString, "returning": returning,
            "coordinator": transition?.coordinatorIdentifier ?? "nil",
            "source": PortalDiagnosticsRecorder.endpoint(source), "destination": PortalDiagnosticsRecorder.endpoint(destination)])
        let layer = PresentationLayer.acquire(in: window)
        self.layer = layer
        nativeTransition = transition
        if returning { captureScrollOrigins() }
        let first = returning ? destination : (source ?? destination)
        startFrame = returning ? visibleFrame(of: destination, in: layer) : sourceFrame
        lastEndFrame = endFrame
        geometryPath = .init(start: startFrame, end: lastEndFrame)
        renderedFrame = startFrame
        initialContent = first.transitionContent
        initialEnvironment = first.transitionEnvironment
        geometryOnly = source == nil || source?.transitionContentType != destination.transitionContentType
        if #unavailable(iOS 17.0) { geometryOnly = true }
        let host = UIHostingController(rootView: root(revision: 0))
        hosting = host
        PortalDiagnosticsRecorder.record("flightHostCreated", ["flight": entryID.uuidString])
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        host.view.backgroundColor = .clear
        host.view.clipsToBounds = false
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        PortalDiagnosticsRecorder.record("flightHostLoaded", ["flight": entryID.uuidString])
        layer.install(.init(view: host.view, isInteractive: false, dismissal: [], dismiss: {}), id: entryID)
        PortalDiagnosticsRecorder.record("flightCanvasInstalled", ["flight": entryID.uuidString])
        UIView.performWithoutAnimation {
            host.view.frame = layer.bounds
            host.view.layoutIfNeeded()
        }
        for endpoint in [source, destination].compactMap({ $0 }) {
            hiddenEndpoints.append(endpoint.visibility.hide())
        }
        PortalDiagnosticsRecorder.record("flightStart", [
            "flight": entryID.uuidString, "returning": returning,
            "coordinator": transition?.coordinatorIdentifier ?? "nil",
            "startFrame": NSCoder.string(for: startFrame), "endFrame": NSCoder.string(for: endFrame),
            "source": PortalDiagnosticsRecorder.endpoint(source), "destination": PortalDiagnosticsRecorder.endpoint(destination),
            "canvas": PortalDiagnosticsRecorder.view(host.view), "geometryOnly": geometryOnly])

        if let transition {
            if returning { transition.trackSheetDismissal() }
            if #available(iOS 17.0, *) {
                configureAnimations()
            } else if let coordinator = transition.activeCoordinator {
                contentAnimation = .easeInOut(duration: coordinator.transitionDuration)
            }
            observe(transition)
            guard !finished else { return }
            // Destination layout can become available after UIKit has started.
            // Join its current frame instead of displaying a zero-progress frame.
            sample()
        } else if let animation = destination.transaction.animation, !destination.transaction.disablesAnimations {
            if #available(iOS 17.0, *) {
                configureAnimations()
            } else {
                contentAnimation = .easeInOut(duration: 0.35)
            }
            progressView.center.x = 0
            progressView.isUserInteractionEnabled = false
            layer.addSubview(progressView)
            update(progress: 0)
            displayLink.start { [weak self] in
                guard let self else { return }
                self.update(progress: Double((self.progressView.layer.presentation()?.position.x
                                              ?? self.progressView.center.x) / 1_000))
            }
            PresentationAnimation.animate(animation, changes: { [self] in
                progressView.center.x = 1_000
            }, completion: { [self] in finish(cancelled: false) })
        } else {
            finish(cancelled: false)
        }
    }

    func sample() {
        guard let native = nativeTransition, native.result == nil else { return }
        native.sample()
    }

    private func updateFromNative() {
        guard let native = nativeTransition, native.result == nil else { return }
        // A lazy grid can recreate the marker after the return starts.
        if returning, source?.anchor.window !== window, let replacement = resolveSource?(), replacement !== source {
            source = replacement
            hiddenEndpoints.append(replacement.visibility.hide())
            captureScrollOrigins()
        }
        if let settlement = native.settlement, settlement.cancelled {
            handoffProgress?.cancel(at: settlement.progress)
        }
        let value = handoffProgress?.value(at: native.progress) ?? native.progress
        if contentReturning, native.followsSheet {
            // Keep the destination aligned with its sheet even if rubber-banding
            // or a previous cancelled drag changed the content's resting layout.
            guard let sample = native.sheetSample, let layer, destination.anchor.window === window else { return }
            update(progress: value, path: sample.elementPath(
                visibleDestination: visibleFrame(of: destination, in: layer), source: landingFrame))
        } else {
            update(progress: value)
        }
    }

    /// Retarget the existing canvas and SwiftUI animation, keeping both endpoint
    /// visibility leases. Rebuilding from the destination would flash its final
    /// size and restart the styling morph when a push is caught mid-animation.
    @discardableResult
    func continueReturning(source: (any SharedElementEndpoint)?, transition: SharedElementTransition) -> Bool {
        guard !finished, !returning, let previous = nativeTransition,
              previous !== transition, previous.presentationStyle == .none,
              transition.presentationStyle == .none, transition.result == nil else { return false }
        pendingHandoff?.cancel()
        pendingHandoff = nil
        frozenEndFrame = lastEndFrame
        handoffProgress = SharedElementHandoffProgress(interruptedValue: renderedProgress)
        returning = true
        if let source, self.source !== source {
            hiddenEndpoints.append(source.visibility.hide())
            self.source = source
        }
        captureScrollOrigins()
        previous.removeSampleObserver(id: entryID)
        nativeTransition = transition
        PortalDiagnosticsRecorder.record("flightHandoff", [
            "flight": entryID.uuidString,
            "fromCoordinator": previous.coordinatorIdentifier,
            "coordinator": transition.coordinatorIdentifier,
            "progress": PortalDiagnosticsRecorder.number(renderedProgress),
            "renderedFrame": NSCoder.string(for: renderedFrame),
            "canvas": PortalDiagnosticsRecorder.view(hosting?.view)])
        observe(transition)
        sample()
        return true
    }

    private func observe(_ native: SharedElementTransition) {
        native.onSample(id: entryID) { [weak self, weak native] in
            guard let self, self.nativeTransition === native else { return }
            self.updateFromNative()
        }
        native.onCompletion { [weak self, weak native] cancelled in
            guard let self, let native, self.nativeTransition === native else { return }
            if !cancelled, !self.returning, native.presentationStyle == .none,
               let value = native.completionProgress, value > 0, value < 0.999 {
                // UIKit can complete the push one frame before announcing the
                // interactive pop. Keep the last rendered pose through that gap.
                self.displayLink.stop()
                self.frozenEndFrame = self.lastEndFrame
                let cleanup = DispatchWorkItem { [weak self] in self?.finishPendingHandoff() }
                self.pendingHandoff = cleanup
                PortalDiagnosticsRecorder.record("flightAwaitingHandoff", [
                    "flight": self.entryID.uuidString,
                    "progress": PortalDiagnosticsRecorder.number(self.renderedProgress),
                    "renderedFrame": NSCoder.string(for: self.renderedFrame)])
                // A bounded grace period also handles completions whose final
                // display-link sample simply preceded UIKit's last frame.
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50), execute: cleanup)
            } else {
                self.finish(cancelled: cancelled)
            }
        }
    }

    func finishPendingHandoff() {
        guard pendingHandoff != nil else { return }
        finish(cancelled: false)
    }

    private func visibleFrame(of endpoint: any SharedElementEndpoint, in layer: PresentationLayer) -> CGRect {
        if endpoint.anchor.window === window,
           let visible = endpoint.anchor.layer.presentation(), let canvas = window.layer.presentation() {
            // A newly installed canvas has no presentation layer until the next
            // commit. The existing window can already measure the live endpoint.
            let frame = layer.convert(visible.convert(visible.bounds, to: canvas), from: window)
            if PresentationGeometry.isUsable(frame) { return frame }
        }
        if endpoint.anchor.window === window {
            let frame = endpoint.anchor.convert(endpoint.anchor.bounds, to: layer)
            if PresentationGeometry.isUsable(frame) { return frame }
        }
        return endpoint.lastFrame
    }

    private var endFrame: CGRect {
        if contentReturning { return landingFrame }
        if let frozenEndFrame { return frozenEndFrame }
        guard let layer else { return startFrame }
        // An arriving navigation page can still be translated. Sheets may be
        // inset, so their destination stays in the actual sheet coordinate space.
        if let nativeTransition, nativeTransition.presentationStyle == .none,
           let current = Self.restingFrame(of: destination, in: window, transition: nativeTransition, pageKey: .to) {
            return current
        }
        let live = destination.anchor.window === window
            ? destination.anchor.convert(destination.anchor.bounds, to: layer) : .null
        if PresentationGeometry.isUsable(live) { return live }
        return PresentationGeometry.isUsable(lastEndFrame) ? lastEndFrame : destination.lastFrame
    }

    @available(iOS 17.0, *)
    private func configureAnimations() {
        // Both animations read the same clock in SwiftUI's render pass. Only
        // appearance is bounded: movement keeps UIKit's full settling spring.
        contentAnimation = Animation(SharedElementProgressAnimation(progress: progress, clampsProgress: true))
        geometryAnimation = Animation(SharedElementProgressAnimation(progress: progress, clampsProgress: false))
    }

    private func root(revision: Int) -> SharedElementTransitionRoot {
        let target = contentReturning ? (source ?? destination) : destination
        var environment = revision == 0 || geometryOnly ? initialEnvironment : target.transitionEnvironment
        #if os(visionOS)
        // The destination owns the path in both directions, even when a different
        // content type keeps the source representation on the canvas.
        environment.portalFlightDepth = destination.transitionEnvironment.portalFlightDepth
        #endif
        return SharedElementTransitionRoot(
            content: revision == 0 || geometryOnly ? initialContent! : target.transitionContent,
            environment: environment,
            frame: renderedFrame, path: geometryPath, originalSize: geometryOnly ? startFrame.size : nil,
            contentAnimation: contentAnimation, geometryAnimation: geometryAnimation, revision: revision)
    }

    private func update(progress value: Double, path overridePath: SharedElementFlightGeometry.Path? = nil) {
        guard let hosting, !finished else { return }
        let contentProgress = SharedElementFlightGeometry.contentProgress(value)
        progress.update(value)
        renderedProgress = value
        lastEndFrame = endFrame
        // A caught push runs its original path backwards toward the source.
        let start = returning && !contentReturning ? landingFrame : startFrame
        let path = overridePath ?? .init(start: start, end: lastEndFrame)
        let layoutChanged = !geometryPath.hasSameLayout(as: path)
        if layoutChanged { geometryPath = path }
        let frame = geometryPath.frame(at: value)
        renderedFrame = frame
        var needsRootUpdate = !animationInstalled || layoutChanged
        // iOS 16 has no CustomAnimation. Its geometry-only compatibility path
        // still receives evaluated frames, using the same native sample.
        if #unavailable(iOS 17.0) { needsRootUpdate = true }
        if needsRootUpdate {
            withTransaction(Transaction(animation: nil)) {
                hosting.rootView = root(revision: 1)
            }
            animationInstalled = true
            rootUpdateCount += 1
        }
        PortalDiagnosticsRecorder.record("flightFrame", [
            "flight": entryID.uuidString, "progress": PortalDiagnosticsRecorder.number(value),
            "contentProgress": PortalDiagnosticsRecorder.number(contentProgress),
            "rootUpdateCount": rootUpdateCount, "layoutChanged": layoutChanged,
            "startFrame": NSCoder.string(for: path.start), "endFrame": NSCoder.string(for: path.end),
            "cachedSource": NSCoder.string(for: sourceFrame),
            "windowBounds": NSCoder.string(for: window.bounds),
            "renderedFrame": NSCoder.string(for: frame), "usable": PresentationGeometry.isUsable(frame),
            "source": PortalDiagnosticsRecorder.endpoint(source), "destination": PortalDiagnosticsRecorder.endpoint(destination),
            "canvas": PortalDiagnosticsRecorder.view(hosting.view),
            "surfaceIsFrontmost": layer.map { $0.superview?.subviews.last === $0 } ?? false])
    }

    // Fade only the overlay once both views agree on a frame in the window.
    private func fadeIfAligned(cancelled: Bool) -> Bool {
        guard let onFade, let canvas = hosting?.view, let layer,
              let nativeTransition, nativeTransition.result == cancelled,
              animationInstalled, !destination.reduceMotion, UIView.areAnimationsEnabled,
              let endpoint = (returning != cancelled ? source : destination),
              endpoint.anchor.window === window else { return false }
        guard endpoint.transitionEnvironment.portalSharedElementFade.includes(endpoint.role) else { return false }
        let frame = endpoint.anchor.convert(endpoint.anchor.bounds, to: layer)
        guard PresentationGeometry.isUsable(frame) else { return false }
        let target = contentReturning != returning ? 0.0 : 1.0
        let fraction = cancelled ? 1 - target : target
        // A stale or replaced endpoint must never leave a floating duplicate.
        guard abs(renderedProgress - fraction) < 0.01,
              abs(renderedFrame.midX - frame.midX) < 1,
              abs(renderedFrame.midY - frame.midY) < 1,
              abs(renderedFrame.width - frame.width) < 1,
              abs(renderedFrame.height - frame.height) < 1 else { return false }
        progress.update(fraction)
        canvas.accessibilityElementsHidden = true
        onFade(self)
        // The live endpoint is visible beneath the fading canvas and can scroll.
        displayLink.start { [weak canvas, weak endpoint, weak layer] in
            guard let canvas, let anchor = endpoint?.anchor, let layer,
                  anchor.window === layer.window else { return }
            let current = anchor.convert(anchor.bounds, to: layer)
            canvas.transform = CGAffineTransform(translationX: current.midX - frame.midX,
                                                 y: current.midY - frame.midY)
        }
        PortalDiagnosticsRecorder.record("fadeStart", ["returning": returning, "frame": NSCoder.string(for: frame)])
        UIView.animate(withDuration: 0.1, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            canvas.alpha = 0
        } completion: { [self] completed in
            PortalDiagnosticsRecorder.record("fadeEnd", ["completed": completed])
            removeCanvas()
        }
        return true
    }

    func removeCanvas() {
        displayLink.stop()
        progress.finish()
        layer?.remove(id: entryID)
        hosting = nil
        layer = nil
        onFadeFinished?()
        onFadeFinished = nil
    }

    func finish(cancelled: Bool) {
        guard !finished else { return }
        finished = true
        pendingHandoff?.cancel()
        pendingHandoff = nil
        PortalDiagnosticsRecorder.record("flightFinish", ["flight": entryID.uuidString, "cancelled": cancelled,
                                                          "renderedFrame": NSCoder.string(for: renderedFrame)])
        displayLink.stop()
        nativeTransition?.removeSampleObserver(id: entryID)
        for lease in hiddenEndpoints { lease.release() }
        hiddenEndpoints.removeAll()
        progressView.removeFromSuperview()
        if !fadeIfAligned(cancelled: cancelled) { removeCanvas() }
        nativeTransition = nil
        let completion = completion
        self.completion = nil
        completion?(cancelled)
    }

    deinit {
        performPresentationCleanup { [nativeTransition, entryID, progress, hiddenEndpoints, progressView, layer] in
            nativeTransition?.removeSampleObserver(id: entryID)
            progress.finish()
            for lease in hiddenEndpoints { lease.release() }
            progressView.removeFromSuperview()
            layer?.remove(id: entryID)
        }
    }
}

@available(iOS 16.0, *)
private struct SharedElementTransitionRoot: View {
    let content: AnyView
    let environment: EnvironmentValues
    let frame: CGRect
    let path: SharedElementFlightGeometry.Path
    let originalSize: CGSize?
    let contentAnimation: Animation?
    let geometryAnimation: Animation?
    let revision: Int

    var body: some View {
        Group {
            if #available(iOS 17.0, *) {
                content
                    .environment(\.self, environment)
                    .transition(.identity)
                    .animation(contentAnimation, value: revision)
                    .modifier(SharedElementAnimatedPlacement(
                        path: path, originalSize: originalSize, fraction: revision == 0 ? 0 : 1))
                    #if os(visionOS)
                    .environment(\.portalFlightDepth, environment.portalFlightDepth)
                    #endif
                    .animation(geometryAnimation, value: revision)
            } else {
                content
                    .environment(\.self, environment)
                    .transition(.identity)
                    .modifier(SharedElementPlacement(frame: frame, originalSize: originalSize))
            }
        }
        .ignoresSafeArea()
    }
}

@available(iOS 17.0, *)
private struct SharedElementAnimatedPlacement: AnimatableModifier {
    let path: SharedElementFlightGeometry.Path
    let originalSize: CGSize?
    #if os(visionOS)
    @Environment(\.portalFlightDepth) private var depth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif
    nonisolated var fraction: Double

    nonisolated var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func body(content: Content) -> some View {
        content.modifier(SharedElementPlacement(frame: path.frame(at: fraction), originalSize: originalSize))
            #if os(visionOS)
            .offset(z: depth.offset(at: fraction, reduceMotion: reduceMotion))
            #endif
    }
}

@available(iOS 16.0, *)
private struct SharedElementPlacement: ViewModifier {
    let frame: CGRect
    let originalSize: CGSize?

    func body(content: Content) -> some View {
        Group {
            if let originalSize {
                content
                    .frame(width: originalSize.width, height: originalSize.height)
                    .scaleEffect(x: frame.width / max(1, originalSize.width),
                                 y: frame.height / max(1, originalSize.height))
            } else {
                content.frame(width: max(1, frame.width), height: max(1, frame.height))
            }
        }
        .position(x: frame.midX, y: frame.midY)
    }
}

/// CustomAnimation may be evaluated away from the main actor. UIKit writes the
/// playhead on the main actor; the animation reads a synchronized value.
private final class SharedElementProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0.0
    private var finished = false

    func update(_ value: Double) {
        lock.lock()
        self.value = value
        lock.unlock()
    }

    func finish() {
        lock.lock()
        finished = true
        lock.unlock()
    }

    func sample() -> Double? {
        lock.lock()
        defer { lock.unlock() }
        return finished ? nil : value
    }
}

@available(iOS 17.0, *)
private struct SharedElementProgressAnimation: CustomAnimation {
    let progress: SharedElementProgress
    let clampsProgress: Bool

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard let fraction = progress.sample() else { return nil }
        var result = value
        result.scale(by: clampsProgress ? SharedElementFlightGeometry.contentProgress(fraction) : fraction)
        return result
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.progress === rhs.progress && lhs.clampsProgress == rhs.clampsProgress
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(progress))
        hasher.combine(clampsProgress)
    }
}
#endif
