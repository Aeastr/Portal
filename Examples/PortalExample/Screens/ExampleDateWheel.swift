#if canImport(UIKit)
import Portal
import SwiftUI
import UIKit

/// Kyo's compact weekday/day glyph and expanding date strip, presented by Lift.
/// The representable and its scroll view stay at one structural identity throughout.
@available(iOS 16.0, *)
struct ExampleDateWheel: View, Animatable {
    @Binding var selection: Date
    @Binding var isExpanded: Bool
    let vertical: Bool
    nonisolated var progress: CGFloat

    init(selection: Binding<Date>, isExpanded: Binding<Bool>, vertical: Bool) {
        _selection = selection
        _isExpanded = isExpanded
        self.vertical = vertical
        progress = isExpanded.wrappedValue ? 1 : 0
    }

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        DateWheelRepresentable(selection: $selection, isExpanded: $isExpanded,
                               vertical: vertical, progress: progress)
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
    }
}

@available(iOS 16.0, *)
private struct DateWheelRepresentable: UIViewRepresentable {
    @Binding var selection: Date
    @Binding var isExpanded: Bool
    let vertical: Bool
    let progress: CGFloat
    @Environment(\.liftGeometry) private var liftGeometry

    func makeUIView(context: Context) -> DateWheelView {
        DateWheelView(selection: selection)
    }

    func updateUIView(_ view: DateWheelView, context: Context) {
        view.onOpen = { isExpanded = true }
        view.onClose = { isExpanded = false }
        view.onChange = { selection = $0 }
        view.liftGeometry = liftGeometry
        UIView.performWithoutAnimation {
            view.configure(selection: selection, expanded: isExpanded,
                           vertical: vertical, progress: progress)
        }
    }

    static func dismantleUIView(_ view: DateWheelView, coordinator: ()) {
        view.tearDown()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: DateWheelView, context: Context) -> CGSize? {
        let size = ExampleDateWheelGeometry.measuredSize(expanded: isExpanded, vertical: vertical)
        guard isExpanded, let limits = liftGeometry?.availableBounds(in: uiView) else { return size }
        return CGSize(width: min(size.width, limits.width), height: min(size.height, limits.height))
    }
}

@MainActor
@available(iOS 16.0, *)
private final class DateWheelView: UIView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    var onOpen: (() -> Void)?
    var onClose: (() -> Void)?
    var onChange: ((Date) -> Void)?
    var liftGeometry: LiftGeometry?

    private let calendar = Calendar.current
    private let scroll = DateWheelScrollView()
    private let backdrop = ExampleWheelBackdrop()
    private let material: UIVisualEffectView
    private let surface = UIView()
    private let ink = UIView()
    private let selectionSurface = UIView()
    private let fade = CAGradientLayer()
    private let glyphs = (0..<10).map { _ in DateWheelGlyph() }
    private let feedback = UISelectionFeedbackGenerator()
    private let pitch: CGFloat = 48
    private let radius = 180
    private var baseDate: Date
    private var selectedIndex = 0
    private var expanded = false
    private var progress: CGFloat = 0
    private var expandedSelectionOffset: CGFloat = 0
    private var expandedSize: CGSize?
    private var geometry = ExampleDateWheelGeometry(vertical: false, progress: 0)
    private var configuring = false
    private var needsRecentering = true
    private var touchStart = CGPoint.zero
    private var beganExpanded = false
    private var vertical = false
    private var touching = false
    private var moved = false
    private var settling = false
    private var tappedIndex: Int?
    private var dismissal: Task<Void, Never>?
    private lazy var press = UILongPressGestureRecognizer(target: self, action: #selector(track(_:)))
    private var currentOffset: CGFloat { vertical ? scroll.contentOffset.y : scroll.contentOffset.x }
    private var direction: CGFloat {
        !vertical && effectiveUserInterfaceLayoutDirection == .rightToLeft ? -1 : 1
    }
    private var position: CGFloat { direction * (currentOffset / pitch - CGFloat(radius)) }
    private var length: CGFloat { vertical ? surface.bounds.height : surface.bounds.width }
    private var focus: CGFloat {
        vertical ? geometry.selectionCenter.y : geometry.selectionCenter.x
    }

    init(selection: Date) {
        baseDate = Calendar.current.startOfDay(for: selection)
        if #available(iOS 26.0, *) {
            let effect = UIGlassEffect(style: .regular)
            effect.isInteractive = true
            material = UIVisualEffectView(effect: effect)
        } else {
            material = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        }
        super.init(frame: .zero)
        addSubview(backdrop)
        addSubview(surface)
        surface.addSubview(material)
        material.clipsToBounds = true
        if #available(iOS 26.0, *) { material.cornerConfiguration = .capsule() }
        surface.addSubview(selectionSurface)
        surface.addSubview(ink)
        ink.isUserInteractionEnabled = false
        ink.clipsToBounds = true
        ink.accessibilityElementsHidden = true
        glyphs.forEach { ink.addSubview($0) }
        ink.layer.mask = fade
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor,
                       UIColor.black.cgColor, UIColor.clear.cgColor]
        fade.locations = [0, 0.06, 0.94, 1]
        fade.startPoint = CGPoint(x: 0, y: 0.5)
        fade.endPoint = CGPoint(x: 1, y: 0.5)
        addSubview(scroll)
        scroll.delegate = self
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.decelerationRate = .fast
        scroll.alwaysBounceHorizontal = true
        scroll.accessibilityElementsHidden = true
        press.minimumPressDuration = 0
        press.cancelsTouchesInView = false
        press.delegate = self
        scroll.addGestureRecognizer(press)
        isAccessibilityElement = true
        accessibilityLabel = "Choose date"
        accessibilityTraits = [.button, .adjustable]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func configure(selection: Date, expanded: Bool, vertical: Bool, progress: CGFloat) {
        configuring = true
        defer { configuring = false }
        if !calendar.isDate(selection, inSameDayAs: date(at: selectedIndex)) {
            dismissal?.cancel()
            stopScrolling()
            baseDate = calendar.startOfDay(for: selection)
            selectedIndex = 0
            needsRecentering = true
        }
        if self.expanded && !expanded {
            dismissal?.cancel()
            settling = false
            stopScrolling()
            scroll.setContentOffset(offset(for: selectedIndex), animated: false)
        }
        if self.vertical != vertical {
            dismissal?.cancel()
            stopScrolling()
            rebase()
            self.vertical = vertical
            expandedSelectionOffset = 0
        }
        self.expanded = expanded
        self.progress = progress
        if !expanded, progress <= 0.001, selectedIndex != 0 { rebase() }
        accessibilityValue = selection.formatted(date: .complete, time: .omitted)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let wasConfiguring = configuring
        configuring = true
        // Read the final model placement in the unscaled viewport. Presentation
        // layers still describe the preceding rendered sample during this layout.
        // Retain the expanded offset while returning to the toolbar.
        if expanded, let source = liftGeometry?.sourceFrame(in: self) {
            expandedSize = bounds.size
            expandedSelectionOffset = vertical ? source.midY - bounds.midY : source.midX - bounds.midX
        }
        geometry = ExampleDateWheelGeometry(vertical: vertical, progress: progress,
                                            selectionOffset: expandedSelectionOffset, expandedSize: expandedSize)
        surface.bounds.size = geometry.size
        surface.center = CGPoint(x: bounds.midX, y: bounds.midY)
        surface.transform = CGAffineTransform(scaleX: geometry.scale, y: geometry.scale)
        backdrop.update(capsule: surface.frame,
                        expandedCapsule: expandedSize ?? ExampleDateWheelGeometry.measuredSize(expanded: true, vertical: vertical),
                        progress: progress, color: .systemGroupedBackground)
        material.frame = surface.bounds
        material.layer.cornerRadius = min(surface.bounds.width, surface.bounds.height) / 2
        ink.frame = surface.bounds
        ink.layer.cornerRadius = min(surface.bounds.width, surface.bounds.height) / 2
        fade.frame = ink.bounds
        fade.startPoint = vertical ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0, y: 0.5)
        fade.endPoint = vertical ? CGPoint(x: 0.5, y: 1) : CGPoint(x: 1, y: 0.5)
        // Keep the input viewport under the opening finger as the visible strip expands.
        scroll.frame = liftGeometry?.sourceFrame(in: self, presentation: true) ?? bounds
        scroll.alwaysBounceHorizontal = !vertical
        scroll.alwaysBounceVertical = vertical
        let extent = CGFloat(radius * 2) * pitch
        scroll.contentSize = CGSize(width: scroll.bounds.width + (vertical ? 0 : extent),
                                    height: scroll.bounds.height + (vertical ? extent : 0))
        if needsRecentering {
            scroll.contentOffset = offset(for: 0)
            needsRecentering = false
        }
        configuring = wasConfiguring
        drawDates()
    }


    private func drawDates() {
        let bounds = surface.bounds
        guard !bounds.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let amount = min(1, max(0, progress))
        let center = geometry.selectionCenter
        let diameter = geometry.selectionDiameter
        selectionSurface.frame = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2,
                                        width: diameter, height: diameter)
        selectionSurface.layer.cornerRadius = diameter / 2
        selectionSurface.backgroundColor = tintColor.withAlphaComponent(0.12 * amount)
        let start = position - direction * focus / pitch
        let end = position + direction * (length - focus) / pitch
        let first = Int(floor(min(start, end))) - 1
        for (slot, glyph) in glyphs.enumerated() {
            let index = first + slot
            glyph.configure(date: date(at: index), selected: index == selectedIndex && expanded,
                            tint: tintColor, progress: amount)
            let distance = direction * (CGFloat(index) - position) * pitch
            glyph.frame = vertical
                ? CGRect(x: 0, y: focus + distance - pitch / 2, width: bounds.width, height: pitch)
                : CGRect(x: focus + distance - pitch / 2, y: 0, width: pitch, height: bounds.height)
            glyph.alpha = index == selectedIndex ? 1 : amount
        }
    }

    private func date(at index: Int) -> Date {
        calendar.date(byAdding: .day, value: index, to: baseDate) ?? baseDate
    }

    private func offset(for index: Int) -> CGPoint {
        let offset = (CGFloat(radius) + direction * CGFloat(min(radius, max(-radius, index)))) * pitch
        return vertical ? CGPoint(x: 0, y: offset) : CGPoint(x: offset, y: 0)
    }

    private func selectNearest() {
        let index = min(radius, max(-radius, Int(position.rounded())))
        guard index != selectedIndex else { return }
        selectedIndex = index
        let day = date(at: index)
        accessibilityValue = day.formatted(date: .complete, time: .omitted)
        onChange?(day)
        feedback.selectionChanged()
    }

    private func rebase() {
        baseDate = date(at: selectedIndex)
        selectedIndex = 0
        needsRecentering = true
        setNeedsLayout()
    }

    func stopScrolling() {
        scroll.setContentOffset(scroll.contentOffset, animated: false)
    }

    func tearDown() {
        dismissal?.cancel()
        expanded = false
        touching = false
        settling = false
        stopScrolling()
    }

    @objc private func track(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: window)
        switch gesture.state {
        case .began:
            dismissal?.cancel()
            touching = true
            beganExpanded = expanded
            moved = scroll.isDragging || scroll.isDecelerating
            touchStart = point
            tappedIndex = nil
            if expanded {
                let local = gesture.location(in: surface)
                let along = vertical ? local.y : local.x
                tappedIndex = Int((position + direction * (along - focus) / pitch).rounded())
            }
            feedback.prepare()
            if !expanded { onOpen?() }
        case .changed:
            if hypot(point.x - touchStart.x, point.y - touchStart.y) > 6 { moved = true }
        case .ended:
            touching = false
            if beganExpanded && !moved && !scroll.isDragging {
                if let index = tappedIndex, index != selectedIndex { choose(index) }
                else { onClose?() }
            } else if moved && !scroll.isDragging && !scroll.isDecelerating && !settling {
                settle()
            }
        case .cancelled, .failed:
            touching = false
        default:
            break
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer === scroll.panGestureRecognizer || gestureRecognizer === scroll.panGestureRecognizer
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, surface.frame.contains(point) else { return nil }
        return scroll.hitTest(convert(point, to: scroll), with: event)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        dismissal?.cancel()
        moved = true
        settling = false
        if !expanded { onOpen?() }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard expanded, !configuring, !needsRecentering else { return }
        selectNearest()
        drawDates()
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                  targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        let along = vertical ? targetContentOffset.pointee.y : targetContentOffset.pointee.x
        let target = Int((direction * (along / pitch - CGFloat(radius))).rounded())
        targetContentOffset.pointee = offset(for: target)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { settle() }

    private func choose(_ index: Int) {
        dismissal?.cancel()
        let target = offset(for: index)
        if UIAccessibility.isReduceMotionEnabled || target == scroll.contentOffset {
            scroll.setContentOffset(target, animated: false)
            settle()
        } else {
            settling = true
            scroll.setContentOffset(target, animated: true)
        }
    }

    private func settle() {
        guard expanded, !configuring, !needsRecentering else { return }
        selectNearest()
        let target = offset(for: selectedIndex)
        let along = vertical ? target.y : target.x
        if abs(currentOffset - along) > 0.5 {
            choose(selectedIndex)
            return
        }
        if scroll.contentOffset != target { scroll.setContentOffset(target, animated: false) }
        settling = false
        if abs(selectedIndex) >= radius - 60 { rebase() }
        guard !touching, !UIAccessibility.isVoiceOverRunning else { return }
        dismissal?.cancel()
        dismissal = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 700_000_000) } catch { return }
            guard let self, expanded, !touching, !scroll.isDragging,
                  !scroll.isDecelerating, !settling else { return }
            onClose?()
        }
    }

    override func accessibilityActivate() -> Bool {
        if expanded { onClose?() } else { onOpen?() }
        return true
    }

    override func accessibilityIncrement() { adjust(by: 1) }
    override func accessibilityDecrement() { adjust(by: -1) }
    override func accessibilityPerformEscape() -> Bool { onClose?(); return true }

    private func adjust(by amount: Int) {
        dismissal?.cancel()
        stopScrolling()
        baseDate = date(at: selectedIndex + amount)
        selectedIndex = 0
        onChange?(baseDate)
        accessibilityValue = baseDate.formatted(date: .complete, time: .omitted)
        needsRecentering = true
        setNeedsLayout()
    }
}

@MainActor
private final class DateWheelScrollView: UIScrollView {
    // The parent still limits hit testing to the visible capsule. Within it, route
    // touches to the same input viewport, including beyond the original toolbar slot.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { true }
}

@MainActor
private final class DateWheelGlyph: UIView {
    private let weekday = UILabel()
    private let number = UILabel()
    private var date: Date?
    private var progress: CGFloat = 0

    init() {
        super.init(frame: .zero)
        weekday.font = .preferredFont(forTextStyle: .subheadline)
        number.font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: .monospacedDigitSystemFont(ofSize: 17, weight: .regular))
        for label in [weekday, number] {
            label.textAlignment = .center
            addSubview(label)
        }
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func configure(date: Date, selected: Bool, tint: UIColor, progress: CGFloat) {
        if self.date != date {
            self.date = date
            weekday.text = date.formatted(.dateTime.weekday(.narrow))
            number.text = date.formatted(.dateTime.day())
        }
        self.progress = progress
        weekday.textColor = selected ? tint : .label
        number.textColor = selected ? tint : .label
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = 1 - (1 - progress) / 17
        let overlap = number.font.pointSize * (2 / 17) * (1 - progress)
        let weekdayHeight = ceil(weekday.font.lineHeight)
        let numberHeight = ceil(number.font.lineHeight)
        weekday.bounds.size = CGSize(width: bounds.width, height: weekdayHeight)
        number.bounds.size = CGSize(width: bounds.width, height: numberHeight)
        weekday.center = CGPoint(x: bounds.midX, y: bounds.midY - (numberHeight * scale - overlap) / 2)
        number.center = CGPoint(x: bounds.midX, y: bounds.midY + (weekdayHeight * scale - overlap) / 2)
        weekday.transform = CGAffineTransform(scaleX: scale, y: scale)
        number.transform = CGAffineTransform(scaleX: scale, y: scale)
    }
}
#endif
