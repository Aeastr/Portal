import CoreGraphics
import XCTest
@testable import Portal

final class SharedElementPageProgressTests: XCTestCase {
    // Window-coordinate samples from the device's quick-flick trace, 2026-12-11.
    func testPushFollowsVisiblePageWhenProbeJumpsAhead() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        var playhead = SharedElementPlayhead()
        let samples = [
            (pageX: -21.222089132194355, incomingX: 395.36076045998152, probe: 0.0),
            (pageX: -21.222089132194355, incomingX: 395.36076045998152, probe: 0.6259653568267822),
            (pageX: -56.490136116544022, incomingX: 277.9685469263606, probe: 0.7089272141456604),
            (pageX: -73.427936222679534, incomingX: 221.58986943022381, probe: 0.7754737734794617)
        ]
        for sample in samples {
            let measured = try XCTUnwrap(page.sample(modelFrame: frame(x: -140), visibleFrame: frame(x: sample.pageX),
                                                      isInteractive: false, percentComplete: 0))
            playhead.sample(page: measured, layer: nil, probe: sample.probe, interactive: nil)
            // The outgoing page has a shorter parallax travel, but must agree
            // with the independently measured incoming page's full-width travel.
            XCTAssertEqual(playhead.value, 1 - sample.incomingX / 466, accuracy: 0.000001)
            XCTAssertEqual(playhead.source, .page)
        }
    }

    func testQuickFlickKeepsOnePageMeasurementAcrossRelease() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        let first = try XCTUnwrap(page.sample(modelFrame: frame(x: 169), visibleFrame: frame(x: 24.974357120943409),
                                              isInteractive: true, percentComplete: 0.3626609442060086))
        XCTAssertEqual(page.endFrame?.minX ?? 0, 466, accuracy: 0.000001)
        XCTAssertEqual(first, 24.974357120943409 / 466, accuracy: 0.000001)
        var playhead = SharedElementPlayhead()
        playhead.interactionChanged(isInteractive: false, cancelled: false, percentComplete: 0.7124463519313303)
        var corrected: [Double] = []
        for (pageX, probe) in [(184.08362794399534, 0.38351500034332275), (286.23370393692539, 0.8600373268127441)] {
            let measured = try XCTUnwrap(page.sample(modelFrame: frame(x: 466), visibleFrame: frame(x: pageX),
                                                      isInteractive: false, percentComplete: 0.7124463519313303))
            playhead.sample(page: measured, layer: nil, probe: probe, interactive: nil)
            corrected.append(playhead.value)
        }
        XCTAssertEqual(corrected[0], 0.3950292445, accuracy: 0.000001)
        XCTAssertEqual(corrected[1], 0.6142354162, accuracy: 0.000001)
        XCTAssertLessThan(corrected[1] - corrected[0], 0.22)
    }

    func testPageOvershootContinuesMovingWithoutCollapsingTheTile() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        var playhead = SharedElementPlayhead()
        let destination = CGRect(x: 16, y: 98, width: 350, height: 260)
        let source = CGRect(x: 40, y: 134, width: 72, height: 72)
        for x in [550.39146012163246, 750.38599776842739, 727.62385841425862, 477.9895201319855, 466.0] {
            let raw = try XCTUnwrap(page.sample(modelFrame: frame(x: 466), visibleFrame: frame(x: x),
                                               isInteractive: false, percentComplete: 0.7))
            playhead.sample(page: raw, layer: nil, probe: nil, interactive: nil)
            XCTAssertEqual(playhead.value, x / 466, accuracy: 0.000001)
            let tile = SharedElementFlightGeometry.frame(from: destination, to: source, progress: playhead.value)
            XCTAssertEqual(tile.size, source.size)
            XCTAssertEqual(tile.midX, destination.midX + (source.midX - destination.midX) * x / 466, accuracy: 0.000001)
            XCTAssertTrue(PresentationGeometry.isUsable(tile))
            if x > 466 { XCTAssertNotEqual(tile.origin, source.origin) }
            else { XCTAssertEqual(tile, source) }
        }
    }

    func testCancellationDoesNotReplaceFullTravelWithTheReturningModelFrame() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        _ = page.sample(modelFrame: frame(x: 186.4), visibleFrame: frame(x: 140),
                        isInteractive: true, percentComplete: 0.4)
        let returning = try XCTUnwrap(page.sample(modelFrame: frame(x: 0), visibleFrame: frame(x: 46.6),
                                                  isInteractive: false, percentComplete: 0.4))
        XCTAssertEqual(returning, 0.1, accuracy: 0.000001)
        XCTAssertEqual(page.endFrame?.minX ?? 0, 466, accuracy: 0.000001)
        XCTAssertEqual(page.sample(modelFrame: frame(x: 0), visibleFrame: frame(x: 0),
                                   isInteractive: false, percentComplete: 0.4), 0)
    }

    func testZeroTravelAndUnattachedPagesDoNotInventMeasurements() {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        XCTAssertNil(page.sample(modelFrame: frame(x: 0), visibleFrame: frame(x: 0),
                                 isInteractive: false, percentComplete: 0))
        XCTAssertNil(page.sample(modelFrame: frame(x: 0), visibleFrame: frame(x: 0),
                                 isInteractive: true, percentComplete: 0))
        XCTAssertNil(page.sample(modelFrame: .null, visibleFrame: frame(x: 0),
                                 isInteractive: false, percentComplete: 0))
        XCTAssertNil(page.endFrame)
    }

    private func frame(x: Double) -> CGRect { CGRect(x: x, y: 0, width: 466, height: 678) }
}
