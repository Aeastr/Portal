import CoreGraphics
import XCTest
@testable import Portal

final class SharedElementFlightGeometryTests: XCTestCase {
    private let destination = CGRect(x: 24, y: 98, width: 342, height: 260)
    private let source = CGRect(x: 40, y: 392, width: 72, height: 72)

    func testMovementCrossesTheEndpointWithoutChangingVelocity() {
        let before = SharedElementFlightGeometry.frame(from: destination, to: source, progress: 0.999)
        let atEnd = SharedElementFlightGeometry.frame(from: destination, to: source, progress: 1)
        let after = SharedElementFlightGeometry.frame(from: destination, to: source, progress: 1.001)
        XCTAssertEqual(atEnd, source)
        XCTAssertEqual(atEnd.midX - before.midX, after.midX - atEnd.midX, accuracy: 0.000001)
        XCTAssertEqual(atEnd.midY - before.midY, after.midY - atEnd.midY, accuracy: 0.000001)
        XCTAssertEqual(after.size, source.size)
        XCTAssertEqual(SharedElementFlightGeometry.contentProgress(1.001), 1)
    }

    func testCancelledReturnCanOvershootTheDestinationWithoutExtrapolatingItsAppearance() {
        let frame = SharedElementFlightGeometry.frame(from: destination, to: source, progress: -0.02)
        XCTAssertLessThan(frame.midY, destination.midY)
        XCTAssertEqual(frame.size, destination.size)
        XCTAssertEqual(SharedElementFlightGeometry.contentProgress(-0.02), 0)
        XCTAssertEqual(SharedElementFlightGeometry.frame(from: destination, to: source, progress: 0), destination)
    }

    func testInterruptedPushKeepsFollowingTheReturningSpring() {
        let handoff = SharedElementHandoffProgress(interruptedValue: 0.643084701330146)
        let value = handoff.value(at: 1.02)
        XCTAssertLessThan(value, 0)
        let frame = SharedElementFlightGeometry.frame(from: source, to: destination, progress: value)
        XCTAssertGreaterThan(frame.midY, source.midY)
        XCTAssertEqual(frame.size, source.size)
        XCTAssertEqual(SharedElementFlightGeometry.contentProgress(value), 0)
    }

    func testInvalidProgressCannotCreateInvalidFrames() {
        for value in [Double.nan, .infinity, -.infinity] {
            XCTAssertEqual(SharedElementFlightGeometry.contentProgress(value), 0)
            XCTAssertEqual(SharedElementFlightGeometry.frame(from: destination, to: source, progress: value), destination)
        }
    }
}
