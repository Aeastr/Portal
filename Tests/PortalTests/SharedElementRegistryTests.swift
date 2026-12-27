#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class SharedElementRegistryTests: XCTestCase {
    func testScrolledSourceAndResizedDestinationUseCurrentPageLayout() {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let scroll = UIScrollView(frame: scene.window.bounds)
        scene.sourcePage.view.addSubview(scroll)
        scroll.addSubview(source.view)
        scroll.contentOffset.y = 60
        let push = SharedElementTransition(coordinator: scene.transition())
        scene.sourcePage.view.transform = CGAffineTransform(translationX: -90, y: 0)
        scene.destinationPage.view.transform = CGAffineTransform(translationX: 200, y: 0)
        XCTAssertEqual(SharedElementFlight.restingFrame(of: source, in: scene.window, transition: push, pageKey: .from),
                       CGRect(x: 24, y: 60, width: 72, height: 72))
        destination.view.frame = CGRect(x: 45, y: 80, width: 280, height: 280)
        XCTAssertEqual(SharedElementFlight.restingFrame(of: destination, in: scene.window, transition: push, pageKey: .to),
                       destination.view.frame)
    }

    func testReturnAfterWindowResizeUsesReflowedSourceInsideScaledPresenter() {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let pop = scene.transition(returning: true)
        pop.presentationStyle = .pageSheet
        let transition = SharedElementTransition(coordinator: pop)
        scene.window.bounds.size = CGSize(width: 951, height: 669)
        scene.sourcePage.view.frame = scene.window.bounds
        scene.sourcePage.view.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        source.view.frame = CGRect(x: 390, y: 95, width: 132, height: 132)
        XCTAssertEqual(SharedElementFlight.restingFrame(of: source, in: scene.window, transition: transition, pageKey: .to),
                       source.view.frame)
        XCTAssertNil(SharedElementFlight.restingFrame(of: source, in: UIWindow(), transition: transition, pageKey: .to))
    }

    func testFirstSheetLayoutPreparesCanvasBeforeTheNextMainQueueTurn() async throws {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let opening = scene.transition()
        opening.presentationStyle = .formSheet
        // The recorded first open registered the endpoint before publishing its
        // first usable frame. Preparation must happen in that same layout pass.
        destination.lastFrame = .null
        scene.registry.register(destination, appearing: true)
        XCTAssertFalse(destination.hostedView.isHidden)
        destination.lastFrame = destination.view.frame
        scene.registry.geometryChanged(destination)
        XCTAssertTrue(source.hostedView.isHidden)
        XCTAssertTrue(destination.hostedView.isHidden)
        let layer = try XCTUnwrap(scene.window.subviews.compactMap { $0 as? PresentationLayer }.first)
        let canvas = try XCTUnwrap(layer.subviews.first { $0.bounds.size == scene.window.bounds.size })

        // Repeated layout and the already-scheduled fallback must keep this flight.
        scene.registry.geometryChanged(destination)
        scene.registry.geometryChanged(source)
        await drainMainQueue()
        XCTAssertTrue(canvas.superview === layer)
        XCTAssertEqual(layer.subviews.filter { $0.bounds.size == scene.window.bounds.size }.count, 1)
        opening.complete(cancelled: false)
        XCTAssertFalse(destination.hostedView.isHidden)
    }

    func testEarlyLayoutWaitsForUsableDestinationGeometry() {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let opening = scene.transition()
        destination.lastFrame = .null
        scene.registry.register(destination, appearing: true)
        scene.registry.geometryChanged(destination)
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
        destination.lastFrame = destination.view.frame
        scene.registry.geometryChanged(destination)
        XCTAssertTrue(destination.hostedView.isHidden)
        opening.complete(cancelled: false)
    }

    func testNewDestinationWaitsForItsOwnNavigationTransition() async {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let oldPage = Page()
        let previous = Coordinator(from: oldPage, to: scene.sourcePage)
        scene.sourcePage.currentTransition = previous
        scene.destinationPage.currentTransition = previous
        scene.registry.register(destination, appearing: true)
        await drainMainQueue()
        XCTAssertFalse(destination.hostedView.isHidden)
        XCTAssertFalse(source.hostedView.isHidden)

        let next = Coordinator(from: scene.sourcePage, to: scene.destinationPage)
        scene.sourcePage.currentTransition = next
        scene.destinationPage.currentTransition = next
        scene.registry.geometryChanged(destination)
        await drainMainQueue()
        XCTAssertTrue(destination.hostedView.isHidden)
        XCTAssertTrue(source.hostedView.isHidden)
        next.complete(cancelled: false)
        previous.complete(cancelled: false)
    }

    func testFinishedCoordinatorCannotConsumeNextAppearance() async {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let previous = Coordinator(from: scene.sourcePage, to: scene.destinationPage)
        scene.sourcePage.currentTransition = previous
        scene.destinationPage.currentTransition = previous
        scene.registry.register(destination, appearing: true)
        await drainMainQueue()
        XCTAssertTrue(destination.hostedView.isHidden)
        previous.complete(cancelled: true)
        await drainMainQueue()

        // The old coordinator remains exposed briefly after its callback.
        scene.registry.register(destination, appearing: true)
        await drainMainQueue()
        XCTAssertFalse(destination.hostedView.isHidden)

        let next = Coordinator(from: scene.sourcePage, to: scene.destinationPage)
        scene.sourcePage.currentTransition = next
        scene.destinationPage.currentTransition = next
        scene.registry.geometryChanged(destination)
        await drainMainQueue()
        XCTAssertTrue(destination.hostedView.isHidden)
        XCTAssertTrue(source.hostedView.isHidden)
        next.complete(cancelled: false)
    }

    func testVisibleSourceWinsOverRetainedOffscreenSourceOnRapidRevisit() async {
        let scene = Scene()
        let previousSource = scene.endpoint(.source, page: scene.sourcePage)
        previousSource.view.removeFromSuperview()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let transition = Coordinator(from: scene.sourcePage, to: scene.destinationPage)
        scene.sourcePage.currentTransition = transition
        scene.destinationPage.currentTransition = transition
        scene.registry.register(destination, appearing: true)
        await drainMainQueue()
        XCTAssertTrue(destination.hostedView.isHidden)
        XCTAssertTrue(source.hostedView.isHidden)
        XCTAssertFalse(previousSource.hostedView.isHidden)
        transition.complete(cancelled: false)
    }

    func testSourceVisibilityPolicyThroughPresentationCancelledReturnAndCompletedReturn() async {
        for hides in [true, false] {
            let scene = Scene()
            let source = scene.endpoint(.source, page: scene.sourcePage, hidesWhilePresented: hides)
            let destination = scene.endpoint(.destination, page: scene.destinationPage)
            let opening = scene.transition()
            scene.registry.register(destination, appearing: true)
            await drainMainQueue()
            XCTAssertTrue(source.hostedView.isHidden)
            XCTAssertTrue(destination.hostedView.isHidden)
            opening.complete(cancelled: false)
            XCTAssertEqual(source.hostedView.isHidden, hides)
            XCTAssertFalse(destination.hostedView.isHidden)

            let cancelledReturn = scene.transition(returning: true)
            scene.registry.willDisappear(destination)
            XCTAssertTrue(source.hostedView.isHidden)
            XCTAssertTrue(destination.hostedView.isHidden)
            cancelledReturn.complete(cancelled: true)
            XCTAssertEqual(source.hostedView.isHidden, hides)
            XCTAssertFalse(destination.hostedView.isHidden)

            let completedReturn = scene.transition(returning: true)
            scene.registry.willDisappear(destination)
            completedReturn.complete(cancelled: false)
            XCTAssertFalse(source.hostedView.isHidden)
            XCTAssertFalse(destination.hostedView.isHidden)
        }
    }

    func testVisibilityOptionCanChangeDuringAndAfterOpening() async {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let opening = scene.transition()
        scene.registry.register(destination, appearing: true)
        await drainMainQueue()
        source.updateRegistration(key: source.key, role: .source, hidesWhilePresented: false)
        // The flight still owns visibility even after the pair releases it.
        XCTAssertTrue(source.hostedView.isHidden)
        opening.complete(cancelled: false)
        XCTAssertFalse(source.hostedView.isHidden)

        source.updateRegistration(key: source.key, role: .source, hidesWhilePresented: true)
        XCTAssertTrue(source.hostedView.isHidden)
        source.updateRegistration(key: source.key, role: .source, hidesWhilePresented: false)
        XCTAssertFalse(source.hostedView.isHidden)
        source.updateRegistration(key: source.key, role: .source, hidesWhilePresented: true)
        destination.dismantle()
        XCTAssertFalse(source.hostedView.isHidden)
    }

    func testRecreatedSourceStaysHiddenUntilItsDestinationReturns() async {
        let scene = Scene()
        let source = scene.endpoint(.source, page: scene.sourcePage)
        let destination = scene.endpoint(.destination, page: scene.destinationPage)
        let opening = scene.transition()
        scene.registry.register(destination, appearing: true)
        await drainMainQueue()
        opening.complete(cancelled: false)
        XCTAssertTrue(source.hostedView.isHidden)

        source.dismantle()
        source.view.removeFromSuperview()
        let recreated = scene.endpoint(.source, page: scene.sourcePage)
        XCTAssertTrue(recreated.hostedView.isHidden)
        XCTAssertFalse(source.hostedView.isHidden)
        let returning = scene.transition(returning: true)
        scene.registry.willDisappear(destination)
        returning.complete(cancelled: false)
        XCTAssertFalse(recreated.hostedView.isHidden)
    }

    func testCaughtPushReusesCanvasAndPairUsesTheNewReturnOutcome() async throws {
        for cancelled in [false, true] {
            let scene = Scene()
            let source = scene.endpoint(.source, page: scene.sourcePage)
            let destination = scene.endpoint(.destination, page: scene.destinationPage)
            let push = scene.transition()
            push.isInteractive = true
            push.percentComplete = 0.643084701330146
            scene.registry.register(destination, appearing: true)
            await drainMainQueue()
            let layer = try XCTUnwrap(scene.window.subviews.compactMap { $0 as? PresentationLayer }.first)
            let canvas = try XCTUnwrap(layer.subviews.first { $0.bounds.size == scene.window.bounds.size })
            push.complete(cancelled: false)
            XCTAssertTrue(destination.hostedView.isHidden)

            let pop = scene.transition(returning: true)
            scene.registry.willDisappear(destination)
            XCTAssertTrue(canvas.superview === layer)
            pop.complete(cancelled: cancelled)
            XCTAssertFalse(destination.hostedView.isHidden)
            XCTAssertEqual(source.hostedView.isHidden, cancelled)
            if cancelled {
                let nextReturn = scene.transition(returning: true)
                scene.registry.willDisappear(destination)
                XCTAssertTrue(destination.hostedView.isHidden)
                nextReturn.complete(cancelled: false)
                XCTAssertFalse(source.hostedView.isHidden)
            }
        }
    }

    private func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    @MainActor
    private final class Scene {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let root = UIViewController()
        let sourcePage = Page()
        let destinationPage = Page()
        let namespace = Namespace().wrappedValue
        var registry: SharedElementRegistry { .registry(for: window) }

        init() {
            window.rootViewController = root
            root.view.frame = window.bounds
            window.addSubview(root.view)
            for page in [sourcePage, destinationPage] {
                root.addChild(page)
                page.view.frame = window.bounds
                root.view.addSubview(page.view)
                page.didMove(toParent: root)
            }
        }

        func transition(returning: Bool = false) -> Coordinator {
            let transition = Coordinator(from: returning ? destinationPage : sourcePage,
                                         to: returning ? sourcePage : destinationPage)
            sourcePage.currentTransition = transition
            destinationPage.currentTransition = transition
            return transition
        }

        func endpoint(_ role: SharedElementRole, page: Page, hidesWhilePresented: Bool = true) -> SharedElementController<AnyView> {
            let endpoint = SharedElementController(
                content: HostedContentRoot(content: AnyView(Color.red), environment: EnvironmentValues()),
                key: SharedElementKey(id: AnyHashable(1), namespace: namespace), role: role,
                hidesWhilePresented: hidesWhilePresented)
            page.addChild(endpoint)
            endpoint.view.frame = role == .source
                ? CGRect(x: 24, y: 120, width: 72, height: 72)
                : CGRect(x: 24, y: 200, width: 352, height: 260)
            page.view.addSubview(endpoint.view)
            endpoint.didMove(toParent: page)
            endpoint.view.layoutIfNeeded()
            endpoint.lastFrame = endpoint.view.frame
            return endpoint
        }
    }

    private final class Page: UIViewController {
        var currentTransition: (any UIViewControllerTransitionCoordinator)?
        override var transitionCoordinator: (any UIViewControllerTransitionCoordinator)? { currentTransition }
    }

    private final class Coordinator: NSObject, UIViewControllerTransitionCoordinator {
        let from: UIViewController
        let to: UIViewController
        private var completions: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []
        let containerView = UIView()
        let isAnimated = true
        var presentationStyle = UIModalPresentationStyle.none
        let initiallyInteractive = false
        let isInterruptible = true
        var isInteractive = false
        var isCancelled = false
        let transitionDuration = 0.35
        var percentComplete: CGFloat = 0
        let completionVelocity: CGFloat = 1
        let completionCurve = UIView.AnimationCurve.easeInOut
        let targetTransform = CGAffineTransform.identity

        init(from: UIViewController, to: UIViewController) { self.from = from; self.to = to }

        func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                     completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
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
            let callbacks = completions
            completions.removeAll()
            callbacks.forEach { $0(self) }
        }
        func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { key == .from ? from : to }
        func view(forKey key: UITransitionContextViewKey) -> UIView? { key == .from ? from.view : to.view }
        #if !os(visionOS)
        func notifyWhenInteractionEnds(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}
        #endif
        func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}
    }
}
#endif
