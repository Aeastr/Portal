#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class SharedElementFlightTests: XCTestCase {
    func testDroppingLastVisibilityLeaseRestoresViewImmediately() {
        let view = UIView()
        let visibility = SharedElementVisibility(view: view)
        let first = visibility.hide()
        withExtendedLifetime(visibility.hide()) {
            first.release()
            XCTAssertTrue(view.isHidden)
        }
        XCTAssertFalse(view.isHidden)
    }

    func testCleanupFromBackgroundRunsOnMainThread() async {
        let completed = expectation(description: "Main thread cleanup")
        DispatchQueue.global().async {
            performPresentationCleanup {
                XCTAssertTrue(Thread.isMainThread)
                completed.fulfill()
            }
        }
        await fulfillment(of: [completed], timeout: 2)
    }

    func testForwardAndReturnUseOneOpaqueRepresentationOutsideNavigationContainer() {
        for returning in [false, true] {
            let (window, source, destination) = endpoints()
            let coordinator = Coordinator()
            let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                             sourceFrame: source.lastFrame, returning: returning)
            flight.start(transition: coordinator.startTransition())
            XCTAssertFalse(coordinator.usedWindowAnimationMethod)
            let layer = window.subviews.compactMap { $0 as? PresentationLayer }.first
            XCTAssertEqual(coordinator.containerView.subviews.count, 1)
            XCTAssertTrue(layer?.superview === window)
            XCTAssertTrue(source.hostedView.isHidden)
            XCTAssertTrue(destination.hostedView.isHidden)
            let representations = layer?.subviews.filter { $0.bounds.width > 1 && $0.bounds.height > 1 } ?? []
            XCTAssertEqual(representations.count, 1)
            XCTAssertEqual(representations.first?.alpha, 1)
            XCTAssertEqual(representations.first?.frame, window.bounds)

            coordinator.runAnimation()
            XCTAssertEqual(representations.first?.frame, window.bounds)
            XCTAssertEqual(representations.first?.alpha, 1)
            coordinator.complete(cancelled: false)
            XCTAssertFalse(source.hostedView.isHidden)
            XCTAssertFalse(destination.hostedView.isHidden)
            XCTAssertNil(layer?.superview)
        }
    }

    func testCancellationRestoresOriginalVisibilityAndCompletesOnce() {
        let (window, source, destination) = endpoints()
        source.hostedView.isHidden = true
        let coordinator = Coordinator()
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        var cancellations: [Bool] = []
        flight.completion = { cancellations.append($0) }
        flight.start(transition: coordinator.startTransition())
        coordinator.runAnimation()
        coordinator.complete(cancelled: true)
        coordinator.complete(cancelled: true)
        XCTAssertEqual(cancellations, [true])
        XCTAssertTrue(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
        XCTAssertFalse(window.subviews.contains { $0 is PresentationLayer })
    }

    func testRejectedAnimationStillFollowsNativeCompletion() {
        let (window, source, destination) = endpoints()
        let coordinator = Coordinator()
        coordinator.acceptsAnimation = false
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        var completions = 0
        flight.completion = { _ in completions += 1 }
        flight.start(transition: coordinator.startTransition())
        // UIKit can invoke this completion even though it rejected the animation.
        XCTAssertEqual(completions, 0)
        XCTAssertTrue(source.hostedView.isHidden)
        XCTAssertTrue(destination.hostedView.isHidden)
        coordinator.complete(cancelled: false)
        XCTAssertEqual(completions, 1)
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
    }

    func testReturnTracksNestedScrollingWithoutFollowingPageTranslation() {
        let (window, source, destination) = endpoints()
        let outer = UIScrollView(frame: window.bounds)
        let inner = UIScrollView(frame: window.bounds)
        window.addSubview(outer)
        outer.addSubview(inner)
        inner.addSubview(source.view)
        outer.contentOffset.y = 20
        let resting = source.lastFrame.offsetBy(dx: 0, dy: -20)
        let coordinator = Coordinator()
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: resting, returning: true)
        flight.start(transition: coordinator.startTransition())
        outer.transform = CGAffineTransform(translationX: -80, y: 0)
        for fraction in [0.5, 0.75, 1.0] {
            outer.contentOffset.y = 20 + 40 * fraction
            inner.contentOffset.x = 16 * fraction
            coordinator.percentComplete = fraction
            flight.sample()
            let target = resting.offsetBy(dx: -16 * fraction, dy: -40 * fraction)
            XCTAssertEqual(flight.renderedFrame, PresentationGeometry.interpolate(
                from: destination.lastFrame, to: target, progress: fraction))
        }
        coordinator.complete(cancelled: false)
    }

    func testInteractiveReturnKeepsRestingTargetWhenSourceCrossesScreenEdge() {
        let (window, source, destination) = endpoints()
        let restingSource = source.lastFrame
        let restingDestination = destination.lastFrame
        let coordinator = Coordinator()
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: restingSource, returning: true)
        flight.start(transition: coordinator.startTransition())

        // The returning page goes from entirely offscreen to partly visible near
        // mid-gesture. Its animated rect must not become the flight's target.
        for (fraction, x) in [(0.49, -90.0), (0.51, -32.0), (0.7, 4.0), (0.3, -80.0)] {
            source.view.frame.origin.x = x
            source.lastFrame = source.view.frame
            coordinator.percentComplete = fraction
            flight.sample()
            XCTAssertEqual(flight.renderedFrame,
                           PresentationGeometry.interpolate(from: restingDestination, to: restingSource, progress: fraction))
        }
        coordinator.complete(cancelled: true)
        XCTAssertFalse(destination.hostedView.isHidden)
        XCTAssertFalse(source.hostedView.isHidden)
    }

    func testReturnTargetIgnoresPresenterScaleAndRepeatedCancellationRestoresVisibility() {
        let (window, source, destination) = endpoints()
        let restingSource = source.lastFrame
        let restingDestination = destination.lastFrame
        for _ in 0..<3 {
            let coordinator = Coordinator()
            let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                             sourceFrame: restingSource, returning: true)
            flight.start(transition: coordinator.startTransition())
            source.view.transform = CGAffineTransform(scaleX: 0.9, y: 0.9).translatedBy(x: 0, y: 30)
            coordinator.percentComplete = 0.4
            flight.sample()
            XCTAssertEqual(flight.renderedFrame,
                           PresentationGeometry.interpolate(from: restingDestination, to: restingSource, progress: 0.4))
            coordinator.complete(cancelled: true)
            XCTAssertFalse(source.hostedView.isHidden)
            XCTAssertFalse(destination.hostedView.isHidden)
            XCTAssertFalse(window.subviews.contains { $0 is PresentationLayer })
            source.view.transform = .identity
        }
    }

    func testSheetReleaseKeepsFlightUntilNativeSettlingCompletes() {
        for cancelled in [false, true] {
            let (window, source, destination) = endpoints()
            let coordinator = Coordinator()
            // UIKit can stop publishing a controller's coordinator at release,
            // while its settling animation and completion are still outstanding.
            coordinator.fromController = UIViewController()
            coordinator.toController = UIViewController()
            let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                             sourceFrame: source.lastFrame, returning: true)
            var completions: [Bool] = []
            flight.completion = { completions.append($0) }
            flight.start(transition: coordinator.startTransition())
            coordinator.percentComplete = 0.4
            flight.sample()
            let releaseFrame = flight.renderedFrame

            coordinator.isInteractive = false
            coordinator.isCancelled = cancelled
            for _ in 0..<3 { flight.sample() }
            XCTAssertEqual(flight.renderedFrame, releaseFrame)
            XCTAssertTrue(source.hostedView.isHidden)
            XCTAssertTrue(destination.hostedView.isHidden)
            XCTAssertTrue(completions.isEmpty)

            coordinator.complete(cancelled: cancelled)
            XCTAssertEqual(completions, [cancelled])
            XCTAssertFalse(source.hostedView.isHidden)
            XCTAssertFalse(destination.hostedView.isHidden)
        }
    }

    func testReturnKeepsMovingPastTheSourceUntilNativeCompletion() {
        let (window, source, destination) = endpoints()
        let coordinator = Coordinator()
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: true)
        var completed = false
        flight.completion = { _ in completed = true }
        flight.start(transition: coordinator.startTransition())

        coordinator.percentComplete = 1.05
        flight.sample()
        let overshoot = flight.renderedFrame
        XCTAssertEqual(flight.renderedProgress, 1.05)
        XCTAssertEqual(overshoot.size, source.lastFrame.size)
        XCTAssertLessThan(overshoot.midY, source.lastFrame.midY)

        coordinator.percentComplete = 1.01
        flight.sample()
        XCTAssertGreaterThan(flight.renderedFrame.midY, overshoot.midY)
        XCTAssertLessThan(flight.renderedFrame.midY, source.lastFrame.midY)
        XCTAssertFalse(completed)
        XCTAssertTrue(source.hostedView.isHidden)
        XCTAssertTrue(destination.hostedView.isHidden)

        coordinator.percentComplete = 1
        flight.sample()
        XCTAssertEqual(flight.renderedFrame, source.lastFrame)
        XCTAssertFalse(completed)
        coordinator.complete(cancelled: false)
        XCTAssertTrue(completed)
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
    }

    func testLateDestinationJoinsCurrentProgressBeforeFirstDisplayLink() {
        let (window, source, destination) = endpoints()
        let coordinator = Coordinator()
        coordinator.percentComplete = 0.4
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        flight.start(transition: coordinator.startTransition())
        XCTAssertEqual(flight.renderedFrame,
                       PresentationGeometry.interpolate(from: source.lastFrame, to: destination.lastFrame, progress: 0.4))
        coordinator.complete(cancelled: false)
    }

    func testCaughtPushKeepsCanvasVisibilityAndMorphAcrossCoordinatorGap() throws {
        let (window, source, destination) = endpoints()
        let restingDestination = destination.lastFrame
        let push = Coordinator()
        push.percentComplete = 0.643084701330146
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        var completions: [Bool] = []
        flight.completion = { completions.append($0) }
        flight.start(transition: push.startTransition())
        let layer = try XCTUnwrap(window.subviews.compactMap { $0 as? PresentationLayer }.first)
        let canvas = try XCTUnwrap(layer.subviews.first { $0.bounds.size == window.bounds.size })
        let interruptedFrame = flight.renderedFrame
        let interruptedProgress = flight.renderedProgress

        push.complete(cancelled: false)
        XCTAssertTrue(completions.isEmpty)
        XCTAssertTrue(source.hostedView.isHidden)
        XCTAssertTrue(destination.hostedView.isHidden)
        XCTAssertTrue(canvas.superview === layer)
        XCTAssertEqual(flight.renderedFrame, interruptedFrame)

        let pop = Coordinator()
        let transition = pop.startTransition()
        XCTAssertTrue(flight.continueReturning(source: source, transition: transition))
        XCTAssertTrue(canvas.superview === layer)
        XCTAssertEqual(flight.renderedFrame, interruptedFrame)
        XCTAssertEqual(flight.renderedProgress, interruptedProgress)
        XCTAssertTrue(flight.returning)
        // An already-queued grace-period cleanup cannot remove the continued flight.
        flight.finishPendingHandoff()
        XCTAssertTrue(completions.isEmpty)

        destination.view.frame.origin.x += 100
        pop.percentComplete = 0.4
        flight.sample()
        XCTAssertEqual(flight.renderedProgress, interruptedProgress * 0.6, accuracy: 0.000001)
        XCTAssertEqual(flight.renderedFrame,
                       PresentationGeometry.interpolate(from: source.lastFrame, to: restingDestination,
                                                        progress: flight.renderedProgress))
        pop.isInteractive = false
        pop.isCancelled = true
        flight.sample()
        XCTAssertEqual(flight.renderedProgress, interruptedProgress * 0.6, accuracy: 0.000001)
        pop.complete(cancelled: true)
        XCTAssertEqual(completions, [true])
        XCTAssertFalse(destination.hostedView.isHidden)
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertNil(canvas.superview)
    }

    func testCaughtPushCanReturnAfterItsCoordinatorIsReleased() {
        let (window, source, destination) = endpoints()
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        weak var completedPush: Coordinator?
        autoreleasepool {
            let push = Coordinator()
            completedPush = push
            push.percentComplete = 0.6
            flight.start(transition: push.startTransition())
            push.complete(cancelled: false)
        }
        XCTAssertNil(completedPush)
        XCTAssertTrue(destination.hostedView.isHidden)

        let pop = Coordinator()
        let transition = pop.startTransition()
        XCTAssertTrue(flight.continueReturning(source: source, transition: transition))
        XCTAssertEqual(flight.renderedProgress, 0.6, accuracy: 0.000001)
        pop.percentComplete = 1
        flight.sample()
        XCTAssertEqual(flight.renderedFrame, source.lastFrame)
        pop.complete(cancelled: false)
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
    }

    func testPreviousCoordinatorCompletionCannotRemoveRetargetedFlight() {
        let (window, source, destination) = endpoints()
        let push = Coordinator()
        push.percentComplete = 0.6
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        var completions: [Bool] = []
        flight.completion = { completions.append($0) }
        flight.start(transition: push.startTransition())
        let pop = Coordinator()
        let transition = pop.startTransition()
        XCTAssertTrue(flight.continueReturning(source: source, transition: transition))
        push.complete(cancelled: false)
        XCTAssertTrue(completions.isEmpty)
        XCTAssertTrue(destination.hostedView.isHidden)
        pop.percentComplete = 0.3
        flight.sample()
        XCTAssertEqual(flight.renderedProgress, 0.42, accuracy: 0.000001)
        pop.complete(cancelled: false)
        XCTAssertEqual(completions, [false])
        XCTAssertFalse(destination.hostedView.isHidden)
    }

    func testIncompleteFinalSampleWithoutSuccessorStillCleansUpOnce() {
        let (window, source, destination) = endpoints()
        let push = Coordinator()
        push.percentComplete = 0.95
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        var completions: [Bool] = []
        flight.completion = { completions.append($0) }
        flight.start(transition: push.startTransition())
        push.complete(cancelled: false)
        flight.finishPendingHandoff()
        flight.finishPendingHandoff()
        XCTAssertEqual(completions, [false])
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
        XCTAssertFalse(window.subviews.contains { $0 is PresentationLayer })
    }

    func testNativeProgressDoesNotReplaceTheSwiftUIRootEveryFrame() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Retained custom animation requires iOS 17") }
        for returning in [false, true] {
            let (window, source, destination) = endpoints()
            let coordinator = Coordinator()
            let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                             sourceFrame: source.lastFrame, returning: returning)
            flight.start(transition: coordinator.startTransition())
            XCTAssertEqual(flight.rootUpdateCount, 1)
            // Cover dragging, reversal and the spring moving past its endpoint.
            for value in [0.1, 0.6, 0.3, 0.7, 0.99, 1.04, 1.01, 1] {
                coordinator.percentComplete = value
                flight.sample()
                XCTAssertEqual(flight.renderedProgress, value)
                XCTAssertEqual(flight.rootUpdateCount, 1)
            }
            coordinator.complete(cancelled: false)
        }
    }

    func testRealEndpointLayoutChangeUpdatesTheRetainedPathOnce() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Retained custom animation requires iOS 17") }
        let (window, source, destination) = endpoints()
        let coordinator = Coordinator()
        coordinator.percentComplete = 0.4
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: source.lastFrame, returning: false)
        flight.start(transition: coordinator.startTransition())
        destination.view.frame.origin.y += 12
        flight.sample()
        XCTAssertEqual(flight.rootUpdateCount, 2)
        XCTAssertEqual(flight.renderedFrame,
                       PresentationGeometry.interpolate(from: source.lastFrame, to: destination.view.frame, progress: 0.4))
        coordinator.percentComplete = 0.6
        flight.sample()
        XCTAssertEqual(flight.rootUpdateCount, 2)
        coordinator.complete(cancelled: false)
        flight.finishPendingHandoff()
    }

    func testOneNativeSampleUpdatesEverySubscribedFlight() {
        let (window, source, destination) = endpoints()
        let coordinator = Coordinator()
        let native = coordinator.startTransition()
        let flights = (0..<2).map { _ in
            let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                             sourceFrame: source.lastFrame, returning: true)
            flight.start(transition: native)
            return flight
        }
        coordinator.percentComplete = 0.4
        native.sample()
        XCTAssertTrue(flights.allSatisfy { $0.renderedProgress == 0.4 })
        XCTAssertEqual(flights[0].renderedFrame, flights[1].renderedFrame)

        flights[0].finish(cancelled: true)
        coordinator.percentComplete = 0.6
        native.sample()
        XCTAssertEqual(flights[0].renderedProgress, 0.4)
        XCTAssertEqual(flights[1].renderedProgress, 0.6)
        XCTAssertTrue(source.hostedView.isHidden)
        coordinator.complete(cancelled: false)
        XCTAssertFalse(source.hostedView.isHidden)
        XCTAssertFalse(destination.hostedView.isHidden)
    }

    #if os(visionOS)
    func testDrivenFlightResetsDepthOnInterruption() {
        let (window, source, destination) = endpoints()
        var environment = EnvironmentValues()
        environment.portalFlightDepth = .arc(32)
        destination.hosting.rootView = HostedContentRoot(content: destination.hosting.rootView.content,
                                                         environment: environment)
        let driver = ElementDriver()
        defer { driver.detach() }
        withExtendedLifetime((window, source)) {
            driver.update(destination.key.namespace, boundary: .window, progress: 0.5)
            XCTAssertTrue(destination.isFloating)
            XCTAssertEqual(destination.hosting.rootView.flightProgress, 0.5)
            driver.update(destination.key.namespace, boundary: .window, progress: 0.25)
            XCTAssertEqual(destination.hosting.rootView.flightProgress, 0.25)
            driver.detach()
            XCTAssertEqual(destination.hosting.rootView.flightProgress, 0)
            XCTAssertFalse(destination.isFloating)
            XCTAssertTrue(destination.hostedView.superview === destination.anchor)
        }
    }
    #endif

    private func endpoints() -> (UIWindow, SharedElementController<AnyView>, SharedElementController<AnyView>) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let namespace = Namespace().wrappedValue
        let key = SharedElementKey(id: AnyHashable(1), namespace: namespace)
        func endpoint(_ role: SharedElementRole, frame: CGRect) -> SharedElementController<AnyView> {
            let content = AnyView(RoundedRectangle(cornerRadius: 20).fill(.red)
                .frame(width: frame.width, height: frame.height))
            let controller = SharedElementController(
                content: HostedContentRoot(content: content, environment: EnvironmentValues()), key: key, role: role)
            controller.view.frame = frame
            window.addSubview(controller.view)
            controller.view.layoutIfNeeded()
            controller.lastFrame = frame
            return controller
        }
        return (window,
                endpoint(.source, frame: CGRect(x: 24, y: 120, width: 72, height: 72)),
                endpoint(.destination, frame: CGRect(x: 24, y: 240, width: 352, height: 260)))
    }

    private final class Coordinator: NSObject, UIViewControllerTransitionCoordinator {
        var acceptsAnimation = true
        var usedWindowAnimationMethod = false
        var animationView: UIView?
        private var animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?
        private var completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?
        let containerView = UIView()
        let isAnimated = true
        private var completed = false
        var presentationStyle: UIModalPresentationStyle {
            XCTAssertFalse(completed, "Read presentationStyle after the transition completed")
            return .none
        }
        let initiallyInteractive = true
        let isInterruptible = true
        var isInteractive = true
        var isCancelled = false
        let transitionDuration: TimeInterval = 0.35
        var percentComplete: CGFloat = 0
        let completionVelocity: CGFloat = 1
        let completionCurve = UIView.AnimationCurve.easeInOut
        let targetTransform = CGAffineTransform.identity
        var fromController: UIViewController?
        var toController: UIViewController?

        func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                     completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
            self.animation = animation
            self.completion = completion
            return acceptsAnimation
        }

        func animateAlongsideTransition(in view: UIView?,
                                        animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                                        completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
            usedWindowAnimationMethod = true
            animationView = view
            return false
        }

        func startTransition() -> SharedElementTransition {
            let transition = SharedElementTransition(coordinator: self)
            transition.start()
            return transition
        }

        func runAnimation() { animation?(self) }
        func complete(cancelled: Bool) {
            isCancelled = cancelled
            completed = true
            completion?(self)
        }
        func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? {
            key == .from ? fromController : toController
        }
        func view(forKey key: UITransitionContextViewKey) -> UIView? { nil }
        #if !os(visionOS)
        func notifyWhenInteractionEnds(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}
        #endif
        func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}
    }
}
#endif
