#if os(macOS)
import AppKit
import SwiftUI

@available(macOS 15, *)
struct SharedElementRepresentable<Content: View>: NSViewRepresentable {
    let content: Content
    let key: SharedElementKey
    let role: SharedElementRole
    var hidesWhilePresented = false

    func makeNSView(context: Context) -> MacEndpoint {
        MacEndpoint(key: key, role: role, hides: hidesWhilePresented,
                    content: AnyView(content.environment(\.self, context.environment)))
    }

    func updateNSView(_ view: MacEndpoint, context: Context) {
        view.update(key: key, role: role, hides: hidesWhilePresented,
                    content: AnyView(content.environment(\.self, context.environment)))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MacEndpoint, context: Context) -> CGSize? {
        nsView.controller.sizeThatFits(in: CGSize(width: proposal.width ?? .greatestFiniteMagnitude,
                                                  height: proposal.height ?? .greatestFiniteMagnitude))
    }

    static func dismantleNSView(_ view: MacEndpoint, coordinator: ()) { ElementDriver.unregister(view) }
}

@available(macOS 15, *)
final class MacEndpoint: NSView, DrivenEndpoint {
    private(set) var key: SharedElementKey
    private(set) var role: SharedElementRole
    private(set) var hidesWhilePresented: Bool
    let controller: NSHostingController<AnyView>
    var host: NSView { controller.view }
    var windowID: ObjectIdentifier? { window.map(ObjectIdentifier.init) }

    init(key: SharedElementKey, role: SharedElementRole, hides: Bool, content: AnyView) {
        self.key = key
        self.role = role
        hidesWhilePresented = hides
        controller = NSHostingController(rootView: content)
        super.init(frame: .zero)
        controller.sizingOptions = []
        addSubview(host)
    }

    required init?(coder: NSCoder) { fatalError("MacEndpoint requires programmatic initialization") }

    func update(key: SharedElementKey, role: SharedElementRole, hides: Bool, content: AnyView) {
        if self.key != key || self.role != role { ElementDriver.unregister(self) }
        self.key = key
        self.role = role
        hidesWhilePresented = hides
        controller.rootView = content
        if window != nil { ElementDriver.register(self) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { ElementDriver.unregister(self) } else { ElementDriver.register(self) }
    }

    override func layout() {
        super.layout()
        if host.superview === self { host.frame = bounds }
        ElementDriver.refresh(key)
    }

    func endpointFrame(screen: Bool) -> CGRect { screen ? screenRect : convert(bounds, to: nil) }
    fileprivate var awaitingDisplay: CADisplayLink?

    // A newly ordered window may reach the compositor one refresh later than
    // an existing status window. Keep the source until the first display tick.
    func retainUntilDisplay(of window: NSWindow) {
        guard !host.isHidden, awaitingDisplay == nil else { return }
        let link = window.displayLink(target: self, selector: #selector(committed))
        awaitingDisplay = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func committed() {
        awaitingDisplay?.invalidate()
        awaitingDisplay = nil
        host.isHidden = true
        ElementDriver.refresh(key)
    }

    func setTransitionHidden(_ hidden: Bool) {
        if !hidden {
            awaitingDisplay?.invalidate()
            awaitingDisplay = nil
        }
        if awaitingDisplay == nil { host.isHidden = hidden }
    }

    func makeFlight(from source: any DrivenEndpoint, screen: Bool) -> (any DrivenFlight)? {
        guard let source = source as? MacEndpoint, let start = source.window, let end = window,
              let root = end.contentView else { return nil }
        let flight = MacFlight(destination: self, root: root, source: source, sourceWindow: start, screen: screen)
        if let window = flight.overlay { source.retainUntilDisplay(of: window) }
        return flight
    }
}

@available(macOS 15, *)
private final class FlightSurface: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@available(macOS 15, *)
@MainActor private final class MacFlight: DrivenFlight {
    private weak var source: MacEndpoint?
    private weak var destination: MacEndpoint?
    private let surface = FlightSurface()
    private let container = NSView()
    private(set) var overlay: NSWindow?

    init(destination: MacEndpoint, root: NSView, source: MacEndpoint, sourceWindow: NSWindow, screen: Bool) {
        self.source = source
        self.destination = destination
        if screen, let end = root.window {
            let bounds = sourceWindow.frame.union(end.frame).integral
            let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.collectionBehavior = end.collectionBehavior
            window.animationBehavior = .none
            window.level = NSWindow.Level(rawValue: max(sourceWindow.level.rawValue, end.level.rawValue) + 1)
            window.contentView = surface
            overlay = window
        } else {
            surface.frame = root.frame
            surface.autoresizingMask = [.width, .height]
            root.superview?.addSubview(surface, positioned: .above, relativeTo: root)
        }
        surface.addSubview(container)
        // Keep the destination's SwiftUI identity and layout size throughout.
        container.addSubview(destination.host)
        destination.host.frame = destination.bounds
        destination.host.isHidden = false
    }

    func move(to frame: CGRect) {
        guard let destination else { return }
        // Draw the first frame directly over the still-visible source. A
        // hidden overlay can defer its first render until after the handoff.
        let target = source?.awaitingDisplay == nil ? frame : source?.screenRect ?? frame
        let local = overlay?.convertFromScreen(target) ?? target
        container.frame = surface.convert(local, from: nil)
        container.bounds = destination.bounds
        if let overlay, !overlay.isVisible {
            overlay.orderFrontRegardless()
            surface.layoutSubtreeIfNeeded()
            overlay.display()
        }
    }

    func remove() {
        if let destination, destination.host.superview === container {
            destination.addSubview(destination.host)
            destination.host.frame = destination.bounds
        }
        surface.removeFromSuperview()
        overlay?.orderOut(nil)
        overlay?.contentView = nil
    }
}
#endif
