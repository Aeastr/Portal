import AppKit
import SwiftUI

private final class PlayerPanel: NSPanel {
    // The demo already clamps the card to the visible screen. Clamping the
    // entire panel would push the card down by the shadow's overlap.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The app owns the card and its spring. Portal handles the shared glyph.
@MainActor final class PanelPresentation: NSObject {
    // Leave room for the glass to draw its native shadow on all sides.
    private static let shadowInsets = EdgeInsets(top: 32, leading: 56, bottom: 72, trailing: 56)
    private(set) var cardFrame = CGRect.zero
    let window: NSPanel = PlayerPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                      backing: .buffered, defer: false)
    private let makeContent: @MainActor () -> NSView
    private(set) var isPresented = false
    private var link: CADisplayLink?
    private var lastFrame: TimeInterval?
    private var advance: ((TimeInterval) -> Bool)?
    private var completion: (() -> Void)?
    var isAnimating: Bool { link != nil }

    init<Card: View>(@ViewBuilder content: @escaping @MainActor () -> Card) {
        makeContent = {
            let host = NSHostingView(rootView: content().padding(Self.shadowInsets))
            host.sizingOptions = []
            return host
        }
        super.init()
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.fullScreenAuxiliary, .transient]
        window.isMovable = false
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.contentView = nil
    }

    func layout(_ card: CGRect) {
        cardFrame = card
        let insets = Self.shadowInsets
        let frame = CGRect(x: card.minX - insets.leading, y: card.minY - insets.bottom,
                           width: card.width + insets.leading + insets.trailing,
                           height: card.height + insets.top + insets.bottom)
        if window.frame != frame { window.setFrame(frame, display: false) }
    }

    func setPresented(_ presented: Bool, makeKey: Bool, advance: @escaping (TimeInterval) -> Bool,
                      completion: @escaping () -> Void) {
        isPresented = presented
        window.ignoresMouseEvents = !presented
        if presented && !window.isVisible {
            if window.contentView == nil {
                window.contentView = makeContent()
                window.contentView?.layoutSubtreeIfNeeded()
            }
            if makeKey { window.makeKeyAndOrderFront(nil) }
            else { window.orderFrontRegardless() }
        }
        self.advance = advance
        self.completion = completion
        guard link == nil else { return }
        lastFrame = nil
        let link = window.displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        let previous = lastFrame ?? link.timestamp
        let now = max(previous, link.targetTimestamp)
        lastFrame = now
        guard advance?(now - previous) == true else { return }
        if !isPresented {
            window.orderOut(nil)
            // Keep the panel and shared Scene, but retire its scaled field editor.
            // A reversed dismissal never reaches this point.
            window.contentView = nil
        }
        link.invalidate()
        self.link = nil
        advance = nil
        let callback = completion
        completion = nil
        callback?()
    }
}
