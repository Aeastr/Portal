#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class PresentationLayerTests: XCTestCase {
    func testLayerBelongsToItsActualWindowAndReleasesWhenEmpty() {
        let firstWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let secondWindow = UIWindow(frame: firstWindow.frame)
        let first = PresentationLayer.acquire(in: firstWindow)
        let second = PresentationLayer.acquire(in: secondWindow)
        XCTAssertFalse(first === second)
        XCTAssertTrue(PresentationLayer.acquire(in: firstWindow) === first)
        let id = UUID()
        first.install(.init(view: UIView(), isInteractive: false, dismissal: [], dismiss: {}), id: id)
        first.remove(id: id)
        XCTAssertNil(first.superview)
        XCTAssertTrue(second.superview === secondWindow)
    }

    func testRemovingEntryDoesNotRemoveContentAlreadyReturnedInline() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let layer = PresentationLayer.acquire(in: window)
        let content = UIView()
        let anchor = UIView()
        let id = UUID()
        layer.install(.init(view: content, isInteractive: true, dismissal: [], dismiss: {}), id: id)
        anchor.addSubview(content)
        layer.remove(id: id)
        XCTAssertTrue(content.superview === anchor)
    }

    func testTransitionLayerPassesThroughAndLiftAcceptsTouches() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let layer = PresentationLayer.acquire(in: window)
        let control = UIButton(frame: CGRect(x: 50, y: 100, width: 100, height: 50))
        let id = UUID()
        layer.install(.init(view: control, isInteractive: false, dismissal: [], dismiss: {}), id: id)
        XCTAssertNil(layer.hitTest(CGPoint(x: 60, y: 110), with: nil))
        layer.install(.init(view: control, isInteractive: true, dismissal: [], dismiss: {}), id: id)
        XCTAssertTrue(layer.hitTest(CGPoint(x: 60, y: 110), with: nil) === control)
        XCTAssertNil(layer.hitTest(CGPoint(x: 200, y: 300), with: nil))
        layer.remove(id: id)
    }

    func testHostedContentCanMoveToWindowAndRestoreContainmentRepeatedly() {
        let controller = HostedContentController(content: Text("Live"))
        controller.loadViewIfNeeded()
        let originalHost = controller.hosting
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        for _ in 0..<2 {
            let layer = PresentationLayer.acquire(in: window)
            controller.detachHostingForPresentation()
            XCTAssertNil(originalHost.parent)
            let container = UIView()
            container.addSubview(originalHost.view)
            let id = UUID()
            layer.install(.init(view: container, isInteractive: false, dismissal: [], dismiss: {}), id: id)
            controller.returnInline()
            controller.returnInline()
            XCTAssertTrue(controller.hosting === originalHost)
            XCTAssertTrue(originalHost.parent === controller)
            XCTAssertTrue(originalHost.view.superview === controller.anchor)
            layer.remove(id: id)
        }
    }

    func testLiftRetainsItsHostingControllerAndInlineFootprint() {
        var presented = false
        let binding = Binding(get: { presented }, set: { presented = $0 })
        let root = HostedContentRoot(content: Text("Live"), environment: EnvironmentValues())
        let controller = LiftController(content: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let parent = UIViewController()
        window.rootViewController = parent
        window.addSubview(parent.view)
        parent.addChild(controller)
        parent.view.addSubview(controller.view)
        controller.didMove(toParent: parent)
        controller.view.frame = CGRect(x: 50, y: 100, width: 88, height: 52)
        controller.view.layoutIfNeeded()
        let originalHost = controller.hosting
        let continuity = WindowContinuityProbe(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        originalHost.view.addSubview(continuity)
        XCTAssertTrue(continuity.window === window)
        continuity.isRecording = true
        controller.configure(content: root, isPresented: true, binding: binding,
                             dismissal: .outsideInteraction, placement: .source(), transaction: Transaction())
        XCTAssertTrue(controller.hosting === originalHost)
        XCTAssertEqual(controller.sizeThatFits(.unspecified), CGSize(width: 88, height: 52))
        XCTAssertTrue(controller.lifetime.occupiesPresentationLayer)
        XCTAssertTrue(controller.hosting.parent === controller)
        XCTAssertFalse(continuity.lostWindow, "Lifting must not detach the live touch hierarchy from its window")
        controller.configure(content: root, isPresented: false, binding: binding,
                             dismissal: .outsideInteraction, placement: .source(), transaction: Transaction())
        XCTAssertTrue(controller.hosting === originalHost)
        XCTAssertTrue(controller.hosting.view.superview === controller.anchor)
        XCTAssertFalse(controller.lifetime.occupiesPresentationLayer)
        XCTAssertTrue(controller.hosting.parent === controller)
        XCTAssertFalse(continuity.lostWindow, "Returning must also move directly between parents")
    }
}

@MainActor
private final class WindowContinuityProbe: UIView {
    var isRecording = false
    var lostWindow = false
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if isRecording && window == nil { lostWindow = true }
    }
}
#endif
