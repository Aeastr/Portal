#if canImport(UIKit)
import Portal
import SwiftUI
import UIKit

/// One interpolated value drives the capsule, clipping, label spacing, and scale.
/// UIKit receives each sampled layout without starting additional layer animations.
@available(iOS 16.0, *)
struct ExampleWheel: View, Animatable {
    @Binding var value: Int
    @Binding var isExpanded: Bool
    let vertical: Bool
    let title: String?
    let compact: Bool
    nonisolated var progress: CGFloat

    init(_ title: String? = nil, value: Binding<Int>, isExpanded: Binding<Bool>,
         vertical: Bool, compact: Bool = false) {
        self.compact = compact
        self.title = title
        _value = value
        _isExpanded = isExpanded
        self.vertical = vertical
        progress = isExpanded.wrappedValue ? 1 : 0
    }

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        WheelRepresentable(value: $value, isExpanded: $isExpanded, range: 0...100,
                     vertical: vertical, title: title, compact: compact, progress: progress)
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }
}


@available(iOS 16.0, *)
private struct WheelRepresentable: UIViewRepresentable {
    @Environment(\.liftGeometry) private var liftGeometry
    @Binding var value: Int
    @Binding var isExpanded: Bool
    let range: ClosedRange<Int>
    let vertical: Bool
    let title: String?
    let compact: Bool
    let progress: CGFloat

    func makeUIView(context: Context) -> ExampleWheelView {
        let view = ExampleWheelView(range: range, vertical: vertical, value: value)
        view.liftGeometry = liftGeometry
        return view
    }

    func updateUIView(_ view: ExampleWheelView, context: Context) {
        view.liftGeometry = liftGeometry
        view.onOpen = { isExpanded = true }
        view.onClose = { isExpanded = false }
        view.onChange = { value = $0 }
        view.accessibilityLabel = title ?? "Value"
        view.compact = compact
        view.caption.text = title
        UIView.performWithoutAnimation {
            view.configure(value: value, expanded: isExpanded, progress: progress)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ExampleWheelView, context: Context) -> CGSize? {
        uiView.measuredSize(expanded: isExpanded)
    }

    static func dismantleUIView(_ view: ExampleWheelView, coordinator: ()) {
        view.stopTracking()
    }
}

/// One geometry describes both the caption/capsule drawing and the measured control.
@MainActor
struct ExampleWheelGeometry {
    let capsuleSize: CGSize
    let capsuleScale: CGFloat
    let captionSize: CGSize
    let captionCenter: CGPoint
    let captionScale: CGFloat
    let bounds: CGRect
    var size: CGSize { CGSize(width: ceil(bounds.width), height: ceil(bounds.height)) }

    init(title: String, vertical: Bool, progress: CGFloat, compact: Bool = false, traits: UITraitCollection = .current) {
        let metrics = UIFontMetrics(forTextStyle: .subheadline)
        let resting = metrics.scaledFont(for: .systemFont(ofSize: 15, weight: .medium), compatibleWith: traits)
        let expanded = metrics.scaledFont(for: .systemFont(ofSize: 15, weight: .semibold), compatibleWith: traits)
        let text = title as NSString
        let startWidth = ceil(text.size(withAttributes: [.font: resting]).width)
        let endWidth = ceil(text.size(withAttributes: [.font: expanded]).width)
        let height = title.isEmpty ? 0 : ceil(resting.lineHeight)
        let restingSize = CGSize(width: compact ? 60 : (vertical ? 70 : 140), height: vertical ? 50 : 52)
        let expandedSize = CGSize(width: vertical ? 70 : 318, height: vertical ? 318 : 70)
        capsuleSize = CGSize(width: restingSize.width + (expandedSize.width - restingSize.width) * progress,
                             height: restingSize.height + (expandedSize.height - restingSize.height) * progress)
        capsuleScale = 1 + 0.05 * progress
        captionSize = CGSize(width: startWidth + (endWidth - startWidth) * progress, height: compact ? height * progress : height)
        captionScale = 1 + 0.1 * progress
        let startX = -restingSize.width / 2 + 6 + startWidth / 2
        let startY = compact ? -restingSize.height / 2 : -restingSize.height / 2 - 6 - height / 2
        let endY = -expandedSize.height * 1.05 / 2 - 13 - height * 1.1 / 2
        captionCenter = CGPoint(x: startX * (1 - progress), y: startY + (endY - startY) * progress)
        let capsule = CGRect(x: -capsuleSize.width * capsuleScale / 2,
                             y: -capsuleSize.height * capsuleScale / 2,
                             width: capsuleSize.width * capsuleScale, height: capsuleSize.height * capsuleScale)
        let caption = CGRect(x: captionCenter.x - captionSize.width * captionScale / 2,
                             y: captionCenter.y - captionSize.height * captionScale / 2,
                             width: captionSize.width * captionScale, height: captionSize.height * captionScale)
        bounds = title.isEmpty ? capsule : capsule.union(caption)
    }
}

@available(iOS 16.0, *)
private final class WheelScrollView: UIScrollView {
    var vertical = false
    var isPinnedOpen = false

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { true }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === panGestureRecognizer {
            let velocity = panGestureRecognizer.velocity(in: self)
            if vertical {
                if isPinnedOpen { return super.gestureRecognizerShouldBegin(gesture) }
                guard isVerticalDrag(panGestureRecognizer) else { return false }
            } else if abs(velocity.y) > abs(velocity.x) { return false }
        }
        return super.gestureRecognizerShouldBegin(gesture)
    }

    private func isVerticalDrag(_ pan: UIPanGestureRecognizer) -> Bool {
        let travel = pan.translation(in: self)
        let direction = travel == .zero ? pan.velocity(in: self) : travel
        return abs(direction.y) > abs(direction.x) * 1.2
    }
}

@available(iOS 16.0, *)
final class ExampleWheelView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate, UITextFieldDelegate {
    var onOpen: (() -> Void)?
    var onClose: (() -> Void)?
    var onChange: ((Int) -> Void)?
    private let range: ClosedRange<Int>
    private let vertical: Bool
    private let scroll = WheelScrollView()
    private let backdrop = ExampleWheelBackdrop()
    var compact = false
    let caption = UILabel()
    private let capsule = UIView()
    private var progress: CGFloat = 0
    private let material = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let highlight = UIView()
    private let strip = UIView()
    private let fade = CAGradientLayer()
    private let labels = (0..<9).map { _ in UILabel() }
    private let feedback = UISelectionFeedbackGenerator()
    private let openingFeedback = UIImpactFeedbackGenerator(style: .soft)
    private lazy var press = UILongPressGestureRecognizer(target: self, action: #selector(track(_:)))
    private var centers: [CGFloat] = []
    private var widths: [CGFloat] = []
    private var index: Int
    private var expanded = false
    private var configuring = false
    private var beganExpanded = false
    private var startPoint = CGPoint.zero
    private var moved = false
    private enum TapTarget { case edit, value(Int) }
    private var pressedTarget: TapTarget?
    private var openingTap: CGPoint?
    private var editor: UITextField?
    private var extent: CGFloat = 0
    private weak var enclosingScrollView: UIScrollView?
    var liftGeometry: LiftGeometry?
    private var touching = false
    private var pinned = false
    private var edge = 0
    private var edgeStart = 0.0
    private var lastTick = 0.0
    private var dismissAfterSettling = false
    private var dismissDeadline: CFTimeInterval?
    private var isScrollAnimating = false
    private var displayLink: CADisplayLink?
    private lazy var tickTarget = WheelTickTarget(owner: self)
    private var offset: CGFloat {
        get { vertical ? scroll.contentOffset.y : scroll.contentOffset.x }
        set { scroll.contentOffset = vertical ? CGPoint(x: 0, y: newValue) : CGPoint(x: newValue, y: 0) }
    }

    init(range: ClosedRange<Int>, vertical: Bool, value: Int) {
        self.range = range
        self.vertical = vertical
        index = min(max(value, range.lowerBound), range.upperBound) - range.lowerBound
        super.init(frame: .zero)
        clipsToBounds = false
        capsule.clipsToBounds = true
        addSubview(backdrop)
        addSubview(capsule)
        addSubview(caption)
        caption.isUserInteractionEnabled = false
        caption.isAccessibilityElement = false
        caption.textAlignment = .center
        capsule.addSubview(material)
        material.isUserInteractionEnabled = false
        capsule.addSubview(highlight)
        highlight.isUserInteractionEnabled = false
        highlight.backgroundColor = .tertiarySystemFill
        capsule.addSubview(strip)
        strip.isUserInteractionEnabled = false
        strip.layer.mask = fade
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.locations = [0, 0.07, 0.93, 1]
        fade.startPoint = vertical ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0, y: 0.5)
        fade.endPoint = vertical ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 1, y: 0.5)
        let font = UIFont.monospacedDigitSystemFont(ofSize: 20, weight: .bold)
        for number in range {
            let width = max(35, ceil((String(number) as NSString).size(withAttributes: [.font: font]).width) + 2)
            if let previous = widths.last {
                centers.append((centers.last ?? 0) + (vertical ? ceil(font.lineHeight) + 18 : (previous + width) / 2 + 18))
            } else { centers.append(0) }
            widths.append(width)
        }
        for label in labels {
            strip.addSubview(label)
            label.font = .monospacedDigitSystemFont(ofSize: 20, weight: .regular)
            label.textColor = .secondaryLabel
            label.textAlignment = .center
        }
        scroll.vertical = vertical
        scroll.delegate = self
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.decelerationRate = .fast
        scroll.alwaysBounceVertical = vertical
        scroll.alwaysBounceHorizontal = !vertical
        scroll.scrollsToTop = false
        capsule.addSubview(scroll)
        press.minimumPressDuration = 0
        press.cancelsTouchesInView = false
        press.delegate = self
        scroll.addGestureRecognizer(press)
        isAccessibilityElement = true
        accessibilityTraits = [.adjustable, .button]
        accessibilityHint = "Tap to open, slide to choose, or tap the selected value to type."
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func configure(value: Int, expanded: Bool, progress: CGFloat) {
        self.progress = progress
        let changed = self.expanded != expanded
        self.expanded = expanded
        if changed && expanded {
            startTracking()
        } else if changed {
            pinned = false
            scroll.isPinnedOpen = false
            touching = false
            stopTracking()
            scroll.setContentOffset(scroll.contentOffset, animated: false)
            configuring = true
            offset = centers[index]
            configuring = false
        }
        if changed && expanded { openingFeedback.impactOccurred(); feedback.prepare() }
        let wasEditing = editor != nil
        if !expanded { endEntry() }
        let next = min(max(value, range.lowerBound), range.upperBound) - range.lowerBound
        if !wasEditing && next != index && !scroll.isDragging && !scroll.isDecelerating {
            index = next
            configuring = true
            offset = centers[index]
            configuring = false
        }
        accessibilityValue = String(range.lowerBound + index)
        setNeedsLayout()
        layoutIfNeeded()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let geometry = ExampleWheelGeometry(title: caption.text ?? "", vertical: vertical,
                                            progress: progress, compact: compact, traits: traitCollection)
        capsule.bounds.size = geometry.capsuleSize
        capsule.center = CGPoint(x: bounds.midX - geometry.bounds.midX, y: bounds.midY - geometry.bounds.midY)
        capsule.transform = CGAffineTransform(scaleX: geometry.capsuleScale, y: geometry.capsuleScale)
        layoutCaptionAndBackdrop(geometry)
        capsule.layer.cornerRadius = min(capsule.bounds.width, capsule.bounds.height) / 2
        material.frame = capsule.bounds
        // The invisible scroll view keeps a stable viewport and content offset while
        // the visible capsule grows. Its pan recognizer never gets replaced.
        if extent == 0 {
            extent = vertical ? 50 : (compact ? 60 : 140)
            scroll.bounds.size = vertical ? CGSize(width: 70, height: extent) : CGSize(width: extent, height: 52)
            scroll.contentSize = CGSize(width: scroll.bounds.width + (vertical ? 0 : centers.last!),
                                        height: scroll.bounds.height + (vertical ? centers.last! : 0))
            configuring = true
            offset = centers[index]
            configuring = false
        }
        positionScrollAtSource()
        findEnclosingScrollView()
        drawWheel()
    }


    func measuredSize(expanded: Bool) -> CGSize {
        ExampleWheelGeometry(title: caption.text ?? "", vertical: vertical,
                             progress: expanded ? 1 : 0, compact: compact, traits: traitCollection).size
    }

    private func layoutCaptionAndBackdrop(_ geometry: ExampleWheelGeometry) {
        let metrics = UIFontMetrics(forTextStyle: .subheadline)
        let restingFont = metrics.scaledFont(for: .systemFont(ofSize: 15, weight: .medium), compatibleWith: traitCollection)
        let expandedFont = metrics.scaledFont(for: .systemFont(ofSize: 15, weight: .semibold), compatibleWith: traitCollection)
        let expandedCapsuleSize = CGSize(width: vertical ? 70 : 318, height: vertical ? 318 : 70)
        caption.isHidden = (caption.text ?? "").isEmpty
        caption.alpha = compact ? progress : 1
        caption.bounds.size = geometry.captionSize
        caption.center = CGPoint(x: capsule.center.x + geometry.captionCenter.x,
                                 y: capsule.center.y + geometry.captionCenter.y)
        caption.transform = CGAffineTransform(scaleX: geometry.captionScale, y: geometry.captionScale)
        caption.font = progress >= 0.5 ? expandedFont : restingFont
        caption.textColor = progress >= 0.5 ? .label : .secondaryLabel
        let end = ExampleWheelGeometry(title: caption.text ?? "", vertical: vertical, progress: 1, compact: compact, traits: traitCollection)
        backdrop.update(capsule: capsule.frame, title: caption.isHidden ? .null : caption.frame,
                        expandedCapsule: CGSize(width: expandedCapsuleSize.width * 1.05,
                                                height: expandedCapsuleSize.height * 1.05),
                        expandedTitle: CGSize(width: end.captionSize.width * 1.1, height: end.captionSize.height * 1.1),
                        progress: progress)
    }

    func findEnclosingScrollView() {
        if enclosingScrollView == nil {
            var ancestor = liftGeometry?.sourceView?.superview ?? superview
            while let view = ancestor {
                if let parent = view as? UIScrollView {
                    parent.panGestureRecognizer.require(toFail: scroll.panGestureRecognizer)
                    if enclosingScrollView == nil { enclosingScrollView = parent }
                }
                ancestor = view.superview
            }
        }
    }

    private func positionScrollAtSource() {
        if expanded, let inlineFrame = liftGeometry?.sourceFrame(in: capsule) {
            // The source uses this same conversion: the scroll recognizer stays over
            // its inline target while the visible capsule moves and scales around it.
            scroll.frame = inlineFrame
        } else {
            scroll.frame = capsule.bounds
        }
        scroll.contentSize = CGSize(width: scroll.bounds.width + (vertical ? 0 : centers.last!),
                                    height: scroll.bounds.height + (vertical ? centers.last! : 0))
    }

    private func startTracking() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: tickTarget, selector: #selector(WheelTickTarget.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stopTracking() {
        displayLink?.invalidate()
        displayLink = nil
        edge = 0
        dismissAfterSettling = false
        dismissDeadline = nil
    }

    private func updateEdge(_ point: CGPoint) {
        guard let window, let screen = window.windowScene?.screen else { return }
        let screenPoint = window.convert(point, to: screen.coordinateSpace)
        let position = vertical ? screenPoint.y : screenPoint.x
        let limits = screen.coordinateSpace.bounds
        let lower = vertical ? limits.minY : limits.minX
        let upper = vertical ? limits.maxY : limits.maxX
        let next = position <= lower + 12 ? 1 : position >= upper - 12 ? -1 : 0
        if next != edge {
            edge = next
            edgeStart = CACurrentMediaTime()
            lastTick = edgeStart
        }
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard window != nil else { stopTracking(); return }
        UIView.performWithoutAnimation { positionScrollAtSource() }
        let now = CACurrentMediaTime()
        if dismissAfterSettling, pinned, editor == nil, !touching, !scroll.isTracking,
           !scroll.isDragging, !scroll.isDecelerating, !isScrollAnimating {
            if let deadline = dismissDeadline {
                if now >= deadline { onClose?(); return }
            } else { dismissDeadline = now + 0.4 }
        }
        defer { lastTick = now }
        if scroll.isDragging, scroll.panGestureRecognizer.numberOfTouches > 0 {
            updateEdge(scroll.panGestureRecognizer.location(in: window))
        }
        guard (touching || scroll.isDragging), edge != 0, now - edgeStart > 0.16 else { return }
        let rate = min(10, 6 + 4 * (now - edgeStart))
        let end = centers.last ?? 0
        guard (0...end).contains(offset), edge > 0 ? offset < end : offset > 0 else { return }
        let next = index + edge
        let neighbor = centers.indices.contains(next) ? next : index - edge
        guard centers.indices.contains(neighbor) else { return }
        let distance = abs(centers[neighbor] - centers[index])
        offset = min(max(0, offset + CGFloat(edge) * distance * rate * min(now - lastTick, 0.05)), end)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard capsule.frame.contains(point), !isHidden, alpha > 0.01 else { return nil }
        if let editor { return editor.hitTest(convert(point, to: editor), with: event) ?? editor }
        return scroll
    }

    private func drawWheel() {
        let bounds = capsule.bounds
        guard bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let expansion = min(1, max(0, progress))
        let lensWidth = min(bounds.width - 12, widths[index] + 22)
        let lensHeight = vertical ? 38 * (1 + 0.25 * expansion) : max(1, bounds.height - 10)
        let aperture = CGRect(x: bounds.midX - lensWidth / 2, y: bounds.midY - lensHeight / 2,
                              width: lensWidth, height: lensHeight)
        highlight.frame = aperture
        highlight.layer.cornerRadius = min(lensWidth, lensHeight) / 2
        strip.frame = bounds
        editor?.frame = aperture.insetBy(dx: 2, dy: 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        CATransaction.commit()
        for slot in labels.indices {
            let i = index + slot - 4
            let hidden = !centers.indices.contains(i) || (editor != nil && i == index) ||
                (vertical && progress <= 0 && i != index)
            labels[slot].isHidden = hidden
            guard !hidden else { continue }
            let displacement = centers[i] - offset
            let height = ceil(labels[slot].font.lineHeight)
            let compactScale = min(1, (25 + height / 4) / (height + 18))
            let frame = vertical
                ? CGRect(x: 0, y: bounds.midY + displacement * (compactScale + (1 - compactScale) * progress) - height / 2,
                         width: bounds.width, height: height)
                : CGRect(x: bounds.midX + displacement - widths[i] / 2, y: 0, width: widths[i], height: bounds.height)
            labels[slot].font = .monospacedDigitSystemFont(ofSize: 20, weight: i == index ? .bold : .regular)
            labels[slot].textColor = i == index ? .tintColor : .secondaryLabel
            labels[slot].text = String(range.lowerBound + i)
            labels[slot].frame = frame
        }
    }

    private func nearest(_ position: CGFloat) -> Int {
        centers.indices.min(by: { abs(centers[$0] - position) < abs(centers[$1] - position) }) ?? 0
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !configuring else { return }
        let next = nearest(offset)
        if next != index {
            index = next
            if expanded { feedback.selectionChanged() }
            accessibilityValue = String(range.lowerBound + index)
            onChange?(range.lowerBound + index)
        }
        drawWheel()
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        moved = true
        openingTap = nil
        onOpen?()
        pin()
        dismissAfterSettling = false
        dismissDeadline = nil
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                  targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        let target = centers[nearest(vertical ? targetContentOffset.pointee.y : targetContentOffset.pointee.x)]
        targetContentOffset.pointee = vertical ? CGPoint(x: 0, y: target) : CGPoint(x: target, y: 0)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        dismissAfterSettling = true
        if !decelerate { settle() }
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { isScrollAnimating = false }
    private func settle() {
        isScrollAnimating = abs(offset - centers[index]) > 0.01
        scroll.setContentOffset(vertical ? CGPoint(x: 0, y: centers[index]) : CGPoint(x: centers[index], y: 0), animated: true)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { gestureRecognizer === press }

    @objc private func track(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: window)
        switch gesture.state {
        case .began:
            findEnclosingScrollView()
            dismissAfterSettling = false
            dismissDeadline = nil
            beganExpanded = pinned
            pressedTarget = beganExpanded ? tapTarget(at: point) : nil
            startPoint = point
            moved = scroll.isDragging
            touching = true
            onOpen?()
            updateEdge(point)
        case .changed:
            guard touching else { return }
            let dx = abs(point.x - startPoint.x), dy = abs(point.y - startPoint.y)
            if dx > 4 || dy > 6 { moved = true }
            if !beganExpanded && !scroll.isDragging && (vertical ? dx > max(10, dy) : dy > max(10, dx)) {
                onClose?()
                return
            }
            updateEdge(point)
        case .ended:
            guard touching else { return }
            touching = false
            edge = 0
            defer { pressedTarget = nil }
            let isTap = !moved && !scroll.isDragging &&
                abs(point.x - startPoint.x) <= 4 && abs(point.y - startPoint.y) <= 6
            if beganExpanded && isTap {
                switch pressedTarget {
                case .edit: beginEntry()
                case .value(let selected):
                    openingTap = nil
                    index = selected
                    onChange?(range.lowerBound + index)
                    settle()
                case nil: break
                }
            } else {
                if isTap && !scroll.isDecelerating { openingTap = point }
                pin()
            }
        case .cancelled:
            pressedTarget = nil
            touching = false
            edge = 0
            if !pinned { onClose?() }
        default: break
        }
    }

    private func pin() {
        pinned = true
        scroll.isPinnedOpen = true
    }

    private func tapTarget(at point: CGPoint) -> TapTarget? {
        if let openingTap, hypot(point.x - openingTap.x, point.y - openingTap.y) <= 16 { return .edit }
        let local: CGPoint
        if let visible = capsule.layer.presentation(), let windowLayer = window?.layer.presentation() {
            local = visible.convert(point, from: windowLayer)
        } else { local = capsule.convert(point, from: window) }
        guard capsule.bounds.contains(local) else { return nil }
        if highlight.frame.contains(local) { return .edit }
        for slot in labels.indices where !labels[slot].isHidden {
            if labels[slot].frame.insetBy(dx: vertical ? 0 : -9, dy: vertical ? -9 : 0).contains(local) {
                return .value(index + slot - 4)
            }
        }
        return nil
    }

    private func beginEntry() {
        guard editor == nil else { return }
        dismissAfterSettling = false
        dismissDeadline = nil
        let field = UITextField()
        field.text = String(range.lowerBound + index)
        field.font = .monospacedDigitSystemFont(ofSize: 20, weight: .bold)
        field.textAlignment = .center
        field.textColor = .tintColor
        field.keyboardType = .numberPad
        field.delegate = self
        field.accessibilityLabel = accessibilityLabel
        let toolbar = UIToolbar()
        toolbar.items = [UIBarButtonItem(systemItem: .flexibleSpace),
                         UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(finishEntry))]
        toolbar.sizeToFit()
        field.inputAccessoryView = toolbar
        editor = field
        capsule.addSubview(field)
        isAccessibilityElement = false
        drawWheel()
        field.becomeFirstResponder()
        field.selectAll(nil)
    }

    @objc private func finishEntry() { endEntry(); onClose?() }
    private func endEntry() {
        guard let field = editor else { return }
        editor = nil
        if let number = Int(field.text ?? "") {
            index = min(max(number, range.lowerBound), range.upperBound) - range.lowerBound
            configuring = true
            offset = centers[index]
            configuring = false
            let value = range.lowerBound + index
            // Dismissal may arrive during a SwiftUI update.
            DispatchQueue.main.async { [weak self] in self?.onChange?(value) }
        }
        field.resignFirstResponder()
        field.removeFromSuperview()
        isAccessibilityElement = true
        drawWheel()
    }

    override func accessibilityActivate() -> Bool {
        if expanded { beginEntry() } else { onOpen?(); pin() }
        return true
    }
    override func accessibilityIncrement() { adjust(by: 1) }
    override func accessibilityDecrement() { adjust(by: -1) }
    private func adjust(by delta: Int) {
        index = min(max(index + delta, 0), centers.count - 1)
        offset = centers[index]
        onChange?(range.lowerBound + index)
    }
}
@available(iOS 16.0, *)
@MainActor
private final class WheelTickTarget: NSObject {
    weak var owner: ExampleWheelView?
    init(owner: ExampleWheelView) { self.owner = owner }
    @objc func tick(_ link: CADisplayLink) {
        guard let owner else { link.invalidate(); return }
        owner.tick(link)
    }
}

#endif
