import XCTest
import CoreGraphics
@testable import Portal

final class PresentationGeometryTests: XCTestCase {
    func testExpandedContentKeepsItsSourceCenter() {
        let source = CGRect(x: 100, y: 200, width: 88, height: 52)
        let result = PresentationGeometry.alignedFrame(size: CGSize(width: 318, height: 70),
                                                       source: source, anchor: CGPoint(x: 0.5, y: 0.5))
        XCTAssertEqual(result.midX, source.midX)
        XCTAssertEqual(result.midY, source.midY)
        XCTAssertEqual(source.size, CGSize(width: 88, height: 52))
    }

    func testTopLeadingPlacementPreservesOrigin() {
        let source = CGRect(x: 80, y: 120, width: 40, height: 50)
        let result = PresentationGeometry.alignedFrame(size: CGSize(width: 200, height: 300),
                                                       source: source, anchor: .zero)
        XCTAssertEqual(result.origin, source.origin)
    }

    func testFittingChangesPositionWithoutShrinking() {
        let content = CGRect(x: -20, y: 850, width: 318, height: 70)
        let result = PresentationGeometry.fitting(content, inside: CGRect(x: 8, y: 60, width: 374, height: 700))
        XCTAssertEqual(result, CGRect(x: 8, y: 690, width: 318, height: 70))
    }

    func testOversizedContentIsCenteredAndKeepsItsScale() {
        let content = CGRect(x: -200, y: -100, width: 600, height: 900)
        let limits = CGRect(x: 10, y: 50, width: 300, height: 700)
        let result = PresentationGeometry.fitting(content, inside: limits)
        XCTAssertEqual(result.size, content.size)
        XCTAssertEqual(result.midX, limits.midX)
        XCTAssertEqual(result.midY, limits.midY)
    }

    func testSpringOvershootIsNotClamped() {
        let result = PresentationGeometry.interpolate(from: CGRect(x: 0, y: 0, width: 50, height: 40),
                                                      to: CGRect(x: 100, y: 200, width: 100, height: 80), progress: 1.1)
        XCTAssertEqual(result.minX, 110, accuracy: 0.001)
        XCTAssertEqual(result.width, 105, accuracy: 0.001)
    }

    func testInvalidFramesAreRejected() {
        XCTAssertFalse(PresentationGeometry.isUsable(.null))
        XCTAssertFalse(PresentationGeometry.isUsable(.infinite))
        XCTAssertFalse(PresentationGeometry.isUsable(.zero))
        XCTAssertTrue(PresentationGeometry.isUsable(CGRect(x: -10, y: -10, width: 20, height: 20)))
    }

    func testNativeProgressTracksMotionInsteadOfElapsedTime() {
        XCTAssertEqual(PresentationGeometry.progress(from: [400, 0], to: [0, 0], current: [300, 0]), 0.25)
        XCTAssertEqual(PresentationGeometry.progress(from: [0, 800], to: [0, 100], current: [0, 450]), 0.5)
    }

    func testNativeProgressPreservesOvershootAndReversal() {
        XCTAssertEqual(PresentationGeometry.progress(from: [0], to: [100], current: [110]), 1.1)
        XCTAssertEqual(PresentationGeometry.progress(from: [0], to: [100], current: [75]), 0.75)
        XCTAssertEqual(PresentationGeometry.progress(from: [0], to: [100], current: [25]), 0.25)
    }

    func testUnchangedOrInvalidNativeMotionDoesNotInventProgress() {
        XCTAssertNil(PresentationGeometry.progress(from: [1, 1], to: [1, 1], current: [1, 1]))
        XCTAssertNil(PresentationGeometry.progress(from: [0], to: [1, 2], current: [0]))
        XCTAssertNil(PresentationGeometry.progress(from: [0], to: [1], current: [.nan]))
    }
}
