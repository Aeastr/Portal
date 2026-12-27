#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class LiftGeometryTests: XCTestCase {
    func testContentBuilderReceivesTheHostedGeometry() throws {
        var received: LiftGeometry?
        var inherited: LiftGeometry?
        let lift = Lift(isPresented: .constant(false)) { geometry in
            GeometryProbe { environment in
                received = geometry
                inherited = environment
            }
        }
        let host = UIHostingController(rootView: lift.frame(width: 100, height: 48))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()
        let geometry = try XCTUnwrap(received)
        XCTAssertTrue(geometry === inherited)
        XCTAssertNotNil(geometry.sourceView)
    }

    private struct GeometryProbe: UIViewRepresentable {
        let report: (LiftGeometry?) -> Void

        func makeUIView(context: Context) -> UIView { UIView() }

        func updateUIView(_ view: UIView, context: Context) {
            report(context.environment.liftGeometry)
        }
    }

    func testConversionFollowsInlineLayoutWhileDestinationIsElsewhere() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let parent = UIView(frame: CGRect(x: 40, y: 60, width: 200, height: 300))
        let source = UIView(frame: CGRect(x: 20, y: 30, width: 100, height: 50))
        let destination = UIView(frame: CGRect(x: 10, y: 15, width: 300, height: 600))
        window.addSubview(parent)
        parent.addSubview(source)
        window.addSubview(destination)
        let geometry = LiftGeometry(source: source)
        let windowFrame = CGRect(x: 60, y: 90, width: 100, height: 50)
        XCTAssertEqual(geometry.sourceFrame(in: window), windowFrame)
        XCTAssertEqual(geometry.sourceFrame(in: window, presentation: true), windowFrame)
        XCTAssertEqual(geometry.sourceFrame(in: destination), CGRect(x: 50, y: 75, width: 100, height: 50))
        XCTAssertEqual(geometry.sourceFrame(in: destination, presentation: true),
                       CGRect(x: 50, y: 75, width: 100, height: 50))
        parent.frame.origin = CGPoint(x: 100, y: 120)
        XCTAssertEqual(geometry.sourceFrame(in: destination), CGRect(x: 110, y: 135, width: 100, height: 50))
        destination.bounds.origin = CGPoint(x: 5, y: 10)
        XCTAssertEqual(geometry.sourceFrame(in: destination), CGRect(x: 115, y: 145, width: 100, height: 50))
    }

    func testAvailableBoundsUseLiveInsetsAndDestinationCoordinates() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let source = UIView(frame: CGRect(x: 20, y: 30, width: 100, height: 50))
        window.addSubview(source)
        let geometry = LiftGeometry(source: source)
        geometry.avoidance.areas = []
        XCTAssertEqual(geometry.availableBounds(in: source), CGRect(x: -4, y: -14, width: 368, height: 768))
        geometry.avoidance.edgeInsets = .init(top: 12, leading: 20, bottom: 24, trailing: 20)
        window.bounds.size.width = 320
        XCTAssertEqual(geometry.availableBounds(in: window), CGRect(x: 20, y: 12, width: 280, height: 764))
        window.bounds.size.width = 35
        XCTAssertNil(geometry.availableBounds(in: window))
    }

    func testDetachedAndCrossWindowQueriesReturnNil() {
        let firstWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let otherWindow = UIWindow(frame: firstWindow.frame)
        let source = UIView(frame: CGRect(x: 20, y: 30, width: 100, height: 50))
        firstWindow.addSubview(source)
        let geometry = LiftGeometry(source: source)
        XCTAssertNil(geometry.sourceFrame(in: UIView()))
        XCTAssertNil(geometry.sourceFrame(in: otherWindow))
        XCTAssertNil(geometry.availableBounds(in: UIView()))
        XCTAssertNil(geometry.availableBounds(in: otherWindow))
        source.removeFromSuperview()
        XCTAssertNil(geometry.sourceFrame(in: firstWindow))
        XCTAssertNil(geometry.availableBounds(in: firstWindow))
    }

    func testGeometryDoesNotKeepAnUnusedSourceAlive() {
        var source: UIView? = UIView()
        let geometry = LiftGeometry(source: source!)
        XCTAssertNotNil(geometry.sourceView)
        source = nil
        XCTAssertNil(geometry.sourceView)
    }
}
#endif
