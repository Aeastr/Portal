#if canImport(UIKit)
import SwiftUI
import UIKit

@available(iOS 16.0, *)
struct LiftRepresentable<Content: View>: UIViewRepresentable {
    @Binding var isPresented: Bool
    let content: Content
    let dismissal: LiftDismissal
    let placement: LiftPlacement
    let avoidance: LiftAvoidanceConfiguration

    func makeUIView(context: Context) -> LiftSourceView<Content> {
        LiftSourceView(controller: LiftController(
            content: HostedContentRoot(content: content, environment: context.environment)))
    }

    func updateUIView(_ view: LiftSourceView<Content>, context: Context) {
        let controller = view.controller
        var environment = context.environment
        environment.liftGeometry = controller.geometry
        #if os(visionOS)
        environment.portalLiftAnimation = context.transaction.disablesAnimations ? nil : context.transaction.animation
        #endif
        controller.configure(
            content: HostedContentRoot(content: content, environment: environment,
                                       transaction: context.transaction),
            isPresented: isPresented, binding: $isPresented,
            dismissal: dismissal, placement: placement, avoidance: avoidance, transaction: context.transaction
        )
        view.invalidateIntrinsicContentSize()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LiftSourceView<Content>, context: Context) -> CGSize? {
        uiView.controller.sizeThatFits(proposal)
    }

    static func dismantleUIView(_ view: LiftSourceView<Content>, coordinator: ()) {
        view.dismantle()
    }
}

@available(iOS 16.0, *)
@MainActor
final class LiftController<Content: View>: HostedContentController<HostedContentRoot<Content>> {
    var onInlineSizeChange: (() -> Void)?
    private weak var fadingSurface: PresentationLayer?
    private var fadingEntryID: UUID?
    private let entryID = UUID()
    private(set) lazy var geometry = LiftGeometry(source: anchor)
    private let displayLink = PresentationDisplayLink()
    // A nonrendering animation participant keeps size-only returns in the layer
    // until the supplied animation completes, even when the center never moves.
    private let completionClock = UIView(frame: .zero)
    private(set) var lifetime = PresentationLifetime()
    private weak var surface: PresentationLayer?
    private weak var presentationWindow: UIWindow?
    private var binding: Binding<Bool>?
    private var desiredPresentation = false
    private var dismissal: LiftDismissal = .outsideInteraction
    private var placement: LiftPlacement = .source()
    private var destination: PresentationPlacementPlan?
    private var presentationTransaction = Transaction()
    private var animationID = UUID()
    private var constrained = false
    private var motionProgress: CGFloat = 0
    private var targetFrame: CGRect = .null
    private var isUpdatingGeometry = false
    private var measurementProposal = CGSize.zero
    private var needsMeasurement = true
    private var isConfiguring = false
    private var lastDiagnosticFrame = 0.0
    private var isTransitioning: Bool { lifetime.phase == .presenting || lifetime.phase == .returning }

    override init(content: HostedContentRoot<Content>) {
        super.init(content: content)
        var environment = content.environment
        environment.liftGeometry = geometry
        hosting.rootView = HostedContentRoot(content: content.content, environment: environment,
                                             transaction: content.transaction)
        geometry.onProgress = { [weak self] progress in
            self?.motionProgress = progress
            self?.positionConstrainedHost()
        }
        onWindowChange = { [weak self] in self?.windowChanged() }
        onContentSizeChange = { [weak self] in
            guard let self else { return }
            if !self.isFloating { self.onInlineSizeChange?() }
            guard !self.isTransitioning else { return }
            self.needsMeasurement = true
        }
        onLayout = { [weak self] in
            guard let self, !self.isConfiguring else { return }
            if self.desiredPresentation, self.surface == nil {
                self.updatePresentation()
            } else {
                self.refreshGeometry()
            }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func configure(content: HostedContentRoot<Content>, isPresented: Bool, binding: Binding<Bool>,
                   dismissal: LiftDismissal, placement: LiftPlacement,
                   avoidance: LiftAvoidanceConfiguration = .init(),
                   transaction: Transaction) {
        constrained = content.environment.liftConstrainedToWindow == .always
        self.binding = binding
        self.dismissal = dismissal
        // A new placement can also change the content's final size, such as
        // pulling an opening toolbar strip out into a larger panel.
        let changed = desiredPresentation != isPresented || (isPresented && self.placement != placement)
        self.placement = placement
        geometry.avoidance = avoidance
        if changed || isTransitioning {
            recordDiagnostics("liftConfigure", ["requestedPresentation": isPresented, "changed": changed,
                                                "hasAnimation": transaction.animation != nil, "disablesAnimations": transaction.disablesAnimations])
        }
        if changed || !isTransitioning { needsMeasurement = true }
        if changed {
            presentationTransaction = transaction
            animationID = UUID()
        } else if !isTransitioning, transaction.animation != nil || transaction.disablesAnimations {
            animationID = UUID()
            presentationTransaction = transaction
        }
        desiredPresentation = isPresented
        isConfiguring = true

        // Freeze the old inline footprint before the expanded content is evaluated.
        if isPresented, !isFloating, !anchor.bounds.isEmpty {
            lastInlineSize = anchor.bounds.size
            isFloating = true
        }
        // Establish window coordinates with the still-collapsed content. Reparenting
        // inside the animated update otherwise treats the inline origin as a window
        // origin, and measuring the new content can commit its expanded layout first.
        if isPresented, surface == nil { attachToPresentationLayer() }
        // Ordinary value changes keep the same animation key. They must not replace
        // an in-flight expansion with a new, unanimated root transaction.
        let root = HostedContentRoot(content: content.content, environment: content.environment,
                                     transaction: transaction, animationID: animationID)
        update(content: root, transaction: transaction)
        if changed || isTransitioning { recordDiagnostics("liftContentUpdated") }
        isConfiguring = false
        if changed || (isPresented && surface == nil) {
            updatePresentation()
        } else if surface != nil {
            installEntry()
            refreshGeometry()
        }
    }

    private func windowChanged() {
        if let presentationWindow, anchor.window !== presentationWindow {
            // SwiftUI can briefly detach an anchor while moving it within its window.
            DispatchQueue.main.async { [weak self, weak presentationWindow] in
                guard let self, self.anchor.window !== presentationWindow else { return }
                self.detach(resetBinding: true)
            }
        } else if anchor.window != nil, desiredPresentation, surface == nil {
            updatePresentation()
        }
    }

    private func updatePresentation() {
        if desiredPresentation {
            guard anchor.window != nil, !anchor.bounds.isEmpty else { return }
            if surface == nil {
                attachToPresentationLayer()
            }
        } else if surface == nil {
            isFloating = false
            return
        }

        installEntry()
        refreshGeometry(force: true)
    }

    private func attachToPresentationLayer() {
        guard surface == nil, let window = anchor.window, !anchor.bounds.isEmpty else { return }
        if let fadingEntryID {
            fadingSurface?.remove(id: fadingEntryID)
            self.fadingEntryID = nil
        }
        recordDiagnostics("liftAttachBegin")
        UIView.performWithoutAnimation {
            hosting.view.layoutIfNeeded()
            recordDiagnostics("liftAttachInlineLayoutComplete")
            let layer = PresentationLayer.acquire(in: window)
            recordDiagnostics("liftAttachLayerAcquired")
            let origin = anchor.convert(anchor.bounds, to: layer)
            presentationWindow = window
            surface = layer
            completionClock.isUserInteractionEnabled = false
            completionClock.accessibilityElementsHidden = true
            completionClock.alpha = 0
            layer.addSubview(completionClock)
            lastInlineSize = anchor.bounds.size
            // Move directly between parents in the same window. Explicitly removing
            // the host first interrupts a touch already tracking inside its subtree.
            // Keep its controller containment with the inline owner for this lift.
            isFloating = true
            installEntry()
            recordDiagnostics("liftAttachHostInstalled")
            hosting.view.frame = origin
            hosting.view.layoutIfNeeded()
            targetFrame = origin
        }
        recordDiagnostics("liftAttachEnd")
        displayLink.start { [weak self] in
            self?.refreshGeometry()
            self?.recordDiagnosticFrame()
        }
    }

    private func installEntry() {
        surface?.install(.init(view: hosting.view, isInteractive: true, dismissal: dismissal,
                               dismiss: { [weak self] in self?.dismiss() },
                               isReturning: !desiredPresentation), id: entryID)
    }

    private func dismiss() {
        guard desiredPresentation else { return }
        recordDiagnostics("liftDismissRequested")
        withTransaction(presentationTransaction) { binding?.wrappedValue = false }
    }

    private func refreshGeometry(force: Bool = false) {
        guard !isUpdatingGeometry, !isConfiguring else { return }
        guard let surface, let window = presentationWindow, anchor.window === window else { return }
        isUpdatingGeometry = true
        defer { isUpdatingGeometry = false }

        let source = anchor.convert(anchor.bounds, to: surface)
        guard PresentationGeometry.isUsable(source) else { return }
        let frame: CGRect
        if desiredPresentation {
            let avoidance = geometry.avoidance
            let tabBars = avoidance.areas.contains(.tabBar)
                ? LiftTabBarGeometry.frames(in: surface, window: window) : []
            let limits = LiftAvoidanceResolver.measurement(avoidance, in: surface, window: window, source: source).bounds
            guard !limits.isEmpty, PresentationGeometry.isUsable(limits) else { return }
            let measure = force || destination == nil || measurementProposal != limits.size ||
                (needsMeasurement && !isTransitioning)
            let size: CGSize
            if measure {
                measurementProposal = limits.size
                recordDiagnostics("liftMeasureBegin", ["proposal": NSCoder.string(for: limits.size), "forced": force])
                size = hosting.sizeThatFits(in: limits.size)
                recordDiagnostics("liftMeasureEnd", ["measuredSize": NSCoder.string(for: size)])
                needsMeasurement = false
            } else { size = destination!.contentSize }
            let layout = LiftAvoidanceResolver.resolve(avoidance, in: surface, window: window,
                                                       source: source, contentSize: size, tabBars: tabBars)
            var context = PresentationPlacementPlan.Context(source: source, bounds: layout.bounds,
                                                            obstacles: layout.obstacles)
            switch placement {
            case let .source(anchor, offset):
                context.anchor = CGPoint(x: anchor.x, y: anchor.y)
                context.offset = offset
                context.preferredMovementAxis = layout.preferredMovementAxis
            case .centered:
                context.centered = true
            }
            if measure {
                destination = PresentationPlacementPlan(contentSize: size, context: context)
            } else {
                destination?.updateEnvironment(context)
            }
            frame = destination!.frame
            if measure || frame != targetFrame {
                recordDiagnostics("liftPlacementResolved", [
                    "tabBarFrames": tabBars.map { NSCoder.string(for: $0) },
                    "avoidanceBounds": NSCoder.string(for: layout.bounds),
                    "avoidanceObstacles": layout.obstacles.map { NSCoder.string(for: $0) },
                    "preferredMovementAxis": context.preferredMovementAxis.map { String(describing: $0) } ?? "none",
                    "destination": NSCoder.string(for: frame)
                ])
            }
        } else {
            frame = source
        }
        guard PresentationGeometry.isUsable(frame), force || frame != targetFrame else { return }
        targetFrame = frame
        // Keep the original center animation and its completion clock running.
        // Scroll movement belongs to the inline coordinate space, even mid-spring.
        if !desiredPresentation, lifetime.phase == .returning {
            if constrained {
                UIView.performWithoutAnimation { hosting.view.bounds.size = frame.size }
                positionConstrainedHost()
                return
            }
            UIView.performWithoutAnimation {
                let host = hosting.view!
                host.bounds.size = frame.size
                host.transform = CGAffineTransform(translationX: frame.midX - host.center.x,
                                                   y: frame.midY - host.center.y)
            }
            return
        }
        animateHost(to: frame)
    }

    private func positionConstrainedHost() {
        guard constrained, let surface, let destination, let window = presentationWindow,
              anchor.window === window else { return }
        let source = anchor.convert(anchor.bounds, to: surface)
        let progress = hosting.rootView.environment.accessibilityReduceMotion
            ? (desiredPresentation ? CGFloat(1) : 0) : motionProgress
        let center = LiftGeometry.transitionCenter(from: source, to: destination.frame,
                                                   progress: progress, in: surface.bounds)
        UIView.performWithoutAnimation {
            hosting.view.transform = .identity
            hosting.view.center = center
        }
    }

    private func animateHost(to frame: CGRect) {
        let generation = lifetime.setPresented(desiredPresentation)
        lastDiagnosticFrame = 0
        recordDiagnostics("liftAnimationStart", ["generation": generation,
                                                 "hasAnimation": presentationTransaction.animation != nil,
                                                 "disablesAnimations": presentationTransaction.disablesAnimations,
                                                 "reduceMotion": hosting.rootView.environment.accessibilityReduceMotion])
        let completion = { [weak self] in
            guard let self else { return }
            let accepted = self.lifetime.complete(generation: generation)
            self.recordDiagnostics("liftAnimationComplete", ["generation": generation, "accepted": accepted])
            guard accepted else { return }
            guard self.lifetime.phase == .inline else { return }
            self.detach(resetBinding: false)
        }
        // The hosting view is a viewport, not the visible content. SwiftUI owns
        // content-size interpolation. Animating these bounds as well gives its
        // subtree a second resizing coordinate system and mismatched clipping.
        UIView.performWithoutAnimation {
            hosting.view.bounds.size = frame.size
            positionConstrainedHost()
        }
        let changes = { [self] in
            if !constrained {
                hosting.view.transform = .identity
                hosting.view.center = CGPoint(x: frame.midX, y: frame.midY)
            }
            // Content deriving its geometry from the source must see the final
            // model position when laying out, including unanimated presentations.
            UIView.performWithoutAnimation { hosting.view.layoutIfNeeded() }
            completionClock.alpha = completionClock.alpha == 0 ? 1 : 0
            recordDiagnostics("liftAnimationApplied", ["generation": generation])
        }
        if let animation = presentationTransaction.animation, !presentationTransaction.disablesAnimations,
           !hosting.rootView.environment.accessibilityReduceMotion {
            PresentationAnimation.animate(animation, changes: changes, completion: completion)
        } else {
            UIView.performWithoutAnimation(changes)
            completion()
        }
    }

    private func returnSnapshot(opacity: Double, fadeID: UUID) -> UIView? {
        let environment = hosting.rootView.environment
        guard !desiredPresentation, !environment.accessibilityReduceMotion,
              presentationTransaction.animation != nil, !presentationTransaction.disablesAnimations,
              let surface, let window = presentationWindow,
              surface.window === window, let host = hosting.view, host.superview === surface else { return nil }
        let frame = host.layer.presentation()?.frame ?? host.frame
        guard PresentationGeometry.isUsable(frame), frame.intersects(surface.bounds),
              let snapshot = host.snapshotView(afterScreenUpdates: false) else { return nil }
        // The constrained host can settle away from a partially offscreen anchor.
        // Preserve its last visible frame above the toolbar as the surface detaches.
        snapshot.isUserInteractionEnabled = false
        snapshot.accessibilityElementsHidden = true
        snapshot.alpha = CGFloat(opacity)
        snapshot.frame = frame
        // Keep the overlay above the toolbar when the live host moves inline.
        // A separate entry lets a new lift start before this fade finishes.
        surface.install(.init(view: snapshot, isInteractive: false, dismissal: [],
                              dismiss: {}), id: fadeID)
        return snapshot
    }

    private func fadeInline(_ snapshot: UIView, on surface: PresentationLayer, id: UUID,
                            duration: TimeInterval, followAnchor: Bool) {
        // Removing a row can dismantle the source in the middle of a return.
        // Only track a surviving anchor. Otherwise finish at the last visible frame.
        let tracking = PresentationDisplayLink()
        if followAnchor, let window = snapshot.window, anchor.window === window {
            let origin = geometry.sourceFrame(in: window, presentation: true)?.origin
                ?? anchor.convert(anchor.bounds, to: window).origin
            let start = snapshot.frame
            tracking.start { [weak self, weak snapshot, weak tracking] in
                guard let self, let snapshot, let window = snapshot.window,
                      self.anchor.window === window else {
                    tracking?.stop()
                    return
                }
                guard let current = self.geometry.sourceFrame(in: window, presentation: true)?.origin else { return }
                snapshot.frame = start.offsetBy(dx: current.x - origin.x, dy: current.y - origin.y)
            }
        }
        fadingSurface = surface
        fadingEntryID = id
        // SwiftUI can disable implicit animations during dismantling.
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = snapshot.alpha
        animation.toValue = 0
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock {
            MainActor.assumeIsolated {
                tracking.stop()
                surface.remove(id: id)
            }
        }
        UIView.performWithoutAnimation { snapshot.alpha = 0 }
        snapshot.layer.add(animation, forKey: "liftFade")
        CATransaction.commit()
    }

    func detach(resetBinding: Bool) {
        let fade = hosting.rootView.environment.liftFade
        let fadeID = UUID()
        let snapshot = fade.flatMap { returnSnapshot(opacity: $0.opacity, fadeID: fadeID) }
        recordDiagnostics("liftDetach", ["resetBinding": resetBinding])
        displayLink.stop()
        completionClock.layer.removeAllAnimations()
        completionClock.removeFromSuperview()
        lifetime.reset()
        let oldSurface = surface
        surface = nil
        presentationWindow = nil
        motionProgress = 0
        targetFrame = .null
        destination = nil
        needsMeasurement = true
        // Move the live content before removing its presentation-layer entry.
        returnInline()
        onInlineSizeChange?()
        oldSurface?.remove(id: entryID)
        if let snapshot, let fade, let oldSurface {
            if desiredPresentation {
                oldSurface.remove(id: fadeID)
            } else {
                recordDiagnostics("liftFadeStart", ["duration": fade.duration, "opacity": fade.opacity,
                                                     "frame": NSCoder.string(for: snapshot.frame)])
                fadeInline(snapshot, on: oldSurface, id: fadeID,
                           duration: fade.duration, followAnchor: !resetBinding)
            }
        }
        if resetBinding, desiredPresentation {
            desiredPresentation = false
            let binding = binding
            DispatchQueue.main.async { binding?.wrappedValue = false }
        }
    }

    private func recordDiagnosticFrame() {
        guard PortalDiagnosticsRecorder.isRecording, isTransitioning else { return }
        let now = CACurrentMediaTime()
        guard now - lastDiagnosticFrame >= 1.0 / 60.0 else { return }
        let elapsed = lastDiagnosticFrame == 0 ? 0 : (now - lastDiagnosticFrame) * 1_000
        lastDiagnosticFrame = now
        recordDiagnostics("liftFrame", ["millisecondsSincePreviousFrame": elapsed,
                                        "clockOpacity": completionClock.layer.presentation().map { PortalDiagnosticsRecorder.number(Double($0.opacity)) } ?? NSNull(),
                                        "animationKeys": hosting.viewIfLoaded?.layer.animationKeys() ?? []])
    }

    private func recordDiagnostics(_ event: String, _ details: @autoclosure () -> [String: Any] = [:]) {
        guard PortalDiagnosticsRecorder.isRecording else { return }
        var fields = details()
        fields["lift"] = entryID.uuidString
        fields["phase"] = String(describing: lifetime.phase)
        fields["generation"] = fields["generation"] ?? lifetime.generation
        fields["desiredPresentation"] = desiredPresentation
        fields["animationID"] = animationID.uuidString
        fields["targetFrame"] = NSCoder.string(for: targetFrame)
        fields["host"] = PortalDiagnosticsRecorder.view(hosting.viewIfLoaded)
        fields["source"] = PortalDiagnosticsRecorder.view(anchor)
        PortalDiagnosticsRecorder.record(event, fields)
    }
}
#endif
