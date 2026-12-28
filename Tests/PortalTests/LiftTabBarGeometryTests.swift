#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import Portal

@available(iOS 16.0, *)
@MainActor
final class LiftTabBarGeometryTests: XCTestCase {
    func testReadsSystemTabBarBoundsInTheSurfaceCoordinateSpace() {
        let (window, surface) = makeWindow()
        surface.frame.origin = CGPoint(x: 20, y: 30)
        let bar = UITabBar(frame: CGRect(x: 0, y: 820, width: 800, height: 80))
        window.addSubview(bar)
        // UIKit can replace the requested height with the platform's standard bar height.
        XCTAssertGreaterThan(bar.bounds.height, 0)
        XCTAssertEqual(LiftTabBarGeometry.frames(in: surface, window: window),
                       [CGRect(x: -20, y: 790, width: 800, height: bar.bounds.height)])
    }

    func testSemanticTabGroupUsesItsOwnBoundsInsteadOfTheWholeEdge() {
        let (window, surface) = makeWindow()
        let chrome = UIView(frame: CGRect(x: 700, y: 0, width: 100, height: 900))
        window.addSubview(chrome)
        let bar = UIView(frame: CGRect(x: 10, y: 620, width: 80, height: 240))
        bar.accessibilityTraits = .tabBar
        chrome.addSubview(bar)
        XCTAssertEqual(LiftTabBarGeometry.frames(in: surface, window: window),
                       [CGRect(x: 710, y: 620, width: 80, height: 240)])
        bar.frame.origin.y = 580
        XCTAssertEqual(LiftTabBarGeometry.frames(in: surface, window: window).first?.minY, 580)
    }

    func testHiddenAndOffscreenBarsAndLiftedContentDoNotReserveSpace() {
        let (window, surface) = makeWindow()
        let container = UIView(frame: window.bounds)
        window.addSubview(container)
        let bar = UIView(frame: CGRect(x: 710, y: 620, width: 80, height: 240))
        bar.accessibilityTraits = .tabBar
        container.addSubview(bar)
        container.isHidden = true
        XCTAssertTrue(LiftTabBarGeometry.frames(in: surface, window: window).isEmpty)
        container.isHidden = false
        container.alpha = 0
        XCTAssertTrue(LiftTabBarGeometry.frames(in: surface, window: window).isEmpty)
        container.alpha = 1
        bar.frame.origin.x = 810
        XCTAssertTrue(LiftTabBarGeometry.frames(in: surface, window: window).isEmpty)
        bar.frame.origin.x = 710
        surface.addSubview(bar)
        XCTAssertTrue(LiftTabBarGeometry.frames(in: surface, window: window).isEmpty)
    }

    func testClippedBarReservesOnlyItsVisiblePortion() {
        let (window, surface) = makeWindow()
        let container = UIView(frame: CGRect(x: 700, y: 600, width: 100, height: 200))
        container.clipsToBounds = true
        window.addSubview(container)
        let bar = UIView(frame: CGRect(x: 10, y: 20, width: 80, height: 240))
        bar.accessibilityTraits = .tabBar
        container.addSubview(bar)
        XCTAssertEqual(LiftTabBarGeometry.frames(in: surface, window: window),
                       [CGRect(x: 710, y: 620, width: 80, height: 180)])
    }

    func testTabBarAvoidanceIsOptInAndOnlyPrefersTheColumnForAnAlignedSource() {
        let (window, surface) = makeWindow()
        let bar = CGRect(x: 700, y: 620, width: 100, height: 280)
        let source = CGRect(x: 715, y: 220, width: 48, height: 48)
        let size = CGSize(width: 70, height: 334)
        var policy = LiftAvoidanceConfiguration(areas: [], edgeInsets: EdgeInsets(), clearance: 8)
        let unrestricted = LiftAvoidanceResolver.resolve(policy, in: surface, window: window,
                                                         source: source, contentSize: size, tabBars: [bar])
        XCTAssertTrue(unrestricted.obstacles.isEmpty)
        policy.areas = .tabBar
        let aligned = LiftAvoidanceResolver.resolve(policy, in: surface, window: window,
                                                    source: source, contentSize: size, tabBars: [bar])
        XCTAssertEqual(aligned.obstacles, [bar.insetBy(dx: -8, dy: -8)])
        XCTAssertEqual(aligned.preferredMovementAxis, .vertical)
        let central = LiftAvoidanceResolver.resolve(policy, in: surface, window: window,
                                                    source: source.offsetBy(dx: -400, dy: 0), contentSize: size, tabBars: [bar])
        XCTAssertNil(central.preferredMovementAxis)
    }

    private func makeWindow() -> (UIWindow, UIView) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 900))
        let surface = UIView(frame: window.bounds)
        window.addSubview(surface)
        return (window, surface)
    }
}
#endif
