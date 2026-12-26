#if canImport(UIKit)
import SwiftUI
import UIKit

/// A lazily installed surface in an existing window or navigation container.
/// Window entries serve lifts/flights; navigation entries stay below presented sheets.
@available(iOS 16.0, *)
@MainActor
final class PresentationLayer: UIView, UIGestureRecognizerDelegate {
    private static let layers = NSMapTable<UIView, PresentationLayer>(
        keyOptions: .weakMemory, valueOptions: .weakMemory
    )

    struct Entry {
        let view: UIView
        let isInteractive: Bool
        let dismissal: LiftDismissal
        let dismiss: () -> Void
        var isReturning = false
    }

    private var entries: [UUID: Entry] = [:]
    private var order: [UUID] = []
    private weak var gestureWindow: UIWindow?
    private lazy var outsideTap = UITapGestureRecognizer(target: self, action: #selector(outsideInteraction(_:)))
    private lazy var outsidePan = UIPanGestureRecognizer(target: self, action: #selector(outsideInteraction(_:)))
    private let keyboardBoundary = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        keyboardBoundary.translatesAutoresizingMaskIntoConstraints = false
        keyboardBoundary.isUserInteractionEnabled = false
        keyboardBoundary.accessibilityElementsHidden = true
        addSubview(keyboardBoundary)
        NSLayoutConstraint.activate([
            keyboardBoundary.leadingAnchor.constraint(equalTo: keyboardLayoutGuide.leadingAnchor),
            keyboardBoundary.trailingAnchor.constraint(equalTo: keyboardLayoutGuide.trailingAnchor),
            keyboardBoundary.topAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor),
            keyboardBoundary.bottomAnchor.constraint(equalTo: keyboardLayoutGuide.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    static func acquire(in container: UIView) -> PresentationLayer {
        if let layer = layers.object(forKey: container), layer.superview === container {
            container.bringSubviewToFront(layer)
            return layer
        }
        let layer = PresentationLayer(frame: container.bounds)
        layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        layer.keyboardLayoutGuide.followsUndockedKeyboard = true
        container.addSubview(layer)
        layers.setObject(layer, forKey: container)
        return layer
    }

    func install(_ entry: Entry, id: UUID) {
        if entries[id] == nil { order.append(id) }
        entries[id] = entry
        if entry.view.superview !== self { addSubview(entry.view) }
        superview?.bringSubviewToFront(self)
        updateAccessibility()
    }

    func remove(id: UUID) {
        if let entry = entries.removeValue(forKey: id), entry.view.superview === self {
            entry.view.removeFromSuperview()
        }
        order.removeAll { $0 == id }
        updateAccessibility()
        if entries.isEmpty { removeFromSuperview() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        gestureWindow?.removeGestureRecognizer(outsideTap)
        gestureWindow?.removeGestureRecognizer(outsidePan)
        gestureWindow = window
        guard let window else { return }
        outsideTap.delegate = self
        outsideTap.require(toFail: outsidePan)
        outsidePan.delegate = self
        outsidePan.cancelsTouchesInView = false
        window.addGestureRecognizer(outsideTap)
        window.addGestureRecognizer(outsidePan)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for id in order.reversed() {
            guard let entry = entries[id], entry.isInteractive else { continue }
            let localPoint: CGPoint
            if let visible = entry.view.layer.presentation(), let surface = layer.presentation() {
                localPoint = visible.convert(point, from: surface)
            } else {
                localPoint = entry.view.convert(point, from: self)
            }
            if let hit = entry.view.hitTest(localPoint, with: event) {
                return hit
            }
            if !entry.isReturning, entry.dismissal.contains(.blocksBackgroundInteraction), bounds.contains(point) {
                return self
            }
        }
        return nil
    }

    // Returning controls still receive direct touches, but no longer own
    // outside gestures or the modal accessibility focus.
    private var topPresentedEntry: Entry? {
        order.reversed().compactMap { entries[$0] }.first { $0.isInteractive && !$0.isReturning }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let entry = topPresentedEntry else { return false }
        let enabled = gestureRecognizer === outsideTap
            ? entry.dismissal.contains(.outsideTap)
            : entry.dismissal.contains(.outsideScroll)
        guard enabled else { return false }
        // A lift can move away from the opening finger before the window's
        // recognizer sees it. Keep the original inside touch with its control.
        if touch.view?.isDescendant(of: entry.view) == true { return false }
        let hit = hitTest(touch.location(in: self), with: nil)
        return hit == nil || hit === self
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer === outsidePan && otherGestureRecognizer !== outsideTap
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Close before an underlying button or another inline control activates.
        gestureRecognizer === outsideTap && otherGestureRecognizer.view !== gestureWindow &&
        !(otherGestureRecognizer is UIPanGestureRecognizer)
    }

    @objc private func outsideInteraction(_ gesture: UIGestureRecognizer) {
        if gesture.state == .began || gesture === outsideTap { topPresentedEntry?.dismiss() }
    }

    override func accessibilityPerformEscape() -> Bool {
        guard let entry = topPresentedEntry else { return false }
        entry.dismiss()
        return true
    }

    private func updateAccessibility() {
        accessibilityViewIsModal = topPresentedEntry != nil
    }
}

/// Does not clip shadows, transforms, or the hosted view's own hit testing.
@available(iOS 16.0, *)
@MainActor
class PresentationAnchorView: UIView {
    var windowChanged: (() -> Void)?
    var layoutChanged: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        windowChanged?()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutChanged?()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, isUserInteractionEnabled else { return nil }
        for child in subviews.reversed() {
            if let hit = child.hitTest(child.convert(point, from: self), with: event) { return hit }
        }
        return nil
    }
}
#endif
