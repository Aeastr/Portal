#if canImport(UIKit) && !os(visionOS)
import SwiftUI
import UIKit

@available(iOS 18.0, *)
@MainActor
private protocol CollapsingHeaderOwner: AnyObject {
    var isAwaitingSource: Bool { get }
    func detach()
}

@available(iOS 18.0, *)
@MainActor
private enum CollapsingHeaderOwners {
    static let screens = NSMapTable<UIViewController, AnyObject>(keyOptions: .weakMemory, valueOptions: .weakMemory)
}

@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderDestinationView: UIView {
    var preferredSize = CGSize.zero {
        didSet {
            guard preferredSize != oldValue else { return }
            // A title view may be sized from its existing bounds as well as its
            // intrinsic size. Offer the new size before UIKit fits it between
            // the bar items, including when a short title becomes a long one.
            bounds.size = preferredSize
            invalidateIntrinsicContentSize()
            superview?.setNeedsLayout()
        }
    }
    var onLayout: (() -> Void)?
    private var lastBounds = CGRect.null
    private var lastWindowFrame = CGRect.null
    override var intrinsicContentSize: CGSize { preferredSize }
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: min(size.width, preferredSize.width), height: min(size.height, preferredSize.height))
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let windowFrame = window.map { convert(bounds, to: $0) } ?? .null
        guard bounds != lastBounds || windowFrame != lastWindowFrame else { return }
        lastBounds = bounds
        lastWindowFrame = windowFrame
        onLayout?()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        lastBounds = .null
        lastWindowFrame = .null
        onLayout?()
    }
}

/// Size notifications must still reach the header while hosted content is outside
/// its controller hierarchy, in the navigation item or presentation surface.
@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderHostingController<Content: View>: UIHostingController<Content> {
    var onSizeChange: (() -> Void)?
    override var preferredContentSize: CGSize {
        didSet {
            if preferredContentSize != oldValue { onSizeChange?() }
        }
    }
}

/// Owns one live accessory and one title. Only their parent and geometry change.
@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderController<Accessory: View>: UIViewController, CollapsingHeaderOwner {
    let source = PresentationAnchorView()
    let titleLabel = UILabel()
    let subtitleLabel = UILabel()
    let destination = CollapsingHeaderDestinationView()
    let accessory: CollapsingHeaderHostingController<HostedContentRoot<Accessory>>
    private(set) var customTitle: CollapsingHeaderHostingController<HostedContentRoot<AnyView>>?
    let navigationSubtitleLabel = UILabel()
    private var navigationSubtitleSize = CGSize.zero
    private var subtitleObservation: NSKeyValueObservation?
    let scroll = CollapsingHeaderScrollObserver()
    private(set) var configuration: CollapsingHeaderConfiguration
    private(set) weak var owner: UIViewController?
    private(set) var progress: CGFloat = 0
    var onSizeChange: (() -> Void)?

    private let entryID = UUID()
    private let canvas = UIView()
    private let clipping = CAShapeLayer()
    private let displayLink = PresentationDisplayLink()
    private weak var surface: PresentationLayer?
    private var environment: EnvironmentValues
    private var sourceFrames = CollapsingHeaderLayout.Frames(title: .zero, accessory: .zero)
    private var subtitleFrame = CGRect.zero
    private var measuredSize = CGSize.zero
    private var needsMeasurement = true
    private var leading = false
    private struct AnchorGeometry: Equatable {
        let barWidth: CGFloat
        let windowSize: CGSize
        let sizeClass: UIUserInterfaceSizeClass
        let title: String
        let rtl: Bool
    }
    private var anchorGeometry: AnchorGeometry?
    private var nativeAnchor: CGRect?
    private weak var observedBar: UINavigationBar?
    private var barObservations: [NSKeyValueObservation] = []
    private var barControls = Set<ObjectIdentifier>()
    private var lastTitleSlot = CGRect.null
    private var actionsNeedMeasurement = true
    private var hasInlineLeadingAction = false
    private var installingDestination = false
    private var reportedAccessoryFrame: CGRect?
    private var destinationFrames = CollapsingHeaderLayout.Frames(title: .zero, accessory: .zero)
    private var layout: CollapsingHeaderLayout?
    private var restingBar: CGRect?
    private var restingTitleY: CGFloat?
    private var fadeTitle: UILabel?
    private var showingCompact = false
    private var fading = false
    private var expandedFont = UIFont.preferredFont(forTextStyle: .title1)
    private var preferredCompactFont = UIFont.preferredFont(forTextStyle: .headline)
    private var compactFont = UIFont.preferredFont(forTextStyle: .headline)
    private var compactTitleLines = 1
    private var subtitleFont = UIFont.preferredFont(forTextStyle: .subheadline)
    private var priorTitleView: UIView?
    private var priorTitle: String?
    private var priorLargeTitleMode: UINavigationItem.LargeTitleDisplayMode = .automatic
    private var installedTitle: String?
    private var attachmentPending = false
    private var refreshing = false
    private var dismantled = false
    private weak var sourceLease: PresentationAnchorView?
    var isAwaitingSource: Bool { sourceLease != nil }
    private var dragged = false
    private var lastOffset: CGFloat = 0
    private var towardEnd = true
    private var navigationGeneration = 0
    private var navigation: Navigation?
    private let completedTransitions = NSHashTable<AnyObject>.weakObjects()
    private var restingFrames: CollapsingHeaderLayout.Frames?
    private var restingFont: UIFont?

    private struct Navigation {
        let coordinator: any UIViewControllerTransitionCoordinator
        weak var page: UIView?
        weak var other: UIView?
        let frames: CollapsingHeaderLayout.Frames
        let font: UIFont
        let floats: Bool
        let configuration: CollapsingHeaderConfiguration
        let accessorySize: CGSize
    }

    init(configuration: CollapsingHeaderConfiguration, content: HostedContentRoot<Accessory>) {
        self.configuration = configuration
        environment = content.environment
        accessory = CollapsingHeaderHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func loadView() {
        view = source
        source.backgroundColor = .clear
        source.windowChanged = { [weak self] in self?.scheduleAttachment() }
        source.layoutChanged = { [weak self] in
            guard let self, !self.installingDestination else { return }
            // The first visible source layout can precede the deferred attach
            // and the sheet transition. Place it before this layout commits.
            if self.configuration.followsAlignment, self.source.window != nil,
               self.owner == nil || self.needsAnchorUpdate {
                self.attach()
            }
            self.refresh()
        }
        titleLabel.textAlignment = .center
        titleLabel.textColor = .label
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.accessibilityTraits = .header
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.textColor = .secondaryLabel
        navigationSubtitleLabel.textAlignment = .center
        navigationSubtitleLabel.textColor = .secondaryLabel
        navigationSubtitleLabel.lineBreakMode = .byTruncatingTail
        source.addSubview(titleLabel)
        source.addSubview(subtitleLabel)
        addChild(accessory)
        accessory.safeAreaRegions = []
        accessory.sizingOptions = [.preferredContentSize]
        accessory.view.backgroundColor = .clear
        source.addSubview(accessory.view)
        accessory.didMove(toParent: self)
        accessory.onSizeChange = { [weak self] in
            guard let self, !self.dismantled else { return }
            self.needsMeasurement = true
            self.onSizeChange?()
            self.scheduleAttachment()
        }
        canvas.isUserInteractionEnabled = false
        canvas.accessibilityElementsHidden = true
        canvas.layer.mask = clipping
        clipping.fillRule = .evenOdd
#if compiler(>=6.4)
        if #available(iOS 27.2, *) {
            destination.registerForTraitChanges([UITraitNavigationTitleAlignment.self]) {
                (view: CollapsingHeaderDestinationView, _: UITraitCollection) in view.onLayout?()
            }
        }
#endif
        destination.onLayout = { [weak self] in
            guard let self else { return }
            if !self.installingDestination, let bar = self.observedBar {
                let slot = self.destination.convert(self.destination.bounds, to: bar)
                let horizontal = CGRect(x: slot.minX.rounded(), y: 0, width: slot.width.rounded(), height: 0)
                if horizontal != self.lastTitleSlot {
                    self.lastTitleSlot = horizontal
                    self.actionsNeedMeasurement = true
                }
            }
            self.scheduleAttachment()
        }
        scroll.onChange = { [weak self] in self?.offsetChanged() }
        scroll.onDrag = { [weak self] in
            guard let self else { return }
            if self.scroll.scrollView?.panGestureRecognizer.state == .began { self.dragged = true }
            self.startSampling()
        }
        applyConfiguration()
    }

    func configure(configuration: CollapsingHeaderConfiguration, content: HostedContentRoot<Accessory>) {
        self.configuration = configuration
        environment = content.environment
        accessory.rootView = content
        needsMeasurement = true
        // A navigation gesture carries the arrangement it started with. Changes
        // to typography/layout are reconciled against the real scroll offset at settlement.
        if navigation == nil { applyConfiguration() }
        onSizeChange?()
        scheduleAttachment()
    }

    // UIKit can move actions without moving our title. Coalesce structural
    // notifications until the next attach, outside the bar's layout pass.
    private func barActionsChanged() {
        guard !dismantled, !installingDestination, usesNativeAnchor else { return }
        actionsNeedMeasurement = true
        scheduleAttachment()
    }

    // Minimization can reorder decorative layers on every frame. Compare
    // only direct controls here. Nested actions are tracked by item and slot changes.
    private func directControls(in bar: UINavigationBar) -> Set<ObjectIdentifier> {
        Set(bar.subviews.compactMap { $0 is UIControl ? ObjectIdentifier($0) : nil })
    }

    private func observeBarLayout() {
        let bar = usesNativeAnchor ? owner?.navigationController?.navigationBar : nil
        guard observedBar !== bar else { return }
        barObservations.removeAll()
        observedBar = bar
        actionsNeedMeasurement = true
        guard let bar, let item = owner?.navigationItem else { return }
        let changed: @Sendable () -> Void = { [weak self] in
            MainActor.assumeIsolated { self?.barActionsChanged() }
        }
        barControls = directControls(in: bar)
        barObservations = [
            bar.layer.observe(\.sublayers) { [weak self, weak bar] _, _ in
                MainActor.assumeIsolated {
                    guard let self, let bar else { return }
                    let controls = self.directControls(in: bar)
                    guard controls != self.barControls else { return }
                    self.barControls = controls
                    self.barActionsChanged()
                }
            },
            bar.observe(\.bounds, options: [.old, .new]) { _, change in
                if change.oldValue?.width != change.newValue?.width { changed() }
            },
            item.observe(\.leftBarButtonItem) { _, _ in changed() },
            item.observe(\.rightBarButtonItem) { _, _ in changed() },
            item.observe(\.leftBarButtonItems) { _, _ in changed() },
            item.observe(\.rightBarButtonItems) { _, _ in changed() },
            item.observe(\.hidesBackButton) { _, _ in changed() }
        ]
    }

    private func updateBarActions() {
        guard actionsNeedMeasurement, let bar = observedBar, let owner,
              owner.navigationController?.topViewController === owner,
              owner.navigationItem.titleView === destination, destination.window != nil else { return }
        actionsNeedMeasurement = false
        let inline = hasLeadingAction(in: bar, rtl: environment.layoutDirection == .rightToLeft)
        if inline != hasInlineLeadingAction {
            hasInlineLeadingAction = inline
            anchorGeometry = nil
        }
    }

    private func applyConfiguration() {
        needsMeasurement = true
        titleLabel.text = configuration.title
        subtitleLabel.text = configuration.subtitle
        source.accessibilityLabel = configuration.title
        source.accessibilityTraits = .header
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(environment.dynamicTypeSize))
        let fonts = configuration.titleFonts?(environment)
        let font = UIFont.preferredFont(forTextStyle: .title1, compatibleWith: traits)
        expandedFont = fonts?.expanded ?? .systemFont(ofSize: font.pointSize, weight: .semibold)
        preferredCompactFont = fonts?.compact ?? .preferredFont(forTextStyle: .headline, compatibleWith: traits)
        compactFont = preferredCompactFont
        configureTitleView()
        navigationSubtitleLabel.font = .preferredFont(forTextStyle: .caption1, compatibleWith: traits)
        subtitleFont = .preferredFont(forTextStyle: .subheadline, compatibleWith: traits)
        subtitleLabel.font = subtitleFont
        if let owner, owner.navigationItem.titleView === destination {
            if owner.navigationItem.title != configuration.title {
                owner.navigationItem.title = configuration.title
            }
            installedTitle = configuration.title
        }
    }

    private func configureTitleView() {
        guard let content = configuration.customTitle else {
            if let host = customTitle {
                host.onSizeChange = nil
                if host.parent != nil { host.willMove(toParent: nil) }
                host.view.removeFromSuperview()
                host.removeFromParent()
                customTitle = nil
            }
            return
        }
        titleLabel.removeFromSuperview()
        var values = environment
        values.font = Font(expandedFont)
        let root = HostedContentRoot(content: content, environment: values, transaction: accessory.rootView.transaction)
        if let customTitle {
            customTitle.rootView = root
        } else {
            let host = CollapsingHeaderHostingController(rootView: root)
            host.safeAreaRegions = []
            host.sizingOptions = [.preferredContentSize]
            host.view.backgroundColor = .clear
            host.onSizeChange = accessory.onSizeChange
            customTitle = host
        }
    }

    func measure(width proposed: CGFloat?) -> CGSize {
        loadViewIfNeeded()
        let width = max(1, proposed.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 320)
        if !needsMeasurement, measuredSize.width == width { return measuredSize }
        let inset = min(configuration.expandedHorizontalInset, (width - 1) / 2)
        let available = max(1, width - inset * 2)
        func hostedSize<Content>(_ host: UIHostingController<Content>, limit: CGFloat) -> CGSize {
            let measured = host.sizeThatFits(in: CGSize(width: limit, height: UIView.layoutFittingExpandedSize.height))
            return CGSize(width: min(limit, max(0, measured.width)), height: max(0, measured.height))
        }
        let imageSize = configuration.hasAccessory ? hostedSize(accessory, limit: available) : .zero
        let rtl = environment.layoutDirection == .rightToLeft
        let alignment: NSTextAlignment = leading ? (rtl ? .right : .left) : .center
        titleLabel.textAlignment = alignment
        subtitleLabel.textAlignment = alignment
        func origin(_ size: CGSize) -> CGFloat {
            guard leading else { return (width - size.width) / 2 }
            return rtl ? width - inset - size.width : inset
        }
        let titleSize = customTitle.map { hostedSize($0, limit: available) }
            ?? textSize(configuration.title, font: expandedFont, width: available, lines: 2)
        sourceFrames.accessory = CGRect(origin: CGPoint(x: origin(imageSize), y: 0), size: imageSize)
        sourceFrames.title = CGRect(x: origin(titleSize), y: imageSize.height > 0 ? imageSize.height + 12 : 0,
                                    width: titleSize.width, height: titleSize.height)
        let subtitleSize = textSize(configuration.subtitle ?? "", font: subtitleFont, width: available, lines: 0)
        subtitleFrame = CGRect(x: origin(subtitleSize), y: sourceFrames.title.maxY + (subtitleSize.height > 0 ? 4 : 0),
                               width: subtitleSize.width, height: subtitleSize.height)
        measuredSize = CGSize(width: width, height: subtitleFrame.maxY)
        needsMeasurement = false
        return measuredSize
    }

    private func textSize(_ text: String, font: UIFont, width: CGFloat, lines: Int) -> CGSize {
        guard !text.isEmpty else { return .zero }
        let rect = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                   options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
        return CGSize(width: min(width, ceil(rect.width)),
                      height: lines > 0 ? min(ceil(rect.height), ceil(font.lineHeight * CGFloat(lines))) : ceil(rect.height))
    }

    func scheduleAttachment() {
        guard !dismantled, !attachmentPending else { return }
        attachmentPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.attachmentPending = false
            guard !self.dismantled else { return }
            self.attach()
            self.refresh()
        }
    }

    private var owningScrollView: UIScrollView? {
        guard let owner, owner.navigationController != nil, let page = owner.viewIfLoaded,
              let scrollView = scroll.scrollView, scrollView.isDescendant(of: page),
              owner.navigationItem.titleView === destination || owner.navigationItem.titleView == nil else { return nil }
        return scrollView
    }

    // A lazy stack can dismantle its row while the navigation item is still in use.
    // The scroll view holds the controller only for the gap between source instances.
    func relinquishSource() {
        onSizeChange = nil
        guard let scrollView = owningScrollView, let layout, progress > 0 || layout.progress(at: scroll.offset) > 0 else {
            detach()
            return
        }
        let lease = PresentationAnchorView()
        lease.isHidden = true
        lease.isUserInteractionEnabled = false
        sourceLease = lease
        lease.windowChanged = { [self, weak lease] in
            // UIKit may be moving the entire page. Check containment after the move.
            guard let lease else { return }
            DispatchQueue.main.async { [self, lease] in
                guard sourceLease === lease else { return }
                reconcileMissingSource()
                refresh()
            }
        }
        scrollView.addSubview(lease)
        scheduleAttachment()
    }

    private func endSourceLease() {
        sourceLease?.windowChanged = nil
        sourceLease?.removeFromSuperview()
        sourceLease = nil
    }

    static func resume(on screen: UIViewController, in scrollView: UIScrollView) -> CollapsingHeaderController? {
        guard let header = CollapsingHeaderOwners.screens.object(forKey: screen) as? CollapsingHeaderController,
              header.isAwaitingSource, header.scroll.scrollView === scrollView else { return nil }
        header.endSourceLease()
        return header
    }

    private func reconcileMissingSource() {
        guard let owner, let scrollView = owningScrollView else {
            detach()
            return
        }
        // On return a replacement row normally reconnects before the expanded endpoint.
        // If no row returns there, the header has been removed from the page.
        if scrollView.window != nil, owner.navigationController?.topViewController === owner,
           let layout, layout.progress(at: scroll.offset) == 0 {
            detach()
            return
        }
        reconcileDestination(on: owner, claimingScreen: false)
    }

    private func attach(appearing: Bool = false) {
        guard !dismantled else { return }
        if isAwaitingSource {
            reconcileMissingSource()
            return
        }
        guard appearing || source.window != nil, let screen = PresentationNavigation.screen(containing: self),
              let scrollView = CollapsingHeaderScrollObserver.containing(source) else {
            guard navigation == nil else { return }
            if source.window != nil {
                releaseOwner()
            } else if progress == 0 {
                scroll.detach()
            } else if owningScrollView != nil, let owner, owner.navigationItem.titleView == nil {
                installDestination(on: owner)
            }
            return
        }
        let item = screen.navigationItem
        let claimingScreen = owner !== screen
        if claimingScreen {
            releaseOwner()
            if let other = CollapsingHeaderOwners.screens.object(forKey: screen) as? CollapsingHeaderOwner, other !== self {
                guard other.isAwaitingSource else { return }
                other.detach()
            }
            CollapsingHeaderOwners.screens.setObject(self, forKey: screen)
            owner = screen
            priorTitleView = item.titleView
            priorTitle = item.title
            priorLargeTitleMode = item.largeTitleDisplayMode
            if #available(iOS 26.0, *) {
                // A navigation subtitle can change while the scroll view is stationary.
                subtitleObservation = item.observe(\.subtitle) { [weak self] _, _ in
                    MainActor.assumeIsolated { self?.scheduleAttachment() }
                }
            }
        }
        reconcileDestination(on: screen, claimingScreen: claimingScreen)
        scroll.attach(to: scrollView)
        beginNavigationIfNeeded()
    }

    private func reconcileDestination(on screen: UIViewController, claimingScreen: Bool) {
        let item = screen.navigationItem
        observeBarLayout()
        updateBarActions()
        // SwiftUI can clear the slot when rebuilding its toolbar. Preserve explicit replacements.
        if claimingScreen || item.titleView == nil {
            installDestination(on: screen)
        } else if item.titleView === destination, needsAnchorUpdate {
            // Remeasure on a layout change, never by removing a foreign title
            // or by letting the native and Portal titles render in separate frames.
            UIView.performWithoutAnimation { installDestination(on: screen) }
        }
        if item.titleView === destination { resolveAlignment() }
    }

    // UIKit can center a custom titleView even when its own inline text is
    // leading. Measure the real title before replacing it. Never use a button,
    // a previous screen's label, or an ambiguous match as the destination.
    private func nativeTitle(in bar: UINavigationBar, item: UINavigationItem) -> CGRect? {
        guard bar.topItem === item, item.titleView == nil, !configuration.title.isEmpty,
              !bar.bounds.isEmpty else { return nil }
        bar.layoutIfNeeded()
        // UIKit may wrap the title in a UIControl. Exclude actual buttons only.
        var matches = [CGRect]()
        func visit(_ view: UIView) {
            guard !view.isHidden, !(view is UIButton), view !== destination else { return }
            if let label = view as? UILabel, label.text == configuration.title {
                let frame = label.convert(label.bounds, to: bar)
                if PresentationGeometry.isUsable(frame), bar.bounds.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                    matches.append(frame)
                }
            } else {
                for child in view.subviews { visit(child) }
            }
        }
        visit(bar)
        return matches.count == 1 ? matches.first : nil
    }

    private func installDestination(on screen: UIViewController) {
        guard !installingDestination else { return }
        installingDestination = true
        defer { installingDestination = false }
        let item = screen.navigationItem
        if let nav = screen.navigationController {
            let bar = nav.navigationBar
            if usesNativeAnchor, item.titleView === destination { item.titleView = nil }
            if usesNativeAnchor, item.titleView == nil {
                item.title = configuration.title
                item.largeTitleDisplayMode = .never
                nativeAnchor = nativeTitle(in: bar, item: item)
                anchorGeometry = currentGeometry
            }
            _ = measure(width: source.bounds.width > 0 ? source.bounds.width : nil)
            measureDestination(in: nav)
        }
        item.titleView = destination
        item.title = configuration.title
        installedTitle = configuration.title
        item.largeTitleDisplayMode = .never
        if usesNativeAnchor, let bar = screen.navigationController?.navigationBar {
            bar.layoutIfNeeded()
            let slot = destination.convert(destination.bounds, to: bar)
            lastTitleSlot = CGRect(x: slot.minX.rounded(), y: 0, width: slot.width.rounded(), height: 0)
            hasInlineLeadingAction = hasLeadingAction(in: bar, rtl: environment.layoutDirection == .rightToLeft)
            actionsNeedMeasurement = destination.window == nil
            resolveAlignment()
            if needsMeasurement, source.bounds.width > 0 {
                _ = measure(width: source.bounds.width)
            }
        }
    }

    private var navigationSubtitle: String? {
        guard configuration.movesTitle else { return nil }
        if #available(iOS 26.0, *), let item = owner?.navigationItem {
            guard item.subtitleView == nil else { return nil }
            return configuration.navigationSubtitle ?? item.subtitle
        }
        return configuration.navigationSubtitle
    }

    private var usesNativeAnchor: Bool {
        configuration.followsAlignment && !configuration.movesAccessory
            && configuration.customTitle == nil && navigationSubtitle == nil
    }

    private var currentGeometry: AnchorGeometry? {
        guard let bar = owner?.navigationController?.navigationBar, let window = bar.window,
              !bar.bounds.isEmpty else { return nil }
        return AnchorGeometry(barWidth: bar.bounds.width, windowSize: window.bounds.size,
                              sizeClass: bar.traitCollection.horizontalSizeClass,
                              title: configuration.title, rtl: environment.layoutDirection == .rightToLeft)
    }

    private var needsAnchorUpdate: Bool {
        guard !installingDestination, usesNativeAnchor, let owner,
              owner.navigationController?.topViewController === owner,
              owner.navigationItem.titleView === destination, let geometry = currentGeometry else { return false }
        return geometry != anchorGeometry
    }

    private var measuredNativeTitle: CGRect? {
        guard usesNativeAnchor, let geometry = currentGeometry, geometry == anchorGeometry else { return nil }
        return nativeAnchor
    }

    private func measureDestination(in navigation: UINavigationController) {
        let bar = navigation.navigationBar
        let height = bar.bounds.height > 0 ? bar.bounds.height : ceil(preferredCompactFont.lineHeight)
        compactFont = preferredCompactFont
        if compactFont.lineHeight > height {
            compactFont = compactFont.withSize(compactFont.pointSize * height / compactFont.lineHeight)
        }
        let title: CGSize
        if !configuration.movesTitle {
            title = .zero
        } else if customTitle != nil {
            let size = sourceFrames.title.size
            let scale = min(compactFont.pointSize / expandedFont.pointSize, height / max(1, size.height))
            title = CGSize(width: size.width * scale, height: size.height * scale)
        } else {
            title = textSize(configuration.title, font: compactFont, width: 10_000, lines: 1)
        }
        let subtitle = navigationSubtitle
        if navigationSubtitleLabel.text != subtitle { navigationSubtitleLabel.text = subtitle }
        let subtitleSize = textSize(subtitle ?? "", font: navigationSubtitleLabel.font, width: 10_000, lines: 1)
        func compactLayout(height: CGFloat) -> CollapsingHeaderLayout.Compact {
            .init(title: title, subtitle: subtitleSize,
                  accessory: configuration.movesAccessory ? sourceFrames.accessory.size : .zero,
                  horizontal: configuration.layout == .horizontal,
                  height: height, imageLimit: 25 * compactFont.pointSize / 17)
        }
        var metrics = compactLayout(height: height)
        // UIKit fits this preferred size between the buttons on its next pass.
        let availableWidth = bar.bounds.width > 0 ? max(1, bar.bounds.width - 32) : metrics.preferredWidth
        let preferred = CGSize(width: min(metrics.preferredWidth, availableWidth), height: height)
        if destination.preferredSize != preferred {
            destination.preferredSize = preferred
            bar.setNeedsLayout()
        }
        let slot = destination.bounds.isEmpty ? preferred : destination.bounds.size
        if slot.height != height { metrics = compactLayout(height: slot.height) }
        let space = metrics.titleSpace(in: slot)
        navigationSubtitleSize = CGSize(width: min(space.width, metrics.subtitle.width), height: metrics.subtitle.height)
        let fittedTitle: CGSize
        if customTitle != nil {
            let scale = min(1, space.width / max(1, title.width), space.height / max(1, title.height))
            fittedTitle = CGSize(width: title.width * scale, height: title.height * scale)
        } else {
            fittedTitle = configuration.movesTitle ? fitCompactTitle(in: space) : .zero
        }
        let rtl = environment.layoutDirection == .rightToLeft
        destinationFrames = metrics.frames(in: slot, title: fittedTitle, rightToLeft: rtl)
        if leading, let native = measuredNativeTitle, destination.window != nil {
            let frame = destination.convert(native, from: bar)
            destinationFrames.title.origin.x = rtl ? frame.maxX - fittedTitle.width : frame.minX
        }
    }

    private func fitCompactTitle(in space: CGSize) -> CGSize {
        if compactFont.lineHeight > space.height {
            compactFont = compactFont.withSize(compactFont.pointSize * space.height / compactFont.lineHeight)
        }
        let largest = compactFont.pointSize
        let factor = configuration.minimumScaleFactor
        let smallest = largest * (factor.isFinite ? min(1, max(0.01, factor)) : 1)
        func fits(_ size: CGFloat) -> Bool {
            let font = compactFont.withSize(size)
            let measured = textSize(configuration.title, font: font, width: space.width, lines: 0)
            return measured.height <= min(ceil(space.height), ceil(font.lineHeight * 2))
        }
        if smallest < largest, !fits(largest) {
            var low = smallest, high = largest
            for _ in 0..<10 {
                let middle = (low + high) / 2
                if fits(middle) { low = middle } else { high = middle }
            }
            compactFont = compactFont.withSize(low)
        }
        compactTitleLines = max(1, min(2, Int(ceil(space.height) / compactFont.lineHeight)))
        return textSize(configuration.title, font: compactFont, width: space.width, lines: compactTitleLines)
    }

    private func offsetChanged() {
        let offset = scroll.offset
        if abs(offset - lastOffset) > 0.1 { towardEnd = offset > lastOffset }
        lastOffset = offset
        if isAwaitingSource, let layout, layout.progress(at: offset) == 0 {
            scheduleAttachment()
        }
        refresh()
        if scroll.scrollView?.isDragging == true || scroll.scrollView?.isDecelerating == true { startSampling() }
    }

    private func startSampling() { displayLink.start { [weak self] in self?.sample() } }

    private func sample() {
        refresh()
        if navigation != nil { return }
        let moving = scroll.scrollView.map { $0.isDragging || $0.isDecelerating || $0.isTracking } ?? false
        if !moving, dragged {
            dragged = false
            snapIfNeeded()
        }
        if !moving { displayLink.stop() }
    }

    private func snapIfNeeded() {
        guard configuration.snapping != .none, let layout, let scrollView = scroll.scrollView,
              let offset = layout.snapOffset(from: scroll.offset,
                                             towardEnd: configuration.snapping == .directional ? towardEnd : nil, maximum: scroll.maximumOffset) else { return }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: offset - scrollView.adjustedContentInset.top),
                                    animated: !environment.accessibilityReduceMotion)
    }

    // Inline actions and side-mounted actions can share a horizontal size class.
    // If a control occupies the leading side of the bar, keep the title inside
    // the slot UIKit fitted between the actions, even with an older measurement.
    private func hasLeadingAction(in bar: UINavigationBar, rtl: Bool) -> Bool {
        func occupiesLeadingSide(_ view: UIView) -> Bool {
            guard !view.isHidden, view.alpha > 0.01, view !== destination else { return false }
            if view is UIControl, !destination.isDescendant(of: view) {
                let frame = view.convert(view.bounds, to: bar)
                if frame.intersects(bar.bounds),
                   rtl ? frame.minX > bar.bounds.midX : frame.maxX < bar.bounds.midX {
                    return true
                }
            }
            return view.subviews.contains(where: occupiesLeadingSide)
        }
        return occupiesLeadingSide(bar)
    }

    private func resolveAlignment() {
        guard let bar = owner?.navigationController?.navigationBar,
              destination.window != nil, destination.isDescendant(of: bar) else { return }
        let rtl = environment.layoutDirection == .rightToLeft
        var next = false
        if configuration.followsAlignment && !configuration.movesAccessory {
            if let frame = measuredNativeTitle {
                let slot = destination.convert(destination.bounds, to: bar)
                // A fitted custom slot can shift with the chosen typeface or
                // asymmetric actions. A centered native title takes precedence.
                let centerDistance = rtl ? frame.midX - bar.bounds.midX : bar.bounds.midX - frame.midX
                let slotDistance = rtl ? frame.midX - slot.midX : slot.midX - frame.midX
                next = centerDistance > 2 && slotDistance > 2
            }
#if compiler(>=6.4)
            if #available(iOS 27.2, *) {
                let alignment = destination.traitCollection.navigationTitleAlignment
                if let frame = measuredNativeTitle {
                    if alignment == .leading && abs(frame.midX - bar.bounds.midX) > 2 { next = true }
                } else {
                    next = alignment == .leading || (alignment == .automatic && leading)
                }
            }
#endif
            if usesNativeAnchor && hasInlineLeadingAction { next = false }
        }
        if leading != next {
            leading = next
            needsMeasurement = true
        }
    }

    private func refresh() {
        guard isViewLoaded, !refreshing, !dismantled else { return }
        refreshing = true
        defer { refreshing = false }
        if needsAnchorUpdate {
            scheduleAttachment()
        }
        if let navigation { renderNavigation(navigation); return }
        _ = measure(width: source.bounds.width > 0 ? source.bounds.width : nil)
        if source.bounds.width > 0, reportedAccessoryFrame != sourceFrames.accessory,
           let report = configuration.onAccessoryFrameChange {
            reportedAccessoryFrame = sourceFrames.accessory
            let frame = sourceFrames.accessory
            DispatchQueue.main.async { report(frame) }
        }
        subtitleLabel.frame = subtitleFrame
        guard let owner, let nav = owner.navigationController,
              nav.topViewController === owner, let window = owner.viewIfLoaded?.window,
              owner.navigationItem.titleView === destination else {
            leavePresentation()
            return
        }
        measureDestination(in: nav)
        let available = destination.window === window && !destination.bounds.isEmpty
        let canFade = configuration.transition != .morph && configuration.movesTitle
            && !configuration.movesAccessory && customTitle == nil && navigationSubtitle == nil
        guard available || canFade,
              let scrollView = scroll.scrollView, scrollView.window === window else {
            leavePresentation()
            return
        }
        let offset = scroll.offset
        let expanded: CollapsingHeaderLayout.Frames
        if !isAwaitingSource, source.window === window, source.isDescendant(of: scrollView), !source.bounds.isEmpty {
            expanded = .init(title: source.convert(sourceFrames.title, to: nav.view).offsetBy(dx: 0, dy: offset),
                             accessory: source.convert(sourceFrames.accessory, to: nav.view).offsetBy(dx: 0, dy: offset))
        } else if let layout {
            // The last measured frames are already normalized to scroll offset zero.
            expanded = layout.expanded
        } else {
            return
        }
        let bar = nav.navigationBar
        let barFrame = bar.convert(bar.bounds, to: nav.view)
        var compact = CollapsingHeaderLayout.Frames(title: destination.convert(destinationFrames.title, to: nav.view),
                                                    accessory: destination.convert(destinationFrames.accessory, to: nav.view))
        var toolbarBottom = barFrame.maxY
        var crossfade = false
        if canFade {
            // Freeze the handoff geometry while UIKit slides the bar away. The
            // destination label itself stays attached to the live title view.
            let hidden = !available || nav.isNavigationBarHidden || bar.isHidden
                || bar.alpha < 0.99 || destination.isHidden || destination.alpha < 0.99
            if restingBar?.width != barFrame.width || (offset <= 0 && !hidden && fadeTitle == nil) {
                restingBar = barFrame
                restingTitleY = available ? compact.title.midY : nil
            }
            let top = restingBar?.minY ?? barFrame.minY
            let titleY = restingTitleY ?? (top + barFrame.height / 2)
            let retreating = hidden || barFrame.minY < top - 1 || compact.title.midY < titleY - 1
            let returning = fadeTitle != nil && (offset > 0 || showingCompact || fading)
            crossfade = configuration.transition == .crossfade || retreating || returning
            if crossfade {
                toolbarBottom = restingBar?.maxY ?? toolbarBottom
                compact.title.origin.y = titleY - compact.title.height / 2
            }
        }
        let plan = CollapsingHeaderLayout(expanded: expanded, compact: compact,
                                          movesTitle: configuration.movesTitle, movesAccessory: configuration.movesAccessory,
                                          toolbarBottom: toolbarBottom,
                                          gap: configuration.layout == .horizontal ? 8 : 2)
        layout = plan
        let fraction = plan.progress(at: offset)
        if crossfade {
            renderCrossfade(fraction)
            return
        }
        endCrossfade()
        progress = fraction
        // Finish fading the description before a different subtitle enters the same space.
        subtitleLabel.alpha = navigationSubtitleSize.height > 0 ? max(0, 1 - 2 * progress) : 1 - progress
        if progress <= 0 {
            restoreInline()
            releasePresentation()
        } else if progress >= 1 {
            place(title: destinationFrames.title, accessory: destinationFrames.accessory, in: destination, progress: 1)
            source.isAccessibilityElement = false
            releasePresentation()
        } else {
            guard let surface = acquireSurface() else { return }
            let frames = plan.frames(at: offset)
            place(title: surface.convert(frames.title, from: nav.view),
                  accessory: surface.convert(frames.accessory, from: nav.view), in: canvas, progress: progress)
            source.isAccessibilityElement = configuration.movesTitle
            updateClip(page: owner.view, other: nil, in: surface)
        }
        restingFrames = frames(in: owner.view)
        restingFont = titleLabel.font
    }

    private func renderCrossfade(_ fraction: CGFloat) {
        let label = fadeTitle ?? UILabel()
        if fadeTitle == nil {
            showingCompact = progress >= 0.5
            label.accessibilityTraits = .header
            label.alpha = showingCompact ? 1 : 0
            titleLabel.alpha = 1 - label.alpha
            subtitleLabel.alpha = titleLabel.alpha
            destination.addSubview(label)
            fadeTitle = label
            releasePresentation()
        }
        putTitle(in: source, frame: sourceFrames.title, progress: 0)
        putAccessory(in: source, frame: sourceFrames.accessory)
        source.isAccessibilityElement = false
        label.text = configuration.title
        label.font = compactFont
        label.numberOfLines = compactTitleLines
        label.textAlignment = titleLabel.textAlignment
        label.frame = destinationFrames.title

        // A small dead band prevents repeated reversals near the midpoint.
        // Finish both animations even when the finger stops or the bar is away.
        let compact = fraction >= (showingCompact ? 0.44 : 0.56)
        titleLabel.isAccessibilityElement = !compact
        label.isAccessibilityElement = compact
        if compact != showingCompact {
            showingCompact = compact
            fading = true
            UIView.animate(withDuration: 0.16, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
                self.titleLabel.alpha = compact ? 0 : 1
                self.subtitleLabel.alpha = compact ? 0 : 1
                label.alpha = compact ? 1 : 0
            } completion: { [weak self, weak label] finished in
                guard finished, let self, let label, self.fadeTitle === label else { return }
                self.fading = false
                if !self.showingCompact && self.scroll.offset <= 0 { self.refresh() }
            }
        }
        progress = compact ? 1 : 0
    }

    private func endCrossfade() {
        guard let fadeTitle else { return }
        fadeTitle.removeFromSuperview()
        self.fadeTitle = nil
        fading = false
        titleLabel.layer.removeAnimation(forKey: "opacity")
        subtitleLabel.layer.removeAnimation(forKey: "opacity")
        titleLabel.alpha = 1
        titleLabel.isAccessibilityElement = true
    }

    private func leavePresentation() {
        if fadeTitle != nil, progress >= 1 {
            place(title: destinationFrames.title, accessory: destinationFrames.accessory, in: destination, progress: 1)
        }
        endCrossfade()
        // A settled title belongs to its navigation item even outside the window.
        if progress < 1 || owner?.navigationItem.titleView !== destination { restoreInline() }
        releasePresentation()
    }

    private func restoreInline() {
        putTitle(in: source, frame: sourceFrames.title, progress: 0)
        putAccessory(in: source, frame: sourceFrames.accessory)
        source.isAccessibilityElement = false
        subtitleLabel.alpha = 1
    }

    private func place(title: CGRect, accessory image: CGRect, in container: UIView, progress: CGFloat) {
        let configuration = navigation?.configuration ?? configuration
        UIView.performWithoutAnimation {
            putTitle(in: configuration.movesTitle ? container : source,
                     frame: configuration.movesTitle ? title : sourceFrames.title,
                     progress: configuration.movesTitle ? progress : 0)
            putAccessory(in: configuration.movesAccessory ? container : source,
                         frame: configuration.movesAccessory ? image : sourceFrames.accessory)
        }
    }

    private func putTitle(in container: UIView, frame: CGRect, progress: CGFloat) {
        if let customTitle {
            putHostedView(customTitle, size: sourceFrames.title.size, in: container, frame: frame)
        } else {
            if titleLabel.superview !== container { container.addSubview(titleLabel) }
            if progress >= 1 {
                titleLabel.font = compactFont
            } else if progress <= 0 {
                titleLabel.font = expandedFont
            } else {
                let size = expandedFont.pointSize + (compactFont.pointSize - expandedFont.pointSize) * progress
                titleLabel.font = expandedFont.withSize(size)
            }
            titleLabel.numberOfLines = progress >= 1 ? compactTitleLines : 2
            var fitted = frame
            if progress > 0 && progress < 1,
               sourceFrames.title.height < expandedFont.lineHeight * 1.5,
               destinationFrames.title.height < compactFont.lineHeight * 1.5 {
                // Optical sizing and pixel rounding make intermediate glyph widths
                // nonlinear. Preserve the aligned edge and allow one line to fit.
                titleLabel.numberOfLines = 1
                let width = ceil(titleLabel.intrinsicContentSize.width)
                let extra = max(0, width - frame.width)
                fitted.size.width += extra
                if titleLabel.textAlignment == .center { fitted.origin.x -= extra / 2 }
                if titleLabel.textAlignment == .right { fitted.origin.x -= extra }
            }
            titleLabel.frame = fitted
        }
        guard progress > 0.5, navigationSubtitleSize.height > 0 else {
            navigationSubtitleLabel.removeFromSuperview()
            return
        }
        if navigationSubtitleLabel.superview !== container { container.addSubview(navigationSubtitleLabel) }
        navigationSubtitleLabel.alpha = 2 * progress - 1
        navigationSubtitleLabel.frame = CGRect(x: frame.midX - navigationSubtitleSize.width / 2, y: frame.maxY,
                                               width: navigationSubtitleSize.width, height: navigationSubtitleSize.height)
    }

    private func putAccessory(in container: UIView, frame: CGRect) {
        guard (navigation?.configuration ?? configuration).hasAccessory else { accessory.view.isHidden = true; return }
        accessory.view.isHidden = false
        putHostedView(accessory, size: navigation?.accessorySize ?? sourceFrames.accessory.size, in: container, frame: frame)
    }

    private func putHostedView(_ host: UIViewController, size: CGSize, in container: UIView, frame: CGRect) {
        let parent: UIViewController? = container === source ? self : nil
        let changesParent = host.parent !== parent
        if changesParent {
            // The header controller's view contains only the expanded source.
            // Its child cannot remain contained here while its view lives under
            // the navigation controller. Retain the host, end containment before
            // moving out, and restore containment before inserting it back inline.
            if host.parent != nil { host.willMove(toParent: nil) }
            host.view.removeFromSuperview()
            if host.parent != nil { host.removeFromParent() }
            parent?.addChild(host)
        }
        if host.view.superview !== container { container.addSubview(host.view) }
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.center = CGPoint(x: frame.midX, y: frame.midY)
        let scale = size.width > 0 && size.height > 0 ? min(frame.width / size.width, frame.height / size.height) : 1
        host.view.transform = CGAffineTransform(scaleX: scale, y: scale)
        if changesParent, let parent { host.didMove(toParent: parent) }
    }

    private func acquireSurface() -> PresentationLayer? {
        guard let container = owner?.navigationController?.view, container.window != nil,
              owner?.viewIfLoaded?.window === container.window else { return nil }
        let layer = surface ?? PresentationLayer.acquire(in: container)
        surface = layer
        canvas.isHidden = false
        canvas.frame = layer.bounds
        canvas.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        layer.install(.init(view: canvas, isInteractive: false, dismissal: [], dismiss: {}), id: entryID)
        return layer
    }

    private func releasePresentation() {
        surface?.remove(id: entryID)
        surface = nil
    }

    private func frames(in view: UIView) -> CollapsingHeaderLayout.Frames {
        let title = customTitle?.view ?? titleLabel
        return .init(title: PresentationNavigation.convert(title.bounds, from: title, to: view),
                     accessory: PresentationNavigation.convert(accessory.view.bounds, from: accessory.view, to: view))
    }

    private func beginNavigationIfNeeded() {
        guard navigation == nil, let owner, let coordinator = owner.transitionCoordinator,
              !completedTransitions.contains(coordinator as AnyObject),
              let from = coordinator.viewController(forKey: .from), let to = coordinator.viewController(forKey: .to) else { return }
        let leaving = PresentationNavigation.contains(owner, in: from)
        let arriving = PresentationNavigation.contains(owner, in: to)
        guard leaving || arriving else { return }
        if fadeTitle != nil {
            endCrossfade()
            if progress >= 1 {
                place(title: destinationFrames.title, accessory: destinationFrames.accessory, in: destination, progress: 1)
            } else { restoreInline() }
        }
        let page = owner.view!
        let captured = restingFrames ?? frames(in: page)
        let record = Navigation(coordinator: coordinator, page: page,
                                other: coordinator.view(forKey: leaving ? .to : .from), frames: captured,
                                font: restingFont ?? titleLabel.font, floats: progress > 0 && progress < 1,
                                configuration: configuration, accessorySize: sourceFrames.accessory.size)
        navigation = record
        navigationGeneration += 1
        let generation = navigationGeneration
        // The surface is outside UIKit's transition container, within this navigation controller.
        coordinator.animateAlongsideTransition(in: owner.navigationController?.view ?? page, animation: nil) { [weak self] _ in
            self?.finishNavigation(generation: generation)
        }
        startSampling()
        refresh()
    }

    private func renderNavigation(_ navigation: Navigation) {
        if !navigation.floats {
            _ = measure(width: source.bounds.width > 0 ? source.bounds.width : nil)
            subtitleLabel.frame = subtitleFrame
            if let nav = owner?.navigationController, owner?.navigationItem.titleView === destination {
                measureDestination(in: nav)
            }
            if progress >= 1 {
                place(title: destinationFrames.title, accessory: destinationFrames.accessory, in: destination, progress: 1)
                subtitleLabel.alpha = 0
            } else { restoreInline() }
            return
        }
        guard let page = navigation.page, let surface = acquireSurface(), page.window === surface.window else {
            canvas.isHidden = true
            return
        }
        canvas.isHidden = false
        let title = PresentationNavigation.convert(navigation.frames.title, from: page, to: surface)
        let image = PresentationNavigation.convert(navigation.frames.accessory, from: page, to: surface)
        guard PresentationGeometry.isUsable(title) || !navigation.configuration.movesTitle else { return }
        place(title: title, accessory: image, in: canvas, progress: progress)
        titleLabel.font = navigation.font
        source.isAccessibilityElement = navigation.configuration.movesTitle
        updateClip(page: page, other: navigation.other, in: surface)
    }

    private func updateClip(page: UIView, other: UIView?, in surface: UIView) {
        var visible = PresentationNavigation.convert(page.bounds, from: page, to: surface)
        // A page can begin below the bar. Its header also owns that page's title region.
        visible.size.height += max(0, visible.minY - surface.bounds.minY)
        visible.origin.y = min(visible.minY, surface.bounds.minY)
        let region = visible.intersection(surface.bounds)
        let path = UIBezierPath(rect: region.isNull ? .zero : region)
        if let other, other.window === page.window, PresentationNavigation.isAbove(other, page) {
            var covering = PresentationNavigation.convert(other.bounds, from: other, to: surface)
            covering.size.height += max(0, covering.minY - surface.bounds.minY)
            covering.origin.y = min(covering.minY, surface.bounds.minY)
            let overlap = region.intersection(covering)
            if !overlap.isNull { path.append(UIBezierPath(rect: overlap)) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clipping.frame = canvas.bounds
        clipping.path = path.cgPath
        CATransaction.commit()
        var opacity: Float = 1
        var ancestor: UIView? = page
        while let view = ancestor, view !== surface.superview {
            opacity *= view.layer.presentation()?.opacity ?? view.layer.opacity
            ancestor = view.superview
        }
        canvas.alpha = CGFloat(opacity)
    }

    private func finishNavigation(generation: Int) {
        guard let navigation, generation == navigationGeneration else { return }
        completedTransitions.add(navigation.coordinator as AnyObject)
        self.navigation = nil
        applyConfiguration()
        refresh()
        displayLink.stop()
        scheduleAttachment()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        attach(appearing: true)
        scheduleAttachment()
    }

    override func viewWillDisappear(_ animated: Bool) {
        beginNavigationIfNeeded()
        scheduleAttachment()
        super.viewWillDisappear(animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        finishNavigation(generation: navigationGeneration)
        scheduleAttachment()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard navigation == nil else { return }
        if isAwaitingSource { refresh() } else { leavePresentation() }
        displayLink.stop()
    }

    private func releaseOwner() {
        navigationGeneration += 1
        navigation = nil
        displayLink.stop()
        scroll.detach()
        barObservations.removeAll()
        observedBar = nil
        subtitleObservation = nil
        endCrossfade()
        restingBar = nil
        restingTitleY = nil
        lastTitleSlot = .null
        restoreInline()
        releasePresentation()
        if let owner {
            let item = owner.navigationItem
            if item.titleView === destination {
                item.titleView = priorTitleView
                if item.title == installedTitle { item.title = priorTitle }
                if item.largeTitleDisplayMode == .never { item.largeTitleDisplayMode = priorLargeTitleMode }
            }
            if CollapsingHeaderOwners.screens.object(forKey: owner) === self { CollapsingHeaderOwners.screens.removeObject(forKey: owner) }
        }
        hasInlineLeadingAction = false
        nativeAnchor = nil
        anchorGeometry = nil
        leading = false
        needsMeasurement = true
        owner = nil
        priorTitleView = nil
        priorTitle = nil
        installedTitle = nil
        restingFrames = nil
        restingFont = nil
        progress = 0
        layout = nil
    }

    func detach() {
        guard !dismantled else { return }
        dismantled = true
        endSourceLease()
        releaseOwner()
        accessory.onSizeChange = nil
        customTitle?.onSizeChange = nil
        destination.onLayout = nil
        source.windowChanged = nil
        source.layoutChanged = nil
    }
}
#endif
