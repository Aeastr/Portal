#if canImport(UIKit) && !os(visionOS)
import SwiftUI
import UIKit

/// A screen-owned header that flows from its scroll view into its navigation item.
///
/// Place one header inside the screen's `ScrollView`. It discovers that scroll view
/// and navigation screen locally; no root configuration or destination marker is needed.
/// The accessory retains its SwiftUI state as it moves between presentation surfaces.
@available(iOS 18.0, *)
public struct CollapsingHeader<Accessory: View>: View {
    private(set) var configuration: CollapsingHeaderConfiguration
    private let accessory: Accessory

    public init(_ title: String, subtitle: String? = nil, navigationSubtitle: String? = nil,
                compact: CollapsingHeaderCompact = .title,
                layout: CollapsingHeaderAccessoryLayout = .vertical,
                snapping: CollapsingHeaderSnapping = .none,
                @ViewBuilder accessory: () -> Accessory) {
        configuration = .init(title: title, subtitle: subtitle, compact: compact,
                              layout: layout, snapping: snapping, hasAccessory: Accessory.self != EmptyView.self,
                              navigationSubtitle: navigationSubtitle)
        self.accessory = accessory()
    }

    /// Use the supplied fonts for the expanded and navigation titles. A factor of
    /// one preserves the compact point size when space between buttons is tight.
    public func titleFonts(expanded: UIFont, compact: UIFont, minimumScaleFactor: CGFloat = 0.8) -> Self {
        var header = self
        header.configuration.titleFonts = { _ in (expanded, compact) }
        header.configuration.minimumScaleFactor = minimumScaleFactor
        return header
    }

    /// Resolve SwiftUI fonts in the header's environment, including Dynamic Type.
    @available(iOS 26.0, *)
    public func titleFonts(expanded: Font, compact: Font, minimumScaleFactor: CGFloat = 0.8) -> Self {
        var header = self
        header.configuration.titleFonts = { environment in
            let context = environment.fontResolutionContext
            return (expanded.resolve(in: context).ctFont as UIFont, compact.resolve(in: context).ctFont as UIFont)
        }
        header.configuration.minimumScaleFactor = minimumScaleFactor
        return header
    }

    /// Move one live SwiftUI title between the page and the bar. The original
    /// string remains the navigation title and the accessible heading.
    public func titleView<Title: View>(@ViewBuilder _ content: () -> Title) -> Self {
        var header = self
        let title = content()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: configuration.title))
            .accessibilityAddTraits(.isHeader)
        header.configuration.customTitle = AnyView(title)
        return header
    }

    /// For plain title-only collapses without a navigation subtitle. Automatic
    /// uses a crossfade when the navigation title moves away or is unavailable.
    public func titleTransition(_ transition: CollapsingHeaderTitleTransition) -> Self {
        var header = self
        header.configuration.transition = transition
        return header
    }

    /// For title-only collapses, align the expanded stack with the navigation
    /// title without changing the height of the scroll content. The callback reports the source
    /// accessory frame in header coordinates for separately drawn overlays.
    public func followsNavigationTitleAlignment(
        _ enabled: Bool = true, expandedHorizontalInset: CGFloat = 16,
        onAccessoryFrameChange: (@MainActor (CGRect) -> Void)? = nil
    ) -> Self {
        var header = self
        header.configuration.followsAlignment = enabled
        header.configuration.expandedHorizontalInset = enabled ? max(0, expandedHorizontalInset) : 16
        header.configuration.onAccessoryFrameChange = onAccessoryFrameChange
        return header
    }

    public var body: some View {
        CollapsingHeaderRepresentable(configuration: configuration, accessory: accessory)
            .frame(maxWidth: .infinity)
    }
}

@available(iOS 18.0, *)
public extension CollapsingHeader where Accessory == EmptyView {
    init(_ title: String, subtitle: String? = nil, navigationSubtitle: String? = nil,
         snapping: CollapsingHeaderSnapping = .none) {
        self.init(title, subtitle: subtitle, navigationSubtitle: navigationSubtitle, snapping: snapping) { EmptyView() }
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

@available(iOS 18.0, *)
public enum CollapsingHeaderTitleTransition: Hashable, Sendable {
    case morph
    case crossfade
    case automatic
}

/// Optional settling adjusts the actual scroll offset, keeping content and header together.
@available(iOS 18.0, *)
public enum CollapsingHeaderSnapping: Hashable, Sendable {
    case none
    case nearest
    case directional
}

@available(iOS 18.0, *)
struct CollapsingHeaderConfiguration {
    var title: String
    var subtitle: String?
    var compact: CollapsingHeaderCompact
    var layout: CollapsingHeaderAccessoryLayout
    var snapping: CollapsingHeaderSnapping
    var hasAccessory: Bool
    var navigationSubtitle: String?
    var titleFonts: (@MainActor (EnvironmentValues) -> (expanded: UIFont, compact: UIFont))?
    var minimumScaleFactor: CGFloat = 0.8
    var transition: CollapsingHeaderTitleTransition = .morph
    var followsAlignment = false
    var expandedHorizontalInset: CGFloat = 16
    var onAccessoryFrameChange: (@MainActor (CGRect) -> Void)?
    var customTitle: AnyView?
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
    private(set) var controller: CollapsingHeaderController<Accessory>
    private var dismantled = false

    init(controller: CollapsingHeaderController<Accessory>) {
        self.controller = controller
        super.init(frame: .zero)
        installSource()
    }

    private func installSource() {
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
        guard !dismantled else { return }
        attach()
        controller.view.frame = bounds
        controller.view.layoutIfNeeded()
    }

    private func attach() {
        guard !dismantled else { return }
        var responder = superview as UIResponder?
        var owner: UIViewController?
        while let current = responder {
            if let candidate = current as? UIViewController { owner = candidate; break }
            responder = current.next
        }
        if controller.owner == nil, let owner, let screen = PresentationNavigation.screen(containing: owner),
           let scrollView = CollapsingHeaderScrollObserver.containing(self),
           let existing = CollapsingHeaderController<Accessory>.resume(on: screen, in: scrollView) {
            let incoming = controller
            incoming.detach()
            removeSource()
            controller = existing
            controller.configure(configuration: incoming.configuration, content: incoming.accessory.rootView)
            installSource()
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
        guard !dismantled else { return }
        dismantled = true
        controller.relinquishSource()
        removeSource()
    }

    private func removeSource() {
        controller.onSizeChange = nil
        if controller.parent != nil { controller.willMove(toParent: nil) }
        controller.view.removeFromSuperview()
        controller.removeFromParent()
    }
}
#endif
