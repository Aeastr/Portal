#if os(macOS)
import AppKit
import SwiftUI

@available(macOS 15, *)
public enum LiftBoundary: String, CaseIterable {
    case window = "Window"
    case screen = "Screen"
}

@available(macOS 15, *)
struct LiftRepresentable<Content: View>: NSViewRepresentable {
    @Binding var isPresented: Bool
    let content: Content
    let boundary: LiftBoundary

    func makeNSView(context: Context) -> LiftSlot<Content> {
        LiftSlot(root: LiftRoot(content: content, environment: context.environment))
    }

    func updateNSView(_ slot: LiftSlot<Content>, context: Context) {
        slot.boundary = boundary
        var transaction = context.transaction
        if transaction.disablesAnimations || context.environment.accessibilityReduceMotion {
            transaction.animation = nil
        }
        slot.update(root: LiftRoot(content: content, environment: context.environment,
                                   animation: transaction.animation),
                    presented: $isPresented, transaction: transaction)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LiftSlot<Content>, context: Context) -> CGSize? {
        nsView.measure(proposal)
    }

    static func dismantleNSView(_ slot: LiftSlot<Content>, coordinator: ()) {
        slot.detach()
    }
}

@available(macOS 15, *)
struct LiftRoot<Content: View>: View {
    let content: Content
    let environment: EnvironmentValues
    var animation: Animation?
    var generation = 0

    var body: some View {
        content.environment(\.self, environment)
            .animation(animation, value: generation)
    }
}

@available(macOS 15, *)
package final class LiftSurface: NSView {
    package weak var source: NSView?
    package var isMeasuring = false
    package var selectionOffset: CGFloat = 0
    package weak var trackingView: NSView?
    package weak var inputView: NSView?
    package var removeBackdrop: (() -> Void)?
    package override var isFlipped: Bool { true }

    var onLayout: (() -> Void)?
    package override func layout() {
        super.layout()
        onLayout?()
    }

    package override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}

@available(macOS 15, *)
final class LiftSlot<Content: View>: NSView {
    let host: NSHostingController<LiftRoot<Content>>
    private let presentation = LiftPresentation()
    var surface: LiftSurface? { presentation.surface as? LiftSurface }
    var lifetime: PresentationLifetime { presentation.lifetime }
    var boundary = LiftBoundary.window
    private var panel: LiftPanel? { presentation.panel }
    private var inlineSize: CGSize?
    private var binding: Binding<Bool>?
    private var transaction = Transaction()
    private var monitor: Any?
    private var expandedSize = CGSize.zero

    override var isFlipped: Bool { true }

    init(root: LiftRoot<Content>) {
        host = NSHostingController(rootView: root)
        super.init(frame: .zero)
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.sceneBridgingOptions = []
        addSubview(host.view)
    }

    required init?(coder: NSCoder) { nil }

    func measure(_ proposal: ProposedViewSize) -> CGSize {
        if let inlineSize { return inlineSize }
        return host.sizeThatFits(in: proposal.replacingUnspecifiedDimensions(
            by: CGSize(width: 10000, height: 10000)))
    }

    override func layout() {
        super.layout()
        if surface == nil {
            host.view.frame = bounds
            if binding?.wrappedValue == true { presentIfReady() }
        } else {
            reposition()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let surface, window == nil || (panel?.parent ?? surface.window) !== window {
            detach()
        } else if window != nil {
            needsLayout = true
        }
    }

    func update(root: LiftRoot<Content>, presented: Binding<Bool>, transaction: Transaction) {
        binding = presented
        let opening = presented.wrappedValue
        let changed = opening != presentation.isPresented
        if changed {
            self.transaction = transaction
            if opening { attachIfReady() }
        }
        var root = root
        root.generation = lifetime.generation + (changed ? 1 : 0)
        withTransaction(transaction) { host.rootView = root }
        if changed {
            if opening { presentIfReady() } else { transition(opening: false) }
        } else if lifetime.phase == .presented {
            reposition(remeasure: true)
        }
        if surface == nil { invalidateIntrinsicContentSize() }
    }

    private func attachIfReady() {
        guard surface == nil, let container = window?.contentView, !bounds.isEmpty else { return }
        inlineSize = bounds.size
        let surface = LiftSurface(frame: container.bounds)
        surface.source = self
        surface.onLayout = { [weak self] in self?.reposition(remeasure: true) }
        surface.autoresizingMask = [.width, .height]
        if boundary == .screen, let window, window.screen != nil {
            presentation.mount(surface, in: .screen(parent: window), source: screenRect)
            for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification, NSWindow.didChangeScreenNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(parentChanged), name: name, object: window)
            }
        } else {
            presentation.mount(surface, in: .window(container), source: screenRect)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(closePresentation), name: NSApplication.didResignActiveNotification, object: nil)
        let source = surface.localRect(screenRect)
        surface.addSubview(host.view)
        host.view.frame = source
    }

    private func presentIfReady() {
        attachIfReady()
        guard surface != nil else { return }
        transition(opening: true)
    }

    @objc private func parentChanged() {
        reposition()
    }

    @objc private func closePresentation() {
        withTransaction(transaction) { binding?.wrappedValue = false }
    }

    // Resolve in screen coordinates. Convert both endpoints back into the
    // same flipped surface before animating, even across a child window.
    private func destination(remeasure: Bool) -> CGRect? {
        guard let surface, let window else { return nil }
        let source = screenRect
        let area: CGRect
        if panel != nil, let display = NSScreen.screens.first(where: {
            $0.frame.contains(CGPoint(x: source.midX, y: source.midY))
        }) ?? window.screen {
            area = display.visibleFrame
        } else {
            area = window.convertToScreen(window.contentLayoutRect)
        }
        // In a toolbar the control already has its own trailing margin.
        // Keep the day's centre aligned even when the strip ends at the edge.
        let toolbar = panel == nil && source.midY > area.maxY
        let limits = area.insetBy(dx: toolbar ? 0 : 12, dy: 12)
        guard !limits.isEmpty else { return nil }
        if remeasure {
            surface.isMeasuring = true
            expandedSize = host.sizeThatFits(in: limits.size)
            surface.isMeasuring = false
        }
        let path = presentation.place(size: expandedSize, source: source, limits: limits)
        let final = path.destination
        let offset = source.midX - final.midX
        if offset != surface.selectionOffset {
            surface.selectionOffset = offset
            surface.inputView?.needsLayout = true
        }
        presentation.setFrame(path.bounds(padding: 12), preserving: host.view)
        return surface.localRect(final)
    }

    private func reposition(remeasure: Bool = false) {
        guard lifetime.phase == .presented, let frame = destination(remeasure: remeasure) else { return }
        if host.view.frame != frame {
            host.view.frame = frame
            surface?.inputView?.needsLayout = true
        }
    }

    private func transition(opening: Bool) {
        guard let surface else { return }
        let source = surface.localRect(screenRect)
        let target = opening ? destination(remeasure: true) ?? source : source
        if opening { startMonitoring() } else { stopMonitoring() }
        presentation.transition(opening, animation: transaction.animation, changes: {
            self.host.view.frame = target
        }, completion: { [weak self] in
            if opening { self?.reposition() } else { self?.restoreInline() }
        })
    }

    private func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .otherMouseDown, .scrollWheel, .keyDown]
        ) { [weak self] event in
            self?.handle(event) == true ? nil : event
        }
    }

    // Returning content stops intercepting outside interactions immediately.
    func handle(_ event: NSEvent) -> Bool {
        guard let window, let sender = event.window, sender === window || sender === panel, let surface,
              presentation.isPresented else { return false }
        // AppKit delivers the rest of the opening press to its original
        // window. Continue tracking with the same control in the panel.
        if event.type == .leftMouseDragged || event.type == .leftMouseUp {
            guard panel != nil, sender === window, let view = surface.trackingView else { return false }
            if event.type == .leftMouseDragged { view.mouseDragged(with: event) } else { view.mouseUp(with: event) }
            return true
        }
        if event.type == .keyDown {
            guard event.keyCode == 53 else { return false }
        } else {
            let point = sender.convertPoint(toScreen: event.locationInWindow)
            if host.view.screenRect.contains(point) { return false }
            if event.type == .scrollWheel, screenRect.contains(point), let view = surface.inputView {
                view.scrollWheel(with: event)
                return true
            }
            if sender === window && !window.contentLayoutRect.contains(event.locationInWindow) {
                closePresentation()
                return false
            }
        }
        closePresentation()
        return event.type != .scrollWheel
    }

    private func stopMonitoring() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func restoreInline() {
        stopMonitoring()
        NotificationCenter.default.removeObserver(self)
        surface?.removeBackdrop?()
        let restoreKey = panel?.isKeyWindow == true
        if host.view.superview !== self { addSubview(host.view) }
        host.view.frame = bounds
        presentation.detach()
        if restoreKey && NSApp.isActive { window?.makeKey() }
        inlineSize = nil
        invalidateIntrinsicContentSize()
    }

    func detach() {
        let wasOpen = lifetime.occupiesPresentationLayer
        restoreInline()
        if wasOpen, let binding {
            DispatchQueue.main.async { binding.wrappedValue = false }
        }
        binding = nil
    }
}
#endif
