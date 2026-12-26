#if os(macOS)
import AppKit
import SwiftUI

// A child panel lets a control cross the window edge without taking over
// the screen or changing the source window's size or level.
@available(macOS 15, *)
package final class LiftPanel: NSPanel {
    package override var canBecomeKey: Bool { true }
    package override var canBecomeMain: Bool { false }

    init(source: NSRect) {
        super.init(contentRect: source, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        collectionBehavior = [.fullScreenAuxiliary, .transient]
        hidesOnDeactivate = true
    }
}

@available(macOS 15, *)
extension NSView {
    var screenRect: CGRect {
        window?.convertToScreen(convert(bounds, to: nil)) ?? .zero
    }

    package func localRect(_ screenRect: CGRect) -> CGRect {
        guard let window else { return .zero }
        return convert(window.convertFromScreen(screenRect), from: nil)
    }
}

/// Screen-space endpoints for both a lifted host and a separately drawn element.
/// Round only the enclosing window. Rounding the moving frame causes jitter.
@available(macOS 15, *)
struct LiftPath {
    let source: CGRect
    let destination: CGRect

    func bounds(padding: CGFloat) -> CGRect {
        source.union(destination).insetBy(dx: -padding, dy: -padding).integral
    }

    func frame(at progress: CGFloat) -> CGRect {
        PresentationGeometry.interpolate(from: source, to: destination, progress: progress)
    }
}

/// One presentation per source. Its owner chooses how to drive time and how
/// the content changes appearance. Only a completed return releases the layer.
@available(macOS 15, *)
@MainActor final class LiftPresentation {
    private(set) var lifetime = PresentationLifetime()
    private(set) var panel: LiftPanel?
    private(set) var surface: NSView?

    enum Container {
        case window(NSView)
        case screen(parent: NSWindow?)
    }

    func mount(_ view: NSView, in container: Container, source: CGRect) {
        precondition(surface == nil)
        surface = view
        switch container {
        case .window(let parent):
            parent.addSubview(view, positioned: .above, relativeTo: nil)
        case .screen(let parent):
            let panel = LiftPanel(source: source)
            self.panel = panel
            panel.contentView = view
            if let parent {
                panel.alphaValue = parent.alphaValue
                parent.addChildWindow(panel, ordered: .above)
            }
        }
    }

    var isPresented: Bool { lifetime.phase == .presenting || lifetime.phase == .presented }

    isolated deinit { detach() }

    func place(size: CGSize, source: CGRect, limits: CGRect,
               anchor: CGPoint = CGPoint(x: 0.5, y: 0.5), offset: CGSize = .zero) -> LiftPath {
        let context = PresentationPlacementPlan.Context(source: source, bounds: limits, obstacles: [],
                                                        anchor: anchor, offset: offset)
        let frame = PresentationPlacementPlan(contentSize: size, context: context).frame
        return LiftPath(source: source, destination: frame)
    }

    func setFrame(_ frame: CGRect, preserving host: NSView? = nil) {
        guard let panel, panel.frame != frame else { return }
        let current = host?.screenRect
        panel.setFrame(frame, display: false)
        if let current, let surface { host?.frame = surface.localRect(current) }
    }

    func transition(_ opening: Bool, animation: Animation?, changes: () -> Void, completion: (() -> Void)?) {
        let generation = lifetime.setPresented(opening)
        let finish = { [weak self] in
            guard let self, lifetime.complete(generation: generation) else { return }
            completion?()
        }
        if let animation {
            NSAnimationContext.animate(animation, changes: changes) { finish() }
        } else {
            changes()
            finish()
        }
    }

    func detach() {
        lifetime.reset()
        if let panel {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
            panel.contentView = nil
            self.panel = nil
        } else {
            surface?.removeFromSuperview()
        }
        surface = nil
    }
}
#endif
