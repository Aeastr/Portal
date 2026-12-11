#if canImport(UIKit)
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class LiftGeometryTests: XCTestCase {
    func testConversionFollowsInlineLayoutWhileDestinationIsElsewhere() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let parent = UIView(frame: CGRect(x: 40, y: 60, width: 200, height: 300))
        let source = UIView(frame: CGRect(x: 20, y: 30, width: 100, height: 50))
        let destination = UIView(frame: CGRect(x: 10, y: 15, width: 300, height: 600))
        window.addSubview(parent)
        parent.addSubview(source)
        window.addSubview(destination)
        let geometry = LiftGeometry(source: source)
        XCTAssertEqual(geometry.sourceFrame(in: destination), CGRect(x: 50, y: 75, width: 100, height: 50))
        XCTAssertEqual(geometry.sourceFrame(in: destination, presentation: true),
                       CGRect(x: 50, y: 75, width: 100, height: 50))
        parent.frame.origin = CGPoint(x: 100, y: 120)
        XCTAssertEqual(geometry.sourceFrame(in: destination), CGRect(x: 110, y: 135, width: 100, height: 50))
        destination.bounds.origin = CGPoint(x: 5, y: 10)
        XCTAssertEqual(geometry.sourceFrame(in: destination), CGRect(x: 115, y: 145, width: 100, height: 50))
    }

    func testDetachedAndCrossWindowQueriesReturnNil() {
        let firstWindow = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        let otherWindow = UIWindow(frame: firstWindow.frame)
        let source = UIView(frame: CGRect(x: 20, y: 30, width: 100, height: 50))
        firstWindow.addSubview(source)
        let geometry = LiftGeometry(source: source)
        XCTAssertNil(geometry.sourceFrame(in: UIView()))
        XCTAssertNil(geometry.sourceFrame(in: otherWindow))
        source.removeFromSuperview()
        XCTAssertNil(geometry.sourceFrame(in: firstWindow))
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
