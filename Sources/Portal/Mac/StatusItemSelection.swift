#if os(macOS)
import AppKit

/// An optional, progress-driven highlight for an action-based status item.
/// Keep this object alive alongside the item. Menus and Command-drag use AppKit.
@available(macOS 15, *)
@MainActor public final class StatusItemSelection: NSObject {
    private let item: NSStatusItem
    private let slot = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
    private let slotButton = SlotButton()
    private let indicator = NSImageView()
    private let glyph = StatusGlyphContainer()
    private let selection = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    private let capsule = NSView()
    private weak var observedWindow: NSWindow?
    private var localFlags: Any?
    private var globalFlags: Any?
    private var fallback: NSImage?
    private var placeholder: NSImage?
    private var contentOnly = false
    private var syncing = false
    private var lastFrame: CGRect?

    /// Called after the item moves or changes displays. Use this to reposition your panel.
    public var onMove: (() -> Void)?
    /// Values outside 0...1 are clamped. Zero removes the highlight.
    public var progress: CGFloat = 0 { didSet { updateSelection() } }
    public var frame: CGRect? { slot.isVisible ? slot.frame : nil }
    public var isVisible: Bool { selection.isVisible }
    public var opacity: CGFloat { selection.alphaValue }

    /// The selectable area includes AppKit's padding. Keep the hit target inside
    /// the slot even when the click-through highlight extends a little beyond it.
    struct Layout {
        let slot: CGRect
        let highlight: CGRect

        init?(button: CGRect, window: CGRect, screen: CGRect, thickness: CGFloat, scale: CGFloat) {
            guard PresentationGeometry.isUsable(button), PresentationGeometry.isUsable(window),
                  screen.contains(window), window.intersects(button), thickness.isFinite, thickness > 0,
                  scale.isFinite, scale > 0 else { return nil }
            // An expanded interface session can temporarily replace the small
            // status window with a much larger one. Never cover that window.
            guard window.width <= button.width + thickness, window.height <= max(button.height, thickness) * 2 else {
                return nil
            }
            slot = window
            let height = min(window.height, thickness + 2)
            let width = min(screen.width, window.width + 4)
            func pixel(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
            let x = min(max(screen.minX, window.midX - width / 2), screen.maxX - width)
            let y = window.midY - height / 2
            highlight = CGRect(x: pixel(x), y: pixel(y), width: pixel(width), height: pixel(height))
        }
    }

    public init(item: NSStatusItem) {
        self.item = item
        super.init()
        for window in [selection, slot] {
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.animationBehavior = .none
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            window.setAccessibilityElement(false)
        }
        selection.ignoresMouseEvents = true
        capsule.wantsLayer = true
        selection.contentView = NSView()
        selection.contentView?.addSubview(capsule)
        slot.hidesOnDeactivate = false
        slot.isMovable = false
        // A fully clear window passes clicks through to the native pressed state.
        slot.backgroundColor = NSColor.white.withAlphaComponent(0.004)
        slotButton.onPress = { [weak item] in
            guard let item, item.menu == nil, let button = item.button,
                  button.isEnabled, let action = button.action else { return }
            NSApp.sendAction(action, to: button.target, from: button)
        }
        slotButton.setAccessibilityElement(false)
        slot.contentView = slotButton
        // Only the native button is mirrored onto other menu bars.
        indicator.frame = slotButton.bounds
        indicator.autoresizingMask = [.width, .height]
        indicator.imageScaling = .scaleNone
        indicator.setAccessibilityElement(false)
        slotButton.addSubview(indicator)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(sync), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(sync), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(sync), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        localFlags = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.sync()
            return event
        }
        globalFlags = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] _ in self?.sync() }
        sync()
    }

    isolated deinit {
        if let localFlags { NSEvent.removeMonitor(localFlags) }
        if let globalFlags { NSEvent.removeMonitor(globalFlags) }
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        slot.orderOut(nil)
        selection.orderOut(nil)
        glyph.removeFromSuperview()
        if let fallback, item.button?.image === placeholder { item.button?.image = fallback }
    }

    /// Install a noninteractive custom glyph. The original status button owns accessibility and activation.
    public func installContent(_ view: NSView) {
        // AppKit mirrors the status button on inactive displays. A separate
        // window, including our press target, exists on just one display.
        guard let button = item.button else { return }
        glyph.subviews.forEach { $0.removeFromSuperview() }
        glyph.frame = button.bounds
        glyph.autoresizingMask = [.width, .height]
        glyph.setAccessibilityElement(false)
        view.frame = glyph.bounds
        view.autoresizingMask = [.width, .height]
        glyph.addSubview(view)
        button.addSubview(glyph)
        applyImage()
    }

    /// Overlay a selection indicator only on the display hosting the slot.
    /// Pass nil when the artwork returns to the button.
    public func setIndicatorImage(_ image: NSImage?) {
        let changedPresence = (indicator.image == nil) != (image == nil)
        indicator.image = image
        if changedPresence { applyImage() }
    }

    /// Exclude presses on this item from your panel's outside-click handling.
    public func contains(_ event: NSEvent) -> Bool {
        guard let window = event.window else { return false }
        return window === slot || window === item.button?.window
    }

    /// With contentOnly, keep the real image for native fallback and reserve its space
    /// while the hosted content supplies the visible glyph.
    public func setImage(_ image: NSImage, contentOnly: Bool = false) {
        self.contentOnly = contentOnly
        fallback = image
        if placeholder?.size != image.size {
            placeholder = NSImage(size: image.size, flipped: false) { _ in true }
        }
        applyImage()
    }

    private func applyImage() {
        guard let button = item.button else { return }
        let hosted = slot.isVisible && glyph.superview === button
        glyph.isHidden = !hosted
        guard let fallback else { updateCapsule(coverImage: false); return }
        // The live source leaves every copy of the button during a handoff.
        // Keep its static image underneath the local selection for other displays.
        let mirrored = indicator.image != nil && NSScreen.screensHaveSeparateSpaces && NSScreen.screens.count > 1
        let image = hosted && contentOnly && !mirrored ? placeholder : fallback
        if button.image !== image { button.image = image }
        updateCapsule(coverImage: mirrored && hosted && contentOnly)
    }

    private func updateCapsule(coverImage: Bool) {
        let dark = slot.appearance?.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tint = dark ? NSColor.white : NSColor.black
        indicator.contentTintColor = tint
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let amount: CGFloat = contrast ? 0.3 : 0.15
        if coverImage {
            // An opaque background keeps the mirrored artwork out of the chevron.
            let base = NSColor(white: dark ? 0.16 : 0.98, alpha: 1)
            capsule.layer?.backgroundColor = base.blended(withFraction: amount, of: tint)?.cgColor
        } else {
            capsule.layer?.backgroundColor = tint.withAlphaComponent(amount).cgColor
        }
    }

    private func observe(_ window: NSWindow?) {
        guard observedWindow !== window else { return }
        let center = NotificationCenter.default
        if let old = observedWindow { center.removeObserver(self, name: nil, object: old) }
        observedWindow = window
        guard let window else { return }
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification,
                     NSWindow.didChangeScreenNotification, NSWindow.didChangeBackingPropertiesNotification,
                     NSWindow.didChangeOcclusionStateNotification] {
            center.addObserver(self, selector: #selector(sync), name: name, object: window)
        }
    }

    /// Refresh after changing the status item's menu, action, or visibility.
    @objc public func sync() {
        guard !syncing else { return }
        syncing = true
        defer { syncing = false }
        observe(item.button?.window)
        guard item.isVisible, item.menu == nil, let button = item.button, button.isEnabled,
              button.action != nil, !button.isHiddenOrHasHiddenAncestor,
              let window = button.window, let screen = window.screen,
              window.isVisible, window.occlusionState.contains(.visible),
              screen.visibleFrame.maxY < screen.frame.maxY || NSMenu.menuBarVisible(),
              !NSEvent.modifierFlags.contains(.command),
              let layout = Layout(button: button.screenRect, window: window.frame, screen: screen.frame,
                                  thickness: NSStatusBar.system.thickness, scale: window.backingScaleFactor) else {
            if slot.isVisible { slot.orderOut(nil) }
            lastFrame = nil
            applyImage()
            updateSelection()
            return
        }
        slotButton.toolTip = button.toolTip
        slot.appearance = button.effectiveAppearance
        glyph.appearance = button.effectiveAppearance
        selection.appearance = button.effectiveAppearance
        selection.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
        slot.level = NSWindow.Level(rawValue: window.level.rawValue + 2)
        if slot.frame != layout.slot { slot.setFrame(layout.slot, display: false) }
        // Round the window outward, retaining fractional points for the capsule.
        let canvas = layout.highlight.integral
        if selection.frame != canvas { selection.setFrame(canvas, display: false) }
        capsule.frame = layout.highlight.offsetBy(dx: -canvas.minX, dy: -canvas.minY)
        capsule.layer?.cornerRadius = min(capsule.bounds.width, capsule.bounds.height) / 2
        if !slot.isVisible { slot.orderFrontRegardless() }
        applyImage()
        updateSelection()
        if lastFrame != layout.slot {
            lastFrame = layout.slot
            onMove?()
        }
    }

    private func updateSelection() {
        selection.alphaValue = slot.isVisible && progress.isFinite ? min(1, max(0, progress)) : 0
        if selection.alphaValue == 0 {
            if selection.isVisible { selection.orderOut(nil) }
        } else if !selection.isVisible {
            selection.orderFrontRegardless()
        }
    }
}

@available(macOS 15, *)
private final class StatusGlyphContainer: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@available(macOS 15, *)
private final class SlotButton: NSView {
    var onPress: () -> Void = {}
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onPress() }
    override func rightMouseDown(with event: NSEvent) { onPress() }
}
#endif
