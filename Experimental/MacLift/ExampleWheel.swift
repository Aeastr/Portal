import Portal
import AppKit
import SwiftUI

enum WheelKind: String {
    case target = "Target", result = "Result", weight = "kg", date = "Date"

    var vertical: Bool { self == .weight }
    var pitch: CGFloat { self == .date ? 36 : (vertical ? 30 : 38) }
    var range: ClosedRange<Int> { self == .date ? -36500...36500 : 0...100 }

    static func dateAt(_ offset: Int) -> Date {
        let calendar = Calendar.current
        return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: .now)) ?? .now
    }

    func size(_ expanded: Bool) -> CGSize {
        if self == .date {
            return expanded ? CGSize(width: 246, height: 52) : CGSize(width: 36, height: 36)
        }
        if !expanded { return CGSize(width: 42, height: 32) }
        return CGSize(width: vertical ? 50 : 234, height: (vertical ? 234 : 50) + 23)
    }

    func geometry(_ progress: CGFloat) -> ExampleWheelGeometry {
        let text = rawValue as NSString
        func width(_ weight: NSFont.Weight) -> CGFloat {
            ceil(text.size(withAttributes: [.font: NSFont.systemFont(ofSize: 15, weight: weight)]).width)
        }
        return ExampleWheelGeometry(vertical: vertical, progress: progress, compact: true,
                                    startWidth: width(.medium), endWidth: width(.semibold), height: 18)
    }

    func progress(in size: CGSize) -> CGFloat {
        let start = self.size(false), end = self.size(true)
        let fraction = vertical ? (size.height - start.height) / (end.height - start.height)
                                : (size.width - start.width) / (end.width - start.width)
        return max(0, min(1, fraction))
    }

    func capsule(in bounds: CGRect) -> CGRect {
        if self == .date { return bounds }
        // Fit the shared wheel into the smaller desktop footprint.
        let top = 23 * progress(in: bounds.size)
        return CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
    }
}

struct ExampleWheel: NSViewRepresentable {
    let list: WheelList
    let kind: WheelKind
    @Binding var value: Int
    @Binding var expanded: Bool

    func makeNSView(context: Context) -> WheelView { WheelView(kind: kind, list: list) }

    func updateNSView(_ view: WheelView, context: Context) {
        view.setValue = { value = $0 }
        view.setOpen = { expanded = $0 }
        view.configure(value: value, open: expanded)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WheelView, context: Context) -> CGSize? {
        // Measurement asks for the final footprint. During the actual layout
        // follow each intermediate host proposal, including on the way back.
        if let surface = nsView.enclosingSurface, !surface.isMeasuring,
           let width = proposal.width, let height = proposal.height,
           width.isFinite, height.isFinite, width > 0, height > 0 {
            return CGSize(width: width, height: height)
        }
        return kind.size(expanded)
    }

    static func dismantleNSView(_ view: WheelView, coordinator: ()) { view.cancel() }
}

// The input view, selection and drag origin survive the move to the surface.
// Use screen coordinates so tracking can continue across a window boundary.
final class WheelView: NSView, NSTextFieldDelegate {
    let kind: WheelKind
    var setOpen: (Bool) -> Void = { _ in }
    var setValue: (Int) -> Void = { _ in }
    private(set) var open = false
    private(set) var value = 0
    private var position: CGFloat = 0
    private weak var backdrop: WheelBackdrop?
    let list: WheelList
    var backdropOpacity: CGFloat { backdrop?.maskAmount ?? 0 }
    private var press: (point: NSPoint, position: CGFloat, tapped: Int?, moved: Bool)?
    private var pending: Task<Void, Never>?
    private var openingPoint: CGPoint?
    private var editor: NSTextField?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(kind: WheelKind, list: WheelList) {
        self.kind = kind
        self.list = list
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
        setAccessibilityLabel(kind.rawValue)
    }

    required init?(coder: NSCoder) { nil }

    func configure(value: Int, open: Bool) {
        if self.open && !open { cancel() }
        self.open = open
        if self.value != value || !open { position = CGFloat(value) }
        self.value = value
        needsDisplay = true
    }

    func cancel() {
        pending?.cancel()
        pending = nil
        press = nil
        openingPoint = nil
        editor?.delegate = nil
        editor?.removeFromSuperview()
        editor = nil
    }

    var progress: CGFloat { kind.progress(in: bounds.size) }
    private var capsule: CGRect { kind.capsule(in: bounds) }

    var enclosingSurface: LiftSurface? {
        var parent = superview
        while let view = parent {
            if let surface = view as? LiftSurface { return surface }
            parent = view.superview
        }
        return nil
    }

    var focus: CGPoint {
        let center = CGPoint(x: capsule.midX, y: capsule.midY)
        guard kind == .date, let surface = enclosingSurface else { return center }
        // Use one fixed endpoint and the same progress as the expanding
        // capsule. Never sample a partially updated toolbar hierarchy.
        let scale = kind.size(true).width / ExampleDateWheelGeometry.measuredSize(
            expanded: true, vertical: false).width
        let geometry = ExampleDateWheelGeometry(vertical: false, progress: progress,
                                                 selectionOffset: surface.selectionOffset / scale)
        let offset = (geometry.selectionCenter.x - geometry.size.width / 2) * geometry.scale * scale
        return CGPoint(x: center.x + offset, y: center.y)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        if let editor, hit.isDescendant(of: editor) { return hit }
        return self
    }

    private var usesGlass: Bool {
        if #available(macOS 26, *) { return kind == .date }
        return false
    }

    private let dropShadow = CALayer()

    private func updateShadow(on surface: NSView, rect: CGRect, progress: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if dropShadow.superlayer !== surface.layer || surface.layer == nil {
            surface.wantsLayer = true
            dropShadow.shadowColor = NSColor.black.cgColor
            dropShadow.shadowRadius = 4
            dropShadow.shadowOffset = CGSize(width: 0, height: 1.5)
            surface.layer?.insertSublayer(dropShadow, at: 0)
        }
        let radius = min(rect.width, rect.height) / 2
        dropShadow.frame = surface.bounds
        dropShadow.shadowPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        dropShadow.shadowOpacity = Float(progress) * 0.13
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        needsDisplay = true
        editor?.frame = editorFrame
        guard let surface = enclosingSurface, let container = surface.source?.window?.contentView,
              let window else { return }
        surface.inputView = self
        if press != nil { surface.trackingView = self }
        // Only the list can be masked. The host lives above that list in
        // both modes, so its glyphs and edge never pass through the blur.
        let tint = backdrop ?? WheelBackdrop(kind: kind, list: list)
        if tint.superview !== container {
            if surface.superview === container {
                container.addSubview(tint, positioned: .below, relativeTo: surface)
            } else {
                container.addSubview(tint)
            }
            backdrop = tint
            surface.removeBackdrop = { [weak tint] in tint?.detach() }
        }
        let frame = container.localRect(window.convertToScreen(convert(bounds, to: nil)))
        tint.update(frame: frame, progress: progress)
        if kind == .date && !usesGlass { updateShadow(on: surface, rect: surface.convert(capsule, from: self), progress: progress) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !bounds.isEmpty else { return }
        if kind != .date { drawNumbers(); return }
        let p = progress, box = capsule, center = focus
        let radius = min(box.width, box.height) / 2
        let outline = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        if !usesGlass {
            let fill = dark ? NSColor(srgbRed: 0.19, green: 0.19, blue: 0.19, alpha: 1) : NSColor.white
            fill.setFill()
            outline.fill()
            let line = 1 / (window?.backingScaleFactor ?? 2)
            let edge = NSBezierPath(roundedRect: box.insetBy(dx: line / 2, dy: line / 2),
                                    xRadius: radius - line / 2, yRadius: radius - line / 2)
            edge.lineWidth = line
            (dark ? NSColor.white : NSColor.black).withAlphaComponent(dark ? 0.24 : 0.15).setStroke()
            edge.stroke()
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        outline.addClip()
        let width = min(34, box.height - 6)
        let lens = CGRect(x: center.x - width / 2, y: center.y - width / 2, width: width, height: width)
        NSColor.controlAccentColor.withAlphaComponent(0.12 * p).setFill()
        NSBezierPath(ovalIn: lens).fill()
        for item in (value - 8)...(value + 8) where kind.range.contains(item) {
            let selected = item == value
            let point = CGPoint(x: center.x + (CGFloat(item) - position) * kind.pitch, y: center.y)
            let remaining = min(point.x - box.minX, box.maxX - point.x)
            guard remaining > -16 else { continue }
            let alpha = selected ? 1 : min(p, max(0, remaining / 23))
            let active: NSColor = p == 0 ? (dark ? .white : .black) : .controlAccentColor
            let color = selected ? active : NSColor.labelColor.withAlphaComponent(0.58 * alpha)
            let date = WheelKind.dateAt(item)
            drawText(date.formatted(.dateTime.weekday(.narrow)), at: CGPoint(x: point.x, y: point.y - 6 - p),
                     font: .systemFont(ofSize: 9 + p, weight: .medium), color: color)
            drawText(date.formatted(.dateTime.day()), at: CGPoint(x: point.x, y: point.y + 5 + p),
                     font: .monospacedDigitSystemFont(ofSize: 12 + p, weight: selected ? .bold : .regular), color: color)
        }
    }

    private var editorFrame: CGRect {
        CGRect(x: focus.x - 20, y: focus.y - 10, width: 40, height: 20)
    }

    private func drawNumbers() {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let p = progress, g = kind.geometry(p), center = focus
        let box = CGRect(x: -g.capsuleSize.width / 2, y: -g.capsuleSize.height / 2,
                         width: g.capsuleSize.width, height: g.capsuleSize.height)
        let scaleX = capsule.width / box.width
        let scaleY = capsule.height / box.height
        if p > 0 {
            let color: NSColor = p < 0.5 ? .secondaryLabelColor : .labelColor
            drawText(kind.rawValue, at: CGPoint(x: center.x + g.captionCenter.x * scaleX, y: center.y + g.captionCenter.y * scaleY),
                     font: .systemFont(ofSize: 11 * g.captionScale, weight: p < 0.5 ? .medium : .semibold),
                     color: color.withAlphaComponent(color.alphaComponent * p))
        }

        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: center.x, y: center.y)
        let local = box.applying(CGAffineTransform(scaleX: scaleX, y: scaleY))
        let radius = min(local.width, local.height) / 2
        NSBezierPath(roundedRect: local, xRadius: radius, yRadius: radius).addClip()
        let font = NSFont.monospacedDigitSystemFont(ofSize: 20, weight: .bold)
        let width = max(35, ceil((String(value) as NSString).size(withAttributes: [.font: font]).width) + 2)
        let lens = ExampleWheelGeometry.selection(in: box, numberWidth: width, vertical: kind.vertical, progress: p)
            .applying(CGAffineTransform(scaleX: scaleX, y: scaleY))
        let r = min(lens.width, lens.height) / 2
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        NSColor(srgbRed: 118/255, green: 118/255, blue: 128/255, alpha: dark ? 0.24 : 0.12).setFill()
        NSBezierPath(roundedRect: lens, xRadius: r, yRadius: r).fill()

        // Fade the strip alone so the material and the selection stay intact.
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        let pitch = kind.vertical ? 22 + (kind.pitch - 22) * p : kind.pitch
        for item in (value - 4)...(value + 4) where kind.range.contains(item) {
            let selected = item == value
            if selected && editor != nil || !selected && kind.vertical && p == 0 { continue }
            let distance = (CGFloat(item) - position) * pitch
            let point = kind.vertical ? CGPoint(x: 0, y: distance) : CGPoint(x: distance, y: 0)
            drawText(String(item), at: point, font: .monospacedDigitSystemFont(ofSize: 13 + 2 * p, weight: selected ? .bold : .regular),
                     color: selected ? .controlAccentColor : .secondaryLabelColor)
        }
        let fade = CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(),
                              colorComponents: [0, 0, 0, 1, 0, 1, 0, 0],
                              locations: [0, 0.07, 0.93, 1], count: 4)!
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(fade, start: local.origin, end: kind.vertical
                                   ? CGPoint(x: local.minX, y: local.maxY) : CGPoint(x: local.maxX, y: local.minY), options: [])
        context.endTransparencyLayer()
    }

    private func drawText(_ text: String, at center: CGPoint, font: NSFont, color: NSColor) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2),
                                withAttributes: attributes)
    }

    private func move(to proposed: CGFloat) {
        position = min(CGFloat(kind.range.upperBound), max(CGFloat(kind.range.lowerBound), proposed))
        let nearest = Int(position.rounded())
        if nearest != value {
            value = nearest
            setValue(nearest)
        }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        pending?.cancel()
        if editor != nil { finishEditing(); return }
        window?.makeFirstResponder(self)
        let screenPoint = event.window?.convertPoint(toScreen: event.locationInWindow) ?? .zero
        let point = convert(event.locationInWindow, from: nil)
        let delta = kind.vertical ? point.y - focus.y : point.x - focus.x
        let samePoint = openingPoint.map { hypot(screenPoint.x - $0.x, screenPoint.y - $0.y) < 12 } ?? false
        let tapped = open ? (samePoint ? value : Int((position + delta / kind.pitch).rounded())) : nil
        openingPoint = open ? nil : screenPoint
        press = (screenPoint, position, tapped, false)
        if !open { setOpen(true) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let initial = press else { return }
        guard let point = event.window?.convertPoint(toScreen: event.locationInWindow) else { return }
        let delta = kind.vertical ? point.y - initial.point.y : initial.point.x - point.x
        guard abs(delta) > 3 || initial.moved else { return }
        openingPoint = nil
        press?.moved = true
        move(to: initial.position + delta / kind.pitch)
    }

    override func mouseUp(with event: NSEvent) {
        guard let initial = press else { return }
        press = nil
        enclosingSurface?.trackingView = nil
        if initial.moved { settle(after: .zero); return }
        guard let tapped = initial.tapped else { return }
        if tapped != value {
            move(to: CGFloat(tapped))
            if kind == .date { settle(after: .zero) }
        } else if kind == .date { setOpen(false) }
        else { beginEditing() }
    }

    override func scrollWheel(with event: NSEvent) {
        guard editor == nil else { return }
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let delta = kind.vertical || abs(dy) > abs(dx) ? dy : dx
        guard delta != 0 else { return }
        if !open { setOpen(true) }
        let steps = event.hasPreciseScrollingDeltas ? delta / kind.pitch : (delta < 0 ? -1 : 1)
        move(to: position - steps)
        settle(after: .milliseconds(120))
    }

    private func settle(after delay: Duration) {
        pending?.cancel()
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            self.move(to: CGFloat(self.value))
            guard !NSWorkspace.shared.isVoiceOverEnabled else { return }
            try? await Task.sleep(for: .milliseconds(self.kind == .date ? 700 : 400))
            if !Task.isCancelled { self.setOpen(false) }
        }
    }

    private func beginEditing() {
        let field = NSTextField(string: String(value))
        field.isBordered = false
        field.drawsBackground = false
        field.alignment = .center
        field.font = .monospacedDigitSystemFont(ofSize: 14, weight: .bold)
        field.textColor = .controlAccentColor
        field.frame = editorFrame
        field.delegate = self
        editor = field
        addSubview(field)
        if window is LiftPanel { window?.makeKey() }
        field.selectText(nil)
        needsDisplay = true
    }

    func controlTextDidEndEditing(_ notification: Notification) { finishEditing() }

    private func finishEditing() {
        guard let field = editor else { return }
        editor = nil
        field.delegate = nil
        if let number = Int(field.stringValue) { move(to: CGFloat(number)) }
        field.removeFromSuperview()
        setOpen(false)
    }

    override func keyDown(with event: NSEvent) {
        pending?.cancel()
        switch event.keyCode {
        case 123, 126: move(to: position - 1)
        case 124, 125: move(to: position + 1)
        case 36, 49:
            if !open { setOpen(true) }
            else if kind == .date { setOpen(false) }
            else { beginEditing() }
        default: super.keyDown(with: event)
        }
    }

    override func accessibilityValue() -> Any? {
        kind == .date ? WheelKind.dateAt(value).formatted(date: .complete, time: .omitted) : String(value)
    }

    override func accessibilityPerformIncrement() -> Bool { move(to: position + 1); return true }
    override func accessibilityPerformDecrement() -> Bool { move(to: position - 1); return true }
}

// The soft mask is scoped to the scrollable content. Letting that content
// fade out reveals the actual background, including any colour or pattern.
@MainActor final class WheelList {
    weak var view: NSView?
}

struct MaskableList<Content: View>: NSViewRepresentable {
    let list: WheelList
    @ViewBuilder var content: () -> Content

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let host = NSHostingView(rootView: content())
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.sceneBridgingOptions = []
        host.wantsLayer = true
        list.view = host
        return host
    }

    func updateNSView(_ view: NSHostingView<Content>, context: Context) {
        view.rootView = content()
    }
}

private final class WheelBackdrop: NSVisualEffectView {
    private let list: WheelList
    private let cutout = CALayer()
    private var feather: CGImage?
    private let reach: CGFloat
    private let isDate: Bool
    private(set) var maskAmount: CGFloat = 0

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    init(kind: WheelKind, list: WheelList) {
        isDate = kind == .date
        let margin: CGFloat = kind == .date ? 52 : 64
        reach = margin
        self.list = list
        super.init(frame: .zero)
        material = .underWindowBackground
        blendingMode = .withinWindow
        state = .active
        alphaValue = 0
        let size = kind.size(true)
        let canvas = CGSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
        maskImage = NSImage(size: canvas, flipped: true) { _ in
            let top: CGFloat = kind == .date ? 0 : 23
            let box = CGRect(x: margin, y: margin + top, width: size.width, height: size.height - top)
            let title = CGRect(x: box.midX - 26, y: margin, width: 52, height: 16)
            for step in stride(from: Int(margin / 2), through: 0, by: -1) {
                let reach = CGFloat(step) * 2
                let radius = min(box.width, box.height) / 2 + reach
                let t = 1 - reach / margin
                let opacity = kind == .date ? 0.27 * pow(t, 1.5) : pow(t * t * (3 - 2 * t), 1.2)
                if kind != .date { NSGraphicsContext.current?.compositingOperation = .copy }
                NSColor.black.withAlphaComponent(opacity).setFill()
                NSBezierPath(roundedRect: box.insetBy(dx: -reach, dy: -reach),
                             xRadius: radius, yRadius: radius).fill()
                if kind != .date {
                    NSBezierPath(roundedRect: title.insetBy(dx: -reach, dy: -reach),
                                 xRadius: 8 + reach, yRadius: 8 + reach).fill()
                }
            }
            return true
        }
        feather = maskImage?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    func update(frame: CGRect, progress: CGFloat) {
        guard let container = superview, let view = list.view, let layer = view.layer, let feather else { return }
        let eased = progress * progress * (3 - 2 * progress)
        self.frame = frame.insetBy(dx: -reach * progress, dy: -reach * progress)
        // Numeric controls already have a thin material. Only fade the list behind them.
        alphaValue = isDate ? 0.28 * eased : 0
        maskAmount = isDate ? eased * 0.97 : progress * 0.95

        // Erase just the aperture from an otherwise opaque alpha mask.
        // The feather is low-frequency, so a small bitmap suffices even
        // on Retina displays. No screen capture or colour sampling.
        let bounds = view.bounds
        let scale = min(0.5, 512 / max(bounds.width, bounds.height, 1))
        let width = Int(ceil(bounds.width * scale))
        let height = Int(ceil(bounds.height * scale))
        guard width > 0, height > 0, let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        context.scaleBy(x: CGFloat(width) / bounds.width, y: CGFloat(height) / bounds.height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: bounds.size))
        let local = view.convert(self.frame, from: container)
        let rect = CGRect(x: local.minX - bounds.minX, y: bounds.maxY - local.maxY,
                          width: local.width, height: local.height)
        context.setBlendMode(.destinationOut)
        context.setAlpha(maskAmount)
        context.draw(feather, in: rect)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cutout.frame = layer.bounds
        cutout.contents = context.makeImage()
        if layer.mask !== cutout { layer.mask = cutout }
        CATransaction.commit()
    }

    func detach() {
        if let layer = list.view?.layer, layer.mask === cutout { layer.mask = nil }
        removeFromSuperview()
    }

    required init?(coder: NSCoder) { nil }
}
