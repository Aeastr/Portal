#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 18.0, *)
@MainActor
final class CollapsingHeaderControllerTests: XCTestCase {
    func testScrollObservationIncludesProgrammaticOffsetsWithoutChangingDelegate() {
        let scrollView = UIScrollView()
        let delegate = Delegate()
        scrollView.delegate = delegate
        let observer = CollapsingHeaderScrollObserver()
        var samples: [CGFloat] = []
        observer.onChange = { samples.append(observer.offset) }
        observer.attach(to: scrollView)
        scrollView.contentOffset.y = 150
        scrollView.contentOffset.y = 70
        XCTAssertEqual(samples.suffix(2), [150, 70])
        XCTAssertTrue(scrollView.delegate === delegate)
        observer.detach()
        scrollView.contentOffset.y = 90
        XCTAssertEqual(samples.last, 70)
    }

    func testScrollDiscoveryUsesContainingScrollInsteadOfSibling() {
        let root = UIView()
        let sibling = UIScrollView()
        let containing = UIScrollView()
        let inner = UIView()
        root.addSubview(sibling)
        root.addSubview(containing)
        containing.addSubview(inner)
        XCTAssertTrue(CollapsingHeaderScrollObserver.containing(inner) === containing)
        XCTAssertNil(CollapsingHeaderScrollObserver.containing(root))
    }

    func testNavigationSurfaceBelongsToContainerAndDoesNotCoverWindowSiblings() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let navigation = UIView(frame: window.bounds)
        let sheet = UIView(frame: CGRect(x: 0, y: 100, width: 400, height: 700))
        window.addSubview(navigation)
        window.addSubview(sheet)
        let surface = PresentationLayer.acquire(in: navigation)
        let id = UUID()
        surface.install(.init(view: UIView(), isInteractive: false, dismissal: [], dismiss: {}), id: id)
        XCTAssertTrue(surface.superview === navigation)
        XCTAssertTrue(window.subviews.last === sheet)
        XCTAssertNil(surface.hitTest(.zero, with: nil))
        surface.remove(id: id)
        XCTAssertNil(surface.superview)
    }

    func testScreenResolutionKeepsIndependentNavigationStacksSeparate() {
        let first = UIViewController(), second = UIViewController()
        let firstNavigation = UINavigationController(rootViewController: first)
        let secondNavigation = UINavigationController(rootViewController: second)
        let firstChild = UIViewController(), secondChild = UIViewController()
        first.addChild(firstChild)
        second.addChild(secondChild)
        XCTAssertTrue(PresentationNavigation.screen(containing: firstChild) === first)
        XCTAssertTrue(PresentationNavigation.screen(containing: secondChild) === second)
        XCTAssertFalse(PresentationNavigation.contains(firstChild, in: secondNavigation))
        XCTAssertTrue(PresentationNavigation.contains(firstChild, in: firstNavigation))
    }

    func testOcclusionUsesActualSiblingOrder() {
        let root = UIView(), first = UIView(), second = UIView(), child = UIView()
        root.addSubview(first)
        root.addSubview(second)
        first.addSubview(child)
        XCTAssertTrue(PresentationNavigation.isAbove(second, child))
        XCTAssertFalse(PresentationNavigation.isAbove(first, second))
        root.bringSubviewToFront(first)
        XCTAssertTrue(PresentationNavigation.isAbove(first, second))
    }

    func testHeaderMeasuresImageEvenWhenOnlyTitleCollapses() {
        let configuration = CollapsingHeaderConfiguration(title: "Photos", subtitle: "Collection",
                                                          compact: .title, layout: .horizontal, snapping: .none, hasAccessory: true)
        let controller = CollapsingHeaderController(configuration: configuration,
                                                    content: HostedContentRoot(content: Color.blue.frame(width: 64, height: 64), environment: EnvironmentValues()))
        let size = controller.measure(width: 360)
        XCTAssertGreaterThan(size.height, 64 + 12 + 30)
        XCTAssertEqual(size.width, 360)
        let original = controller.accessory
        controller.configure(configuration: configuration,
                             content: HostedContentRoot(content: Color.blue.frame(width: 64, height: 64), environment: EnvironmentValues()))
        XCTAssertTrue(controller.accessory === original)
        controller.configure(configuration: configuration,
                             content: HostedContentRoot(content: Color.blue.frame(width: 64, height: 144), environment: EnvironmentValues()))
        XCTAssertEqual(controller.measure(width: 360).height - size.height, 80, accuracy: 0.5)
        controller.detach()
    }

    func testCancelledNavigationKeepsHalfCollapsedArrangementAndIgnoresOldCompletion() async throws {
        let scene = Scene()
        await scene.attach()
        try scene.collapsePartway()
        let progress = scene.header.progress
        let offset = scene.scrollView.contentOffset
        let title = scene.header.titleLabel.convert(scene.header.titleLabel.bounds, to: scene.page.view)
        let host = scene.header.accessory
        let transition = Coordinator(from: scene.page, to: UIViewController())
        scene.page.currentTransition = transition
        scene.header.viewWillDisappear(true)
        scene.page.view.transform = CGAffineTransform(translationX: -80, y: 0)
        scene.header.source.layoutChanged?()
        XCTAssertEqual(scene.header.progress, progress)
        XCTAssertTrue(scene.header.accessory === host)
        scene.page.view.transform = .identity
        transition.complete(cancelled: true)
        await scene.drain()
        XCTAssertEqual(scene.header.progress, progress, accuracy: 0.001)
        XCTAssertEqual(scene.scrollView.contentOffset, offset)
        XCTAssertEqual(scene.header.titleLabel.convert(scene.header.titleLabel.bounds, to: scene.page.view).midY,
                       title.midY, accuracy: 0.5)
        XCTAssertTrue(scene.header.accessory === host)
        // UIKit can expose a finished coordinator briefly after cancellation.
        scene.header.scheduleAttachment()
        await scene.drain()
        XCTAssertEqual(transition.registrations, 1)
        scene.header.detach()
        transition.complete(cancelled: false)
        XCTAssertNil(scene.header.owner)
        XCTAssertNil(scene.header.scroll.scrollView)
    }

    func testCompletedPushReleasesPageOverlay() async throws {
        let scene = Scene()
        await scene.attach()
        try scene.collapsePartway()
        let next = UIViewController()
        let transition = Coordinator(from: scene.page, to: next)
        scene.page.currentTransition = transition
        scene.header.viewWillDisappear(true)
        scene.navigation.setViewControllers([scene.page, next], animated: false)
        transition.complete(cancelled: false)
        await scene.drain()
        XCTAssertTrue(scene.header.titleLabel.superview === scene.header.source)
        XCTAssertTrue(scene.navigation.view.subviews.compactMap { $0 as? PresentationLayer }.isEmpty)
        scene.header.detach()
    }

    func testDetachingRestoresOnlyTheNavigationItemItStillOwns() async {
        let first = Scene()
        await first.attach()
        XCTAssertTrue(first.page.navigationItem.titleView === first.header.destination)
        first.header.detach()
        XCTAssertTrue(first.page.navigationItem.titleView === first.priorTitle)
        XCTAssertEqual(first.page.navigationItem.title, "Original")

        let second = Scene()
        await second.attach()
        let replacement = UIView()
        second.page.navigationItem.titleView = replacement
        second.header.detach()
        XCTAssertTrue(second.page.navigationItem.titleView === replacement)
    }

    func testToolbarRebuildReattachesEmptyTitleSlotWithoutTakingOverReplacement() async {
        let scene = Scene()
        await scene.attach()
        scene.page.navigationItem.titleView = nil
        scene.header.scheduleAttachment()
        await scene.drain()
        XCTAssertTrue(scene.page.navigationItem.titleView === scene.header.destination)
        let replacement = UIView()
        scene.page.navigationItem.titleView = replacement
        scene.header.scheduleAttachment()
        await scene.drain()
        XCTAssertTrue(scene.page.navigationItem.titleView === replacement)
        scene.header.detach()
    }

    @MainActor
    private final class Scene {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let page = Page()
        let navigation: UINavigationController
        let scrollView = UIScrollView()
        let priorTitle = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 24))
        let header: CollapsingHeaderController<AnyView>

        init() {
            navigation = UINavigationController(rootViewController: page)
            header = CollapsingHeaderController(configuration: .init(title: "Photos", subtitle: "Collection",
                                                                     compact: .titleAndAccessory, layout: .horizontal, snapping: .none, hasAccessory: true),
                content: HostedContentRoot(content: AnyView(Color.blue.frame(width: 64, height: 64)), environment: EnvironmentValues()))
            page.navigationItem.titleView = priorTitle
            page.navigationItem.title = "Original"
            window.rootViewController = navigation
            window.isHidden = false
            navigation.view.frame = window.bounds
            navigation.view.layoutIfNeeded()
            scrollView.frame = page.view.bounds
            scrollView.contentSize = CGSize(width: 390, height: 2400)
            page.view.addSubview(scrollView)
            page.addChild(header)
            scrollView.addSubview(header.view)
            header.view.frame = CGRect(origin: CGPoint(x: 0, y: 120), size: header.measure(width: 390))
            header.didMove(toParent: page)
        }

        func attach() async {
            header.scheduleAttachment()
            await drain()
            navigation.navigationBar.setNeedsLayout()
            navigation.navigationBar.layoutIfNeeded()
            header.source.setNeedsLayout()
            header.source.layoutIfNeeded()
            await drain()
        }

        func drain() async {
            for _ in 0..<3 { await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            } }
        }

        func collapsePartway() throws {
            for y in stride(from: 0, through: 400, by: 4) {
                scrollView.contentOffset.y = CGFloat(y)
                if header.progress > 0.35 && header.progress < 0.65 { return }
            }
            XCTFail("Expected a measured intermediate header arrangement")
            throw NSError(domain: "HeaderFixture", code: 1)
        }
    }

    private final class Page: UIViewController {
        var currentTransition: (any UIViewControllerTransitionCoordinator)?
        override var transitionCoordinator: (any UIViewControllerTransitionCoordinator)? { currentTransition }
    }

    @MainActor
    private final class Coordinator: NSObject, UIViewControllerTransitionCoordinator {
        let from: UIViewController
        let to: UIViewController
        let containerView = UIView()
        let isAnimated = true
        let presentationStyle = UIModalPresentationStyle.none
        let initiallyInteractive = true
        let isInterruptible = true
        var isInteractive = true
        var isCancelled = false
        let transitionDuration = 0.35
        var percentComplete: CGFloat = 0.5
        let completionVelocity: CGFloat = 1
        let completionCurve = UIView.AnimationCurve.easeInOut
        let targetTransform = CGAffineTransform.identity
        private(set) var registrations = 0
        private var completions: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []

        init(from: UIViewController, to: UIViewController) { self.from = from; self.to = to }
        func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                     completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
            registrations += 1
            if let completion { completions.append(completion) }
            return true
        }
        func animateAlongsideTransition(in view: UIView?,
                                        animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                                        completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
            animate(alongsideTransition: animation, completion: completion)
        }
        func complete(cancelled: Bool) {
            isCancelled = cancelled
            isInteractive = false
            completions.forEach { $0(self) }
        }
        func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { key == .from ? from : to }
        func view(forKey key: UITransitionContextViewKey) -> UIView? { key == .from ? from.view : to.view }
        func notifyWhenInteractionEnds(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}
        func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}
    }

    private final class Delegate: NSObject, UIScrollViewDelegate {}
}
#endif
