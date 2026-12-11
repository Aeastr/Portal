#if canImport(UIKit)
import SwiftUI
import UIKit

@available(iOS 18.0, *)
@MainActor
private enum CollapsingHeaderOwners {
    static let screens = NSMapTable<UIViewController, AnyObject>(keyOptions: .weakMemory, valueOptions: .weakMemory)
}

@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderDestinationView: UIView {
    var preferredSize = CGSize.zero {
        didSet { if preferredSize != oldValue { invalidateIntrinsicContentSize() } }
    }
    var onLayout: (() -> Void)?
    override var intrinsicContentSize: CGSize { preferredSize }
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: min(size.width, preferredSize.width), height: min(size.height, preferredSize.height))
    }
    override func layoutSubviews() { super.layoutSubviews(); onLayout?() }
    override func didMoveToWindow() { super.didMoveToWindow(); onLayout?() }
}

/// Owns one live accessory and one title. Only their parent and geometry change.
@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderController<Accessory: View>: UIViewController {
    let source = PresentationAnchorView()
    let titleLabel = UILabel()
    let subtitleLabel = UILabel()
    let destination = CollapsingHeaderDestinationView()
    let accessory: UIHostingController<HostedContentRoot<Accessory>>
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
    private var destinationFrames = CollapsingHeaderLayout.Frames(title: .zero, accessory: .zero)
    private var layout: CollapsingHeaderLayout?
    private var expandedFont = UIFont.preferredFont(forTextStyle: .title1)
    private var compactFont = UIFont.preferredFont(forTextStyle: .headline)
    private var subtitleFont = UIFont.preferredFont(forTextStyle: .subheadline)
    private var priorTitleView: UIView?
    private var priorTitle: String?
    private var priorLargeTitleMode: UINavigationItem.LargeTitleDisplayMode = .automatic
    private var installedTitle: String?
    private var attachmentPending = false
    private var refreshing = false
    private var dismantled = false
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
        accessory = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func loadView() {
        view = source
        source.backgroundColor = .clear
        source.windowChanged = { [weak self] in self?.scheduleAttachment() }
        source.layoutChanged = { [weak self] in self?.refresh() }
        titleLabel.textAlignment = .center
        titleLabel.textColor = .label
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.accessibilityTraits = .header
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.textColor = .secondaryLabel
        source.addSubview(titleLabel)
        source.addSubview(subtitleLabel)
        addChild(accessory)
        accessory.safeAreaRegions = []
        accessory.sizingOptions = [.preferredContentSize]
        accessory.view.backgroundColor = .clear
        source.addSubview(accessory.view)
        accessory.didMove(toParent: self)
        canvas.isUserInteractionEnabled = false
        canvas.accessibilityElementsHidden = true
        canvas.layer.mask = clipping
        clipping.fillRule = .evenOdd
        destination.onLayout = { [weak self] in self?.scheduleAttachment() }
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

    private func applyConfiguration() {
        needsMeasurement = true
        titleLabel.text = configuration.title
        subtitleLabel.text = configuration.subtitle
        source.accessibilityLabel = configuration.title
        source.accessibilityTraits = .header
        let categories: [ContentSizeCategory: UIContentSizeCategory] = [
            .extraSmall: .extraSmall, .small: .small, .medium: .medium, .large: .large,
            .extraLarge: .extraLarge, .extraExtraLarge: .extraExtraLarge,
            .extraExtraExtraLarge: .extraExtraExtraLarge, .accessibilityMedium: .accessibilityMedium,
            .accessibilityLarge: .accessibilityLarge, .accessibilityExtraLarge: .accessibilityExtraLarge,
            .accessibilityExtraExtraLarge: .accessibilityExtraExtraLarge,
            .accessibilityExtraExtraExtraLarge: .accessibilityExtraExtraExtraLarge
        ]
        let traits = UITraitCollection(preferredContentSizeCategory: categories[environment.sizeCategory] ?? .large)
        let font = UIFont.preferredFont(forTextStyle: .title1, compatibleWith: traits)
        expandedFont = .systemFont(ofSize: font.pointSize, weight: .semibold)
        compactFont = .preferredFont(forTextStyle: .headline, compatibleWith: traits)
        subtitleFont = .preferredFont(forTextStyle: .subheadline, compatibleWith: traits)
        subtitleLabel.font = subtitleFont
        if let owner, owner.navigationItem.titleView === destination {
            owner.navigationItem.title = configuration.title
            installedTitle = configuration.title
        }
    }

    func measure(width proposed: CGFloat?) -> CGSize {
        loadViewIfNeeded()
        let width = max(1, proposed.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 320)
        if !needsMeasurement, measuredSize.width == width { return measuredSize }
        let available = max(1, width - 32)
        let imageSize: CGSize
        if configuration.hasAccessory {
            let measured = accessory.sizeThatFits(in: CGSize(width: available, height: UIView.layoutFittingExpandedSize.height))
            imageSize = CGSize(width: min(available, max(0, measured.width)), height: max(0, measured.height))
        } else { imageSize = .zero }
        sourceFrames.accessory = CGRect(x: (width - imageSize.width) / 2, y: 0, width: imageSize.width, height: imageSize.height)
        let titleSize = textSize(configuration.title, font: expandedFont, width: available, lines: 2)
        sourceFrames.title = CGRect(x: (width - titleSize.width) / 2,
                                    y: imageSize.height > 0 ? imageSize.height + 12 : 0, width: titleSize.width, height: titleSize.height)
        let subtitleSize = textSize(configuration.subtitle ?? "", font: subtitleFont, width: available, lines: 0)
        subtitleFrame = CGRect(x: (width - subtitleSize.width) / 2,
                               y: sourceFrames.title.maxY + (subtitleSize.height > 0 ? 4 : 0), width: subtitleSize.width, height: subtitleSize.height)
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

    private func attach() {
        guard source.window != nil, let screen = PresentationNavigation.screen(containing: self),
              let scrollView = CollapsingHeaderScrollObserver.containing(source) else {
            if source.window == nil, navigation == nil {
                releasePresentation()
                scroll.detach()
            } else if source.window != nil, navigation == nil {
                releaseOwner()
            }
            return
        }
        if owner !== screen {
            releaseOwner()
            if let other = CollapsingHeaderOwners.screens.object(forKey: screen), other !== self { return }
            CollapsingHeaderOwners.screens.setObject(self, forKey: screen)
            owner = screen
            let item = screen.navigationItem
            priorTitleView = item.titleView
            priorTitle = item.title
            priorLargeTitleMode = item.largeTitleDisplayMode
            item.titleView = destination
            item.title = configuration.title
            installedTitle = configuration.title
            item.largeTitleDisplayMode = .never
        }
        // SwiftUI may clear the title area while rebuilding toolbar metadata.
        // Reattach an empty slot, but preserve an explicitly installed replacement.
        if screen.navigationItem.titleView == nil {
            screen.navigationItem.titleView = destination
            screen.navigationItem.title = configuration.title
            installedTitle = configuration.title
            screen.navigationItem.largeTitleDisplayMode = .never
        }
        scroll.attach(to: scrollView)
        beginNavigationIfNeeded()
    }

    private func measureDestination(in navigation: UINavigationController) {
        let height = max(1, navigation.navigationBar.bounds.height - 8)
        if compactFont.lineHeight > height {
            compactFont = compactFont.withSize(compactFont.pointSize * height / compactFont.lineHeight)
        }
        let titleSize = configuration.movesTitle
            ? textSize(configuration.title, font: compactFont, width: 10_000, lines: 1) : .zero
        var imageSize = CGSize.zero
        if configuration.movesAccessory, sourceFrames.accessory.width > 0, sourceFrames.accessory.height > 0 {
            let limit = configuration.layout == .vertical && configuration.movesTitle
                ? max(1, height - titleSize.height - 2) : min(height, 25 * compactFont.pointSize / 17)
            let scale = min(limit / sourceFrames.accessory.width, limit / sourceFrames.accessory.height)
            imageSize = CGSize(width: sourceFrames.accessory.width * scale, height: sourceFrames.accessory.height * scale)
        }
        let both = configuration.movesTitle && configuration.movesAccessory
        let horizontal = configuration.layout == .horizontal
        let gap: CGFloat = both ? (horizontal ? 8 : 2) : 0
        let natural = CGSize(width: horizontal ? titleSize.width + imageSize.width + gap : max(titleSize.width, imageSize.width),
                             height: horizontal ? max(titleSize.height, imageSize.height) : titleSize.height + imageSize.height + gap)
        let preferred = CGSize(width: min(natural.width, max(1, navigation.navigationBar.bounds.width - 32)),
                               height: min(natural.height, height))
        if destination.preferredSize != preferred {
            destination.preferredSize = preferred
            if destination.bounds.isEmpty { destination.bounds.size = preferred }
            navigation.navigationBar.setNeedsLayout()
        }
        let width = destination.bounds.width > 0 ? destination.bounds.width : destination.preferredSize.width
        let actualHeight = destination.bounds.height > 0 ? destination.bounds.height : destination.preferredSize.height
        let titleWidth = min(titleSize.width, max(0, width - (horizontal ? imageSize.width + gap : 0)))
        let rtl = environment.layoutDirection == .rightToLeft
        if horizontal {
            let total = titleWidth + imageSize.width + gap
            let origin = (width - total) / 2
            destinationFrames.accessory = CGRect(x: rtl ? origin + titleWidth + gap : origin,
                                                 y: (actualHeight - imageSize.height) / 2, width: imageSize.width, height: imageSize.height)
            destinationFrames.title = CGRect(x: rtl ? origin : origin + imageSize.width + gap,
                                             y: (actualHeight - titleSize.height) / 2, width: titleWidth, height: titleSize.height)
        } else {
            let origin = (actualHeight - natural.height) / 2
            destinationFrames.accessory = CGRect(x: (width - imageSize.width) / 2, y: origin,
                                                 width: imageSize.width, height: imageSize.height)
            destinationFrames.title = CGRect(x: (width - titleWidth) / 2, y: origin + imageSize.height + gap,
                                             width: titleWidth, height: titleSize.height)
        }
    }

    private func offsetChanged() {
        let offset = scroll.offset
        if abs(offset - lastOffset) > 0.1 { towardEnd = offset > lastOffset }
        lastOffset = offset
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

    private func refresh() {
        guard isViewLoaded, !refreshing, !dismantled else { return }
        refreshing = true
        defer { refreshing = false }
        if let navigation { renderNavigation(navigation); return }
        _ = measure(width: source.bounds.width > 0 ? source.bounds.width : nil)
        subtitleLabel.frame = subtitleFrame
        guard let owner, let nav = owner.navigationController,
              nav.topViewController === owner, source.window != nil,
              owner.viewIfLoaded?.window === source.window,
              owner.navigationItem.titleView === destination else {
            restoreInline()
            releasePresentation()
            return
        }
        measureDestination(in: nav)
        guard destination.window === source.window, destination.bounds.width > 0,
              scroll.scrollView != nil else {
            restoreInline()
            releasePresentation()
            progress = 0
            return
        }
        let offset = scroll.offset
        let expanded = CollapsingHeaderLayout.Frames(
            title: source.convert(sourceFrames.title, to: nav.view).offsetBy(dx: 0, dy: offset),
            accessory: source.convert(sourceFrames.accessory, to: nav.view).offsetBy(dx: 0, dy: offset))
        let compact = CollapsingHeaderLayout.Frames(title: destination.convert(destinationFrames.title, to: nav.view),
                                                    accessory: destination.convert(destinationFrames.accessory, to: nav.view))
        let plan = CollapsingHeaderLayout(expanded: expanded, compact: compact,
                                          movesTitle: configuration.movesTitle, movesAccessory: configuration.movesAccessory,
                                          toolbarBottom: nav.navigationBar.convert(nav.navigationBar.bounds, to: nav.view).maxY,
                                          gap: configuration.layout == .horizontal ? 8 : 2)
        layout = plan
        progress = plan.progress(at: offset)
        subtitleLabel.alpha = 1 - progress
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

    private func restoreInline() {
        titleLabel.font = expandedFont
        titleLabel.numberOfLines = 2
        if titleLabel.superview !== source { source.addSubview(titleLabel) }
        titleLabel.frame = sourceFrames.title
        putAccessory(in: source, frame: sourceFrames.accessory)
        source.isAccessibilityElement = false
        subtitleLabel.alpha = 1
    }

    private func place(title: CGRect, accessory image: CGRect, in container: UIView, progress: CGFloat) {
        let configuration = navigation?.configuration ?? configuration
        UIView.performWithoutAnimation {
            if configuration.movesTitle {
                if titleLabel.superview !== container { container.addSubview(titleLabel) }
                titleLabel.font = expandedFont.withSize(expandedFont.pointSize + (compactFont.pointSize - expandedFont.pointSize) * progress)
                titleLabel.numberOfLines = progress >= 1 ? 1 : 2
                titleLabel.frame = title
            } else {
                if titleLabel.superview !== source { source.addSubview(titleLabel) }
                titleLabel.font = expandedFont
                titleLabel.numberOfLines = 2
                titleLabel.frame = sourceFrames.title
            }
            putAccessory(in: configuration.movesAccessory ? container : source,
                         frame: configuration.movesAccessory ? image : sourceFrames.accessory)
        }
    }

    private func putAccessory(in container: UIView, frame: CGRect) {
        guard (navigation?.configuration ?? configuration).hasAccessory else { accessory.view.isHidden = true; return }
        accessory.view.isHidden = false
        if accessory.view.superview !== container { container.addSubview(accessory.view) }
        let size = navigation?.accessorySize ?? sourceFrames.accessory.size
        accessory.view.bounds = CGRect(origin: .zero, size: size)
        accessory.view.center = CGPoint(x: frame.midX, y: frame.midY)
        let scale = size.width > 0 && size.height > 0 ? min(frame.width / size.width, frame.height / size.height) : 1
        accessory.view.transform = CGAffineTransform(scaleX: scale, y: scale)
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
        .init(title: PresentationNavigation.convert(titleLabel.bounds, from: titleLabel, to: view),
              accessory: PresentationNavigation.convert(accessory.view.bounds, from: accessory.view, to: view))
    }

    private func beginNavigationIfNeeded() {
        guard navigation == nil, let owner, let coordinator = owner.transitionCoordinator,
              !completedTransitions.contains(coordinator as AnyObject),
              let from = coordinator.viewController(forKey: .from), let to = coordinator.viewController(forKey: .to) else { return }
        let leaving = PresentationNavigation.contains(owner, in: from)
        let arriving = PresentationNavigation.contains(owner, in: to)
        guard leaving || arriving else { return }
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
            if progress >= 1, let nav = owner?.navigationController {
                measureDestination(in: nav)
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
        attach()
        beginNavigationIfNeeded()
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
        if navigation == nil { restoreInline(); releasePresentation(); displayLink.stop() }
    }

    override func preferredContentSizeDidChange(forChildContentContainer container: any UIContentContainer) {
        super.preferredContentSizeDidChange(forChildContentContainer: container)
        needsMeasurement = true
        onSizeChange?()
        scheduleAttachment()
    }

    private func releaseOwner() {
        navigationGeneration += 1
        navigation = nil
        displayLink.stop()
        scroll.detach()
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
        dismantled = true
        navigationGeneration += 1
        navigation = nil
        displayLink.stop()
        scroll.detach()
        releaseOwner()
        destination.onLayout = nil
        source.windowChanged = nil
        source.layoutChanged = nil
    }
}
#endif
