import CoreGraphics
import XCTest
@testable import Portal

final class PresentationPlacementTests: XCTestCase {
    private let window = CGRect(x: 0, y: 0, width: 800, height: 900)

    func testCornerStatusRegionLeavesTheRestOfTheTopEdgeAvailable() {
        let status = CGRect(x: 16, y: 16, width: 180, height: 48)
        let frame = CGRect(x: 300, y: 20, width: 318, height: 70)
        XCTAssertEqual(PresentationPlacement.fitting(frame, inside: window, obstacles: [status]), frame)
    }

    func testStatusCapsuleMovesAnOverlappingStripTheShortestDistance() {
        let status = CGRect(x: 16, y: 16, width: 180, height: 48)
        let frame = CGRect(x: 30, y: 30, width: 318, height: 70)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [status])
        XCTAssertEqual(result.origin, CGPoint(x: 30, y: 64))
        XCTAssertEqual(result.size, frame.size)
    }

    func testCameraCutoutAndStatusCapsuleAreBothAvoided() {
        let obstacles = [CGRect(x: 16, y: 16, width: 180, height: 48),
                         CGRect(x: 390, y: 0, width: 34, height: 32)]
        let frame = CGRect(x: 160, y: 8, width: 318, height: 70)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: obstacles)
        XCTAssertTrue(window.contains(result))
        for obstacle in obstacles { XCTAssertFalse(result.intersects(obstacle)) }
        XCTAssertEqual(result.size, frame.size)
    }

    func testFloatingKeyboardDoesNotExcludeItsEntireHorizontalBand() {
        let keyboard = CGRect(x: 520, y: 550, width: 260, height: 230)
        let frame = CGRect(x: 100, y: 600, width: 200, height: 200)
        XCTAssertEqual(PresentationPlacement.fitting(frame, inside: window, obstacles: [keyboard]), frame)
    }

    func testDockedKeyboardPushesContentAboveIt() {
        let keyboard = CGRect(x: 0, y: 600, width: 800, height: 300)
        let frame = CGRect(x: 200, y: 500, width: 100, height: 300)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [keyboard])
        XCTAssertEqual(result, CGRect(x: 200, y: 300, width: 100, height: 300))
    }

    func testVerticalBarGapLeavesAnAlreadyFittingControlInPlace() {
        let status = CGRect(x: 700, y: 0, width: 100, height: 200)
        let tabs = CGRect(x: 700, y: 620, width: 100, height: 280)
        let frame = CGRect(x: 715, y: 240, width: 70, height: 334)
        XCTAssertEqual(PresentationPlacement.fitting(frame, inside: window, obstacles: [status, tabs],
                                                     preferredMovementAxis: .vertical), frame)
    }

    func testVerticalBarPrefersTheShortDownwardMoveWhenItFits() {
        let status = CGRect(x: 700, y: 0, width: 100, height: 200)
        let tabs = CGRect(x: 700, y: 620, width: 100, height: 280)
        let frame = CGRect(x: 715, y: 180, width: 70, height: 334)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [status, tabs],
                                                   preferredMovementAxis: .vertical)
        XCTAssertEqual(result, CGRect(x: 715, y: 200, width: 70, height: 334))
    }

    func testVerticalBarKeepsTheColumnEvenWhenASidewaysMoveWouldBeShorter() {
        let status = CGRect(x: 700, y: 0, width: 100, height: 240)
        let tabs = CGRect(x: 700, y: 620, width: 100, height: 280)
        let frame = CGRect(x: 715, y: 130, width: 70, height: 334)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [status, tabs],
                                                   preferredMovementAxis: .vertical)
        XCTAssertEqual(result, CGRect(x: 715, y: 240, width: 70, height: 334))
        let nearest = PresentationPlacement.fitting(frame, inside: window, obstacles: [status, tabs])
        XCTAssertEqual(nearest, CGRect(x: 630, y: 130, width: 70, height: 334))
    }

    func testVerticalBarGapAcceptsAnExactFitIncludingClearance() {
        let statusWithClearance = CGRect(x: 692, y: -8, width: 116, height: 294)
        let tabsWithClearance = CGRect(x: 692, y: 620, width: 116, height: 288)
        let frame = CGRect(x: 715, y: 200, width: 70, height: 334)
        let result = PresentationPlacement.fitting(frame, inside: window,
                                                   obstacles: [statusWithClearance, tabsWithClearance], preferredMovementAxis: .vertical)
        XCTAssertEqual(result, CGRect(x: 715, y: 286, width: 70, height: 334))
    }

    func testTooSmallVerticalGapMovesTheWholeControlBesideBothBars() {
        let status = CGRect(x: 700, y: 0, width: 100, height: 300)
        let tabs = CGRect(x: 700, y: 620, width: 100, height: 280)
        let frame = CGRect(x: 715, y: 220, width: 70, height: 334)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [status, tabs],
                                                   preferredMovementAxis: .vertical)
        XCTAssertEqual(result, CGRect(x: 630, y: 220, width: 70, height: 334))
    }

    func testLeftHandVerticalBarMovesIntoContentWhenItsGapIsTooSmall() {
        let status = CGRect(x: 0, y: 0, width: 100, height: 300)
        let tabs = CGRect(x: 0, y: 620, width: 100, height: 280)
        let frame = CGRect(x: 15, y: 220, width: 70, height: 334)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [status, tabs],
                                                   preferredMovementAxis: .vertical)
        XCTAssertEqual(result, CGRect(x: 100, y: 220, width: 70, height: 334))
    }

    func testBottomTabBarMovesContentUpWithoutMovingItSideways() {
        let tabs = CGRect(x: 0, y: 820, width: 800, height: 80)
        let frame = CGRect(x: 300, y: 760, width: 200, height: 100)
        XCTAssertEqual(PresentationPlacement.fitting(frame, inside: window, obstacles: [tabs]),
                       CGRect(x: 300, y: 720, width: 200, height: 100))
    }

    func testCompleteControlBoundsFitAlongsideTheStatusRegion() {
        let bounds = CGRect(x: 16, y: 16, width: 768, height: 868)
        let status = CGRect(x: 0, y: 0, width: 800, height: 68)
        let frame = CGRect(x: 720, y: 40, width: 90, height: 368)
        let result = PresentationPlacement.fitting(frame, inside: bounds, obstacles: [status])
        XCTAssertTrue(bounds.contains(result))
        XCTAssertFalse(result.intersects(status))
        XCTAssertEqual(result.minY, 68)
        XCTAssertEqual(result.size, frame.size)
    }

    func testAsymmetricEdgeInsetsKeepTheFullVerticalWheelInside() {
        let bounds = PresentationInsets(top: 12, left: 24, bottom: 28, right: 40).inset(window)
        let frame = CGRect(x: 770, y: 700, width: 70, height: 318)
        let result = PresentationPlacement.fitting(frame, inside: bounds, obstacles: [])
        XCTAssertEqual(result.maxX, 760)
        XCTAssertEqual(result.maxY, 872)
        XCTAssertEqual(result.size, frame.size)
    }

    func testDivisionKeepsTheLiftInItsSourcePane() {
        let division = CGRect(x: 395, y: 0, width: 10, height: 900)
        let left = PresentationPlacement.pane(containing: CGRect(x: 100, y: 40, width: 48, height: 48),
                                              inside: window, divisions: [division])
        let right = PresentationPlacement.pane(containing: CGRect(x: 650, y: 40, width: 48, height: 48),
                                               inside: window, divisions: [division])
        XCTAssertEqual(left, CGRect(x: 0, y: 0, width: 395, height: 900))
        XCTAssertEqual(right, CGRect(x: 405, y: 0, width: 395, height: 900))
        let result = PresentationPlacement.fitting(CGRect(x: 300, y: 100, width: 318, height: 70),
                                                   inside: left, obstacles: [division])
        XCTAssertTrue(left.contains(result))
    }

    func testHorizontalDivisionKeepsTheSourceBelowTheHinge() {
        let division = CGRect(x: 0, y: 440, width: 800, height: 20)
        let pane = PresentationPlacement.pane(containing: CGRect(x: 200, y: 600, width: 48, height: 48),
                                              inside: window, divisions: [division])
        XCTAssertEqual(pane, CGRect(x: 0, y: 460, width: 800, height: 440))
    }

    func testOversizedContentRetainsItsSizeWhenNoFitExists() {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 1200)
        let result = PresentationPlacement.fitting(frame, inside: window, obstacles: [window])
        XCTAssertEqual(result.size, frame.size)
        XCTAssertEqual(result.midX, window.midX)
        XCTAssertEqual(result.midY, window.midY)
    }

    func testInvalidAndOffscreenObstaclesAreIgnored() {
        let frame = CGRect(x: 100, y: 100, width: 200, height: 200)
        XCTAssertEqual(PresentationPlacement.fitting(frame, inside: window,
                                                     obstacles: [.null, .infinite, .zero, CGRect(x: 900, y: 0, width: 30, height: 30)]), frame)
    }

    func testDestinationIsResolvedUsingTheFinalSizeBeforeTheFlight() {
        let context = PresentationPlacementPlan.Context(
            source: CGRect(x: 20, y: 30, width: 48, height: 48), bounds: window,
            obstacles: [CGRect(x: 0, y: 0, width: 200, height: 68)])
        var plan = PresentationPlacementPlan(contentSize: CGSize(width: 334, height: 74), context: context)
        let destination = plan.frame
        for _ in 0..<120 { plan.updateEnvironment(context) }
        XCTAssertEqual(plan.frame, destination)
        XCTAssertEqual(plan.frame.size, CGSize(width: 334, height: 74))
        XCTAssertFalse(plan.frame.intersects(context.obstacles[0]))
    }

    func testSubpixelLayoutNoiseDoesNotRetargetAFlight() {
        let original = PresentationPlacementPlan.Context(source: CGRect(x: 300, y: 80, width: 48, height: 48),
                                                         bounds: window, obstacles: [])
        var plan = PresentationPlacementPlan(contentSize: CGSize(width: 334, height: 74), context: original)
        let destination = plan.frame
        for jitter in [-0.1, 0.1, -0.01, 0.01] {
            var context = original
            context.source.origin.x += jitter
            plan.updateEnvironment(context)
            XCTAssertEqual(plan.frame, destination)
        }
    }

    func testARealKeyboardChangeRetargetsTheSameFinalContentSize() {
        var context = PresentationPlacementPlan.Context(source: CGRect(x: 300, y: 650, width: 48, height: 48),
                                                        bounds: window, obstacles: [])
        var plan = PresentationPlacementPlan(contentSize: CGSize(width: 100, height: 318), context: context)
        let original = plan.frame
        context.obstacles = [CGRect(x: 0, y: 600, width: 800, height: 300)]
        plan.updateEnvironment(context)
        XCTAssertEqual(plan.frame.maxY, 600)
        XCTAssertEqual(plan.contentSize, original.size)
        context.obstacles = []
        plan.updateEnvironment(context)
        XCTAssertEqual(plan.frame, original)
    }

    func testActualSourceMovementChangesTheDestinationWithoutResizingContent() {
        var context = PresentationPlacementPlan.Context(source: CGRect(x: 300, y: 300, width: 48, height: 48),
                                                        bounds: window, obstacles: [])
        var plan = PresentationPlacementPlan(contentSize: CGSize(width: 334, height: 74), context: context)
        let initial = plan.frame
        context.source.origin.y += 80
        plan.updateEnvironment(context)
        XCTAssertEqual(plan.frame, initial.offsetBy(dx: 0, dy: 80))
    }
}
