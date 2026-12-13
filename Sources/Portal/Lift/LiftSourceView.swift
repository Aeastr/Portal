#if canImport(UIKit)
import SwiftUI
import UIKit

/// SwiftUI owns only this inline view. A toolbar's controller-representable
/// adaptor can otherwise adopt the navigation page during bar transitions.
@available(iOS 16.0, *)
@MainActor
final class LiftSourceView<Content: View>: UIView {
    let controller: LiftController<Content>

    init(controller: LiftController<Content>) {
        self.controller = controller
        super.init(frame: .zero)
        controller.loadViewIfNeeded()
        controller.view.frame = bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(controller.view)
        controller.onInlineSizeChange = { [weak self] in
            self?.invalidateIntrinsicContentSize()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override var intrinsicContentSize: CGSize { controller.sizeThatFits(.unspecified) }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        guard hit === self, controller.lifetime.phase == .returning,
              let window, controller.hosting.view.window === window else { return hit }
        // The host already has its inline bounds, but its center may still
        // be moving. Test the empty slot as if the control were back in it.
        let local = controller.anchor.convert(point, from: self)
        return controller.hosting.view.hitTest(local, with: event) ?? hit
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        updateContainment()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateContainment()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateContainment()
        controller.view.frame = bounds
        controller.view.layoutIfNeeded()
    }

    func dismantle() {
        controller.onInlineSizeChange = nil
        controller.detach(resetBinding: true)
        let contained = controller.parent != nil
        if contained { controller.willMove(toParent: nil) }
        controller.view.removeFromSuperview()
        if contained { controller.removeFromParent() }
    }

    private func updateContainment() {
        var responder: UIResponder? = superview
        var owner: UIViewController?
        while let current = responder {
            if let candidate = current as? UIViewController {
                // A navigation bar can lead straight to its navigation controller.
                // Its children are the navigation stack. Keep the inline controller
                // owned by this view so tab reselection cannot pop to the picker.
                if !(candidate is UINavigationController) {
                    owner = candidate
                }
                break
            }
            responder = current.next
        }
        guard controller.parent !== owner else { return }
        if controller.parent != nil {
            controller.willMove(toParent: nil)
            controller.removeFromParent()
        }
        if let owner {
            owner.addChild(controller)
            controller.didMove(toParent: owner)
        }
    }
}
#endif
