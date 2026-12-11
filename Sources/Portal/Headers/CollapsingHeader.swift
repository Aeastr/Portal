#if canImport(UIKit)
import SwiftUI
import UIKit

/// A screen-owned header that flows from its scroll view into its navigation item.
///
/// Place one header inside the screen's `ScrollView`. It discovers that scroll view
/// and navigation screen locally; no root configuration or destination marker is needed.
/// The accessory retains its SwiftUI state as it moves between presentation surfaces.
@available(iOS 18.0, *)
public struct CollapsingHeader<Accessory: View>: View {
    private let configuration: CollapsingHeaderConfiguration
    private let accessory: Accessory

    public init(_ title: String, subtitle: String? = nil,
                compact: CollapsingHeaderCompact = .title,
                layout: CollapsingHeaderAccessoryLayout = .horizontal,
                snapping: CollapsingHeaderSnapping = .none,
                @ViewBuilder accessory: () -> Accessory) {
        configuration = .init(title: title, subtitle: subtitle, compact: compact,
                              layout: layout, snapping: snapping, hasAccessory: Accessory.self != EmptyView.self)
        self.accessory = accessory()
    }

    public var body: some View {
        CollapsingHeaderRepresentable(configuration: configuration, accessory: accessory)
            .frame(maxWidth: .infinity)
    }
}

@available(iOS 18.0, *)
public extension CollapsingHeader where Accessory == EmptyView {
    init(_ title: String, subtitle: String? = nil, snapping: CollapsingHeaderSnapping = .none) {
        self.init(title, subtitle: subtitle, snapping: snapping) { EmptyView() }
    }
}

/// Content to carry into the navigation item. Other content scrolls with the page.
@available(iOS 18.0, *)
public enum CollapsingHeaderCompact: Hashable, Sendable {
    case title
    case titleAndAccessory
    case accessory
}

@available(iOS 18.0, *)
public enum CollapsingHeaderAccessoryLayout: Hashable, Sendable {
    case horizontal
    case vertical
}

/// Optional settling adjusts the actual scroll offset, keeping content and header together.
@available(iOS 18.0, *)
public enum CollapsingHeaderSnapping: Hashable, Sendable {
    case none
    case nearest
    case directional
}

@available(iOS 18.0, *)
struct CollapsingHeaderConfiguration: Equatable {
    var title: String
    var subtitle: String?
    var compact: CollapsingHeaderCompact
    var layout: CollapsingHeaderAccessoryLayout
    var snapping: CollapsingHeaderSnapping
    var hasAccessory: Bool
    var movesTitle: Bool { compact != .accessory || !hasAccessory }
    var movesAccessory: Bool { compact != .title && hasAccessory }
}

@available(iOS 18.0, *)
private struct CollapsingHeaderRepresentable<Accessory: View>: UIViewRepresentable {
    let configuration: CollapsingHeaderConfiguration
    let accessory: Accessory

    func makeUIView(context: Context) -> CollapsingHeaderSourceView<Accessory> {
        let controller = CollapsingHeaderController(configuration: configuration,
                                                    content: HostedContentRoot(content: accessory, environment: context.environment))
        return CollapsingHeaderSourceView(controller: controller)
    }

    func updateUIView(_ view: CollapsingHeaderSourceView<Accessory>, context: Context) {
        view.controller.configure(configuration: configuration,
                                  content: HostedContentRoot(content: accessory, environment: context.environment,
                                                             transaction: context.transaction))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CollapsingHeaderSourceView<Accessory>, context: Context) -> CGSize? {
        uiView.controller.measure(width: proposal.width)
    }

    static func dismantleUIView(_ view: CollapsingHeaderSourceView<Accessory>, coordinator: ()) {
        view.dismantle()
    }
}

/// SwiftUI owns this source slot; controller containment follows its local responder chain.
@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderSourceView<Accessory: View>: UIView {
    let controller: CollapsingHeaderController<Accessory>

    init(controller: CollapsingHeaderController<Accessory>) {
        self.controller = controller
        super.init(frame: .zero)
        controller.loadViewIfNeeded()
        addSubview(controller.view)
        controller.onSizeChange = { [weak self] in
            self?.invalidateIntrinsicContentSize()
            self?.setNeedsLayout()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override var intrinsicContentSize: CGSize { controller.measure(width: bounds.width > 0 ? bounds.width : nil) }

    override func didMoveToSuperview() { super.didMoveToSuperview(); attach() }
    override func didMoveToWindow() { super.didMoveToWindow(); attach() }
    override func layoutSubviews() {
        super.layoutSubviews()
        attach()
        controller.view.frame = bounds
        controller.view.layoutIfNeeded()
    }

    private func attach() {
        var responder = superview as UIResponder?
        var owner: UIViewController?
        while let current = responder {
            if let candidate = current as? UIViewController { owner = candidate; break }
            responder = current.next
        }
        if controller.parent !== owner {
            if controller.parent != nil {
                controller.willMove(toParent: nil)
                controller.removeFromParent()
            }
            if let owner {
                owner.addChild(controller)
                controller.didMove(toParent: owner)
            }
        }
        controller.scheduleAttachment()
    }

    func dismantle() {
        controller.detach()
        controller.onSizeChange = nil
        if controller.parent != nil { controller.willMove(toParent: nil) }
        controller.view.removeFromSuperview()
        controller.removeFromParent()
    }
}
#endif
