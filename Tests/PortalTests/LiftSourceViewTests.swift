#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class LiftSourceViewTests: XCTestCase {
    func testToolbarSourceLeavesThePageInPlaceAcrossWindowSizes() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 951, height: 669))
        let page = UIViewController()
        window.rootViewController = page
        window.addSubview(page.view)
        let pageView = page.view!
        let toolbar = UIView()
        pageView.addSubview(toolbar)
        let source = makeSource()
        toolbar.addSubview(source)

        for size in [CGSize(width: 951, height: 669), CGSize(width: 419, height: 905),
                     CGSize(width: 951, height: 669)] {
            window.bounds.size = size
            pageView.frame = window.bounds
            toolbar.frame = CGRect(x: 0, y: 0, width: size.width, height: 96)
            source.frame = CGRect(x: (size.width - 48) / 2, y: 24, width: 48, height: 48)
            source.setNeedsLayout()
            source.layoutIfNeeded()
            XCTAssertTrue(page.view === pageView)
            XCTAssertTrue(pageView.superview === window)
            XCTAssertEqual(pageView.frame, window.bounds)
            XCTAssertTrue(source.controller.parent === page)
            XCTAssertTrue(source.controller.view.superview === source)
            XCTAssertEqual(source.controller.view.frame, source.bounds)
        }
        source.dismantle()
        XCTAssertNil(source.controller.parent)
        XCTAssertTrue(page.view === pageView)
        XCTAssertTrue(pageView.superview === window)
    }

    func testPresentingAndReturningMovesOnlyTheHostedControl() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 951, height: 669))
        let page = UIViewController()
        window.rootViewController = page
        window.addSubview(page.view)
        let pageView = page.view!
        let toolbar = UIView(frame: CGRect(x: 0, y: 0, width: 951, height: 96))
        pageView.addSubview(toolbar)
        let source = makeSource()
        source.frame = CGRect(x: 420, y: 24, width: 48, height: 48)
        toolbar.addSubview(source)
        source.layoutIfNeeded()
        let controller = source.controller
        let host = controller.hosting
        var presented = false
        let binding = Binding(get: { presented }, set: { presented = $0 })
        let content = HostedContentRoot(content: Text("Date"), environment: EnvironmentValues())

        for isPresented in [true, false, true, false] {
            presented = isPresented
            controller.configure(content: content, isPresented: isPresented, binding: binding,
                                 dismissal: .outsideInteraction, placement: .source(), transaction: Transaction())
            XCTAssertTrue(controller.hosting === host)
            XCTAssertTrue(page.view === pageView)
            XCTAssertTrue(pageView.superview === window)
            XCTAssertTrue(source.superview === toolbar)
            XCTAssertTrue(controller.view.superview === source)
            XCTAssertTrue(controller.parent === page)
            XCTAssertEqual(host.view.superview === controller.anchor, !isPresented)
            XCTAssertTrue(host.view.window === window)
        }
        source.dismantle()
    }

    func testToolbarSourceDoesNotJoinNavigationStack() {
        let page = UIViewController()
        let navigation = UINavigationController(rootViewController: page)
        navigation.loadViewIfNeeded()
        let source = makeSource()
        navigation.navigationBar.addSubview(source)
        XCTAssertNil(source.controller.parent)
        XCTAssertEqual(navigation.viewControllers, [page])
        XCTAssertTrue(source.controller.view.superview === source)
        source.dismantle()
    }

    func testMovingTheToolbarSourceTransfersOnlyItsOwnController() {
        let firstPage = UIViewController()
        let secondPage = UIViewController()
        let firstView = firstPage.view!
        let secondView = secondPage.view!
        let source = makeSource()
        firstView.addSubview(source)
        XCTAssertTrue(source.controller.parent === firstPage)
        secondView.addSubview(source)
        XCTAssertTrue(source.controller.parent === secondPage)
        XCTAssertFalse(firstPage.children.contains { $0 === source.controller })
        XCTAssertTrue(firstPage.view === firstView)
        XCTAssertTrue(secondPage.view === secondView)
        XCTAssertTrue(source.controller.view.superview === source)
        source.dismantle()
    }

    func testNewPlacementRemeasuresAnOpeningLift() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let source = makeSource()
        source.frame = CGRect(x: 148, y: 64, width: 104, height: 48)
        window.addSubview(source)
        source.layoutIfNeeded()
        let controller = source.controller
        let environment = EnvironmentValues()
        controller.configure(content: HostedContentRoot(content: Text("Date"), environment: environment),
                             isPresented: true, binding: .constant(true), dismissal: .outsideInteraction,
                             placement: .source(), transaction: Transaction(animation: .linear(duration: 1)))
        let stripWidth = controller.hosting.view.bounds.width
        let month = HostedContentRoot(content: Text("September 2026"), environment: environment)
        controller.configure(content: month, isPresented: true, binding: .constant(true),
                             dismissal: .outsideTap, placement: .source(anchor: .top), transaction: Transaction())
        XCTAssertGreaterThan(controller.hosting.view.bounds.width, stripWidth)
        XCTAssertEqual(controller.hosting.view.frame.minY, source.frame.minY, accuracy: 0.5)
        source.dismantle()
    }

    func testReturningLiftAcceptsTouchesAndCanReopenBeforeCompletion() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let source = makeSource()
        source.frame = CGRect(x: 24, y: 48, width: 48, height: 48)
        window.addSubview(source)
        source.layoutIfNeeded()
        defer { source.dismantle() }

        let controller = source.controller
        var environment = EnvironmentValues()
        environment.liftConstrainedToWindow = .always
        let content = HostedContentRoot(content: Text("Date"), environment: environment)
        func present(_ value: Bool) {
            controller.configure(content: content, isPresented: value, binding: .constant(value),
                                 dismissal: [.outsideTap, .blocksBackgroundInteraction], placement: .centered,
                                 transaction: Transaction(animation: value ? nil : .linear(duration: 1)))
        }
        present(true)
        let host = controller.hosting.view!
        let surface = try XCTUnwrap(host.superview as? PresentationLayer)
        controller.geometry.updateTransitionProgress(1)
        present(false)
        let returning = controller.lifetime.generation
        controller.geometry.updateTransitionProgress(0.5)
        let button = UIButton(frame: host.bounds)
        host.addSubview(button)
        XCTAssertEqual(controller.lifetime.phase, .returning)
        XCTAssertFalse(host.frame.intersects(source.frame))
        XCTAssertTrue(surface.hitTest(host.center, with: nil) === button)
        XCTAssertTrue(source.hitTest(CGPoint(x: 24, y: 24), with: nil) === button)
        XCTAssertNil(surface.hitTest(CGPoint(x: 300, y: 600), with: nil))
        XCTAssertFalse(surface.accessibilityViewIsModal)
        XCTAssertFalse(surface.accessibilityPerformEscape())

        present(true)
        XCTAssertGreaterThan(controller.lifetime.generation, returning)
        XCTAssertTrue(controller.hosting.view === host)
        XCTAssertTrue(host.superview === surface)
        XCTAssertTrue(surface.accessibilityViewIsModal)
        XCTAssertTrue(surface.hitTest(CGPoint(x: 300, y: 600), with: nil) === surface)
    }

    func testMovingSourceKeepsOriginalReturnCompletion() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let scroll = UIScrollView(frame: window.bounds)
        window.addSubview(scroll)
        let source = makeSource()
        source.frame = CGRect(x: 40, y: 200, width: 48, height: 48)
        scroll.addSubview(source)
        source.layoutIfNeeded()
        let controller = source.controller
        let content = HostedContentRoot(content: Text("Date"), environment: EnvironmentValues())
        for presented in [true, false] {
            controller.configure(content: content, isPresented: presented, binding: .constant(presented),
                                 dismissal: .outsideInteraction, placement: .centered,
                                 transaction: Transaction(animation: presented ? nil : .linear(duration: 1)))
        }
        let generation = controller.lifetime.generation
        for offset: CGFloat in [15, 45, 30] {
            scroll.contentOffset.y = offset
            controller.anchor.setNeedsLayout()
            controller.anchor.layoutIfNeeded()
            XCTAssertEqual(controller.lifetime.phase, .returning)
            XCTAssertEqual(controller.lifetime.generation, generation)
            XCTAssertEqual(controller.hosting.view.frame.midY, source.frame.midY - offset)
        }
        source.dismantle()
    }

    func testMovingRowKeepsFadeAboveToolbarAfterInlineHandoff() throws {
        try checkReturnFade(removeSource: false)
    }

    func testRemovingRowDuringReturnKeepsFadeInWindow() throws {
        try checkReturnFade(removeSource: true)
    }

    private func checkReturnFade(removeSource: Bool) throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let source = makeSource()
        source.frame = CGRect(x: 40, y: 200, width: 48, height: 48)
        window.addSubview(source)
        source.layoutIfNeeded()
        // UIKit can only snapshot a committed frame. Give the test host
        // the same visible window and render pass as a real dismissal.
        window.isHidden = false
        defer { window.isHidden = true }
        var environment = EnvironmentValues()
        environment.liftFade = LiftFadeConfiguration(.always, duration: 0.25, opacity: 0.8)
        let content = HostedContentRoot(content: Text("Date"), environment: environment)
        for presented in [true, false] {
            source.controller.configure(content: content, isPresented: presented, binding: .constant(presented),
                                        dismissal: .outsideInteraction, placement: .centered,
                                        transaction: Transaction(animation: presented ? nil : .linear(duration: 1)))
            if presented {
                window.layoutIfNeeded()
                CATransaction.flush()
            }
        }
        XCTAssertEqual(source.controller.lifetime.phase, .returning)
        let surface = try XCTUnwrap(source.controller.hosting.view.superview as? PresentationLayer)
        if removeSource {
            source.removeFromSuperview()
            UIView.performWithoutAnimation { source.dismantle() }
        } else {
            source.frame.origin.y = 12
            source.controller.anchor.setNeedsLayout()
            source.controller.anchor.layoutIfNeeded()
            UIView.performWithoutAnimation { source.controller.detach(resetBinding: false) }
            XCTAssertTrue(source.controller.hosting.view.superview === source.controller.anchor)
        }
        XCTAssertTrue(surface.window === window)
        let snapshot = try XCTUnwrap(surface.subviews.first { $0.layer.animation(forKey: "liftFade") != nil })
        let fade = try XCTUnwrap(snapshot.layer.animation(forKey: "liftFade") as? CABasicAnimation)
        XCTAssertEqual(fade.duration, 0.25)
        // Core Animation stores layer opacity as Float.
        XCTAssertEqual((fade.fromValue as? NSNumber)?.floatValue, Float(0.8))
        XCTAssertFalse(snapshot.isUserInteractionEnabled)
        XCTAssertTrue(snapshot.accessibilityElementsHidden)
    }

    private func makeSource() -> LiftSourceView<Text> {
        LiftSourceView(controller: LiftController(content:
            HostedContentRoot(content: Text("Date"), environment: EnvironmentValues())))
    }
}
#endif
