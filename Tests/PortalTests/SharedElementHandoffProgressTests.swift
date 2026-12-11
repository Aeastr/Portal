import CoreGraphics
import XCTest
@testable import Portal

final class SharedElementHandoffProgressTests: XCTestCase {
    func testCaughtPushKeepsItsPoseAndCanReturnAllTheWayToSource() {
        // Successful push completions immediately followed by interactive pops
        // in the device trace. None had actually reached its destination pose.
        let interruptions = [0.643084701330146, 0.83665, 0.83189, 0.7350, 0.72426]
        let source = CGRect(x: 40, y: 236, width: 72, height: 72)
        let destination = CGRect(x: 16, y: 98, width: 350, height: 260)
        for interrupted in interruptions {
            let handoff = SharedElementHandoffProgress(interruptedValue: interrupted)
            XCTAssertEqual(handoff.value(at: 0), interrupted)
            XCTAssertEqual(PresentationGeometry.interpolate(from: source, to: destination, progress: handoff.value(at: 0)),
                           PresentationGeometry.interpolate(from: source, to: destination, progress: interrupted))
            XCTAssertEqual(handoff.value(at: 0.5), interrupted / 2, accuracy: 0.000001)
            XCTAssertEqual(handoff.value(at: 1), 0)
        }
    }

    func testCancellingCaughtPopContinuesFromReleaseAndFinishesAtFullDestination() {
        var handoff = SharedElementHandoffProgress(interruptedValue: 0.643084701330146)
        let release = 0.1853
        let releaseValue = handoff.value(at: release)
        handoff.cancel(at: release)
        XCTAssertEqual(handoff.value(at: release), releaseValue, accuracy: 0.000001)
        XCTAssertEqual(handoff.value(at: release / 2), (releaseValue + 1) / 2, accuracy: 0.000001)
        // Repeated sampling of the same settlement must not restart the mapping.
        handoff.cancel(at: release / 2)
        XCTAssertEqual(handoff.value(at: release / 2), (releaseValue + 1) / 2, accuracy: 0.000001)
        XCTAssertEqual(handoff.value(at: 0), 1, accuracy: 0.000001)
    }

    func testImmediateCancellationAndMissingMeasurementsRemainFinite() {
        var handoff = SharedElementHandoffProgress(interruptedValue: 0.7)
        XCTAssertEqual(handoff.value(at: .nan), 0.7)
        handoff.cancel(at: 0)
        XCTAssertEqual(handoff.value(at: 0), 1)
        XCTAssertTrue(handoff.value(at: .infinity).isFinite)
    }
}
