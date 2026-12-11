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
    private var avoidance = LiftAvoidanceConfiguration()
    private var destination: PresentationPlacementPlan?
    private var presentationTransaction = Transaction()
    private var animationID = UUID()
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
        self.binding = binding
        self.dismissal = dismissal
        self.placement = placement
        self.avoidance = avoidance
        let changed = desiredPresentation != isPresented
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
        surface?.install(.init(view: hosting.view, isInteractive: desiredPresentation,
                               dismissal: dismissal, dismiss: { [weak self] in self?.dismiss() }), id: entryID)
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
            let tabBars = avoidance.areas.contains(.tabBar)
                ? LiftTabBarGeometry.frames(in: surface, window: window) : []
            let initialLayout = LiftAvoidanceResolver.resolve(avoidance, in: surface, window: window,
                                                              source: source, contentSize: destination?.contentSize ?? source.size, tabBars: tabBars)
            let limits = initialLayout.bounds
            guard PresentationGeometry.isUsable(limits) else { return }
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
            UIView.performWithoutAnimation {
                let host = hosting.view!
                host.bounds.size = frame.size
                host.transform = CGAffineTransform(translationX: frame.midX - host.center.x,
                                                   y: frame.midY - host.center.y)
            }
            return
        }
        // Only a new target starts an animation. Sampled content sizes never enter
        // this path during a flight. Real window/source/obstruction changes may retarget.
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
            if self.lifetime.phase == .inline { self.detach(resetBinding: false) }
        }
        // The hosting view is a viewport, not the visible content. SwiftUI owns
        // content-size interpolation. Animating these bounds as well gives its
        // subtree a second resizing coordinate system and mismatched clipping.
        UIView.performWithoutAnimation {
            hosting.view.bounds.size = frame.size
        }
        let changes = { [self] in
            hosting.view.transform = .identity
            hosting.view.center = CGPoint(x: frame.midX, y: frame.midY)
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

    func detach(resetBinding: Bool) {
        recordDiagnostics("liftDetach", ["resetBinding": resetBinding])
        displayLink.stop()
        completionClock.layer.removeAllAnimations()
        completionClock.removeFromSuperview()
        lifetime.reset()
        let oldSurface = surface
        surface = nil
        presentationWindow = nil
        targetFrame = .null
        destination = nil
        needsMeasurement = true
        // Move the live content before removing its presentation-layer entry.
        returnInline()
        onInlineSizeChange?()
        oldSurface?.remove(id: entryID)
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
