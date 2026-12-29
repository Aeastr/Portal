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
            if x > 466 { XCTAssertNotEqual(tile.origin, source.origin) } else { XCTAssertEqual(tile, source) }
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

    // iOS 18.0 back swipe, 2026-12-26. The model is at its destination throughout.
    func testDragFollowsPageWhoseModelIsAlreadyAtItsDestination() throws {
        let start = CGRect(x: 0, y: 0, width: 393, height: 852)
        let end = start.offsetBy(dx: 393, dy: 0)
        var page = SharedElementPageProgress(startFrame: start)
        XCTAssertNil(page.sample(modelFrame: start, visibleFrame: start, isInteractive: true, percentComplete: 0))
        XCTAssertEqual(page.sample(modelFrame: end, visibleFrame: start, isInteractive: true, percentComplete: 0.13825), 0)
        for (x, percent) in [(108.66667324304581, 0.2765), (163.00000986456871, 0.41476), (271.66402441263199, 0.69126)] {
            let progress = try XCTUnwrap(page.sample(modelFrame: end, visibleFrame: start.offsetBy(dx: x, dy: 0),
                                                     isInteractive: true, percentComplete: percent))
            XCTAssertEqual(progress, percent, accuracy: 0.0001)
        }
        let settling = try XCTUnwrap(page.sample(modelFrame: end, visibleFrame: start.offsetBy(dx: 390.87800380008878, dy: 0),
                                                 isInteractive: false, percentComplete: 0.69126))
        XCTAssertEqual(settling, 390.87800380008878 / 393, accuracy: 0.000001)
        XCTAssertEqual(page.endFrame, end)
    }

    func testPausedScrubTracksTheSettledPageThroughCancellation() throws {
        let start = frame(x: 0)
        let end = frame(x: 393)
        var page = SharedElementPageProgress(startFrame: start)
        let percent = 0.13825
        _ = page.sample(modelFrame: end, visibleFrame: start, isInteractive: true, percentComplete: percent)
        let paused = frame(x: 54.3333366)
        for _ in 0..<2 {
            _ = page.sample(modelFrame: end, visibleFrame: paused, isInteractive: true, percentComplete: percent)
        }
        XCTAssertEqual(page.endFrame, end)
        let held = try XCTUnwrap(page.sample(modelFrame: end, visibleFrame: paused,
                                             isInteractive: true, percentComplete: percent))
        XCTAssertEqual(held, percent, accuracy: 0.00001)
        let returning = try XCTUnwrap(page.sample(modelFrame: start, visibleFrame: frame(x: 39.3),
                                                  isInteractive: false, percentComplete: percent))
        XCTAssertEqual(returning, 0.1, accuracy: 0.000001)
    }

    func testSmoothingSpringPassingThroughScrubPositionDoesNotChangeTravel() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        for x in [0.0, 16, 28, 40, 40] {
            let progress = try XCTUnwrap(page.sample(modelFrame: frame(x: 40), visibleFrame: frame(x: x),
                                                     isInteractive: true, percentComplete: 0.4))
            XCTAssertEqual(progress, x / 100, accuracy: 0.000001)
        }
    }

    func testScrubbedAnimationMayLeaveInAnyDirectionOrScale() throws {
        let start = frame(x: 0)
        let ends = [start.offsetBy(dx: 0, dy: 678), start.offsetBy(dx: -466, dy: 0), start.offsetBy(dx: 186.4, dy: 0),
                    start.insetBy(dx: 466 * 0.3, dy: 678 * 0.3)]
        for end in ends {
            var page = SharedElementPageProgress(startFrame: start)
            for percent in [0.0125, 0.025, 0.3, 0.6, 0.2] {
                let visible = PresentationGeometry.interpolate(from: start, to: end, progress: percent)
                let progress = try XCTUnwrap(page.sample(modelFrame: end, visibleFrame: visible,
                                                         isInteractive: true, percentComplete: percent))
                if percent > 0.0125 { XCTAssertEqual(progress, percent, accuracy: 0.000001) }
            }
            // Cancelling returns the model to the start; the travel stays the same.
            let returning = try XCTUnwrap(page.sample(modelFrame: start,
                                                      visibleFrame: PresentationGeometry.interpolate(from: start, to: end, progress: 0.1),
                                                      isInteractive: false, percentComplete: 0.2))
            XCTAssertEqual(returning, 0.1, accuracy: 0.000001)
        }
    }

    func testShrinkingPageUsesValidModelWhenExtrapolationWouldInvertBounds() throws {
        let start = frame(x: 0)
        let end = start.insetBy(dx: 120, dy: 160)
        var page = SharedElementPageProgress(startFrame: start)
        let visible = PresentationGeometry.interpolate(from: start, to: end, progress: 0.02)
        let first = try XCTUnwrap(page.sample(modelFrame: end, visibleFrame: visible,
                                              isInteractive: true, percentComplete: 0.02))
        XCTAssertEqual(first, 0.02, accuracy: 0.000001)
        XCTAssertEqual(page.endFrame, end)
        let returning = try XCTUnwrap(page.sample(modelFrame: start, visibleFrame: visible,
                                                  isInteractive: false, percentComplete: 0.02))
        XCTAssertEqual(returning, first, accuracy: 0.000001)
    }

    func testFlickReleasedAfterOneSampleUsesTheModelsDestination() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        _ = page.sample(modelFrame: frame(x: 466), visibleFrame: frame(x: 0), isInteractive: true, percentComplete: 0.3)
        let released = try XCTUnwrap(page.sample(modelFrame: frame(x: 466), visibleFrame: frame(x: 233),
                                                 isInteractive: false, percentComplete: 0.3))
        XCTAssertEqual(released, 0.5, accuracy: 0.000001)
    }

    func testModelThatMovesOnlyAfterReleaseRestoresTheRecoveredTravel() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        _ = page.sample(modelFrame: frame(x: 186.4), visibleFrame: frame(x: 140), isInteractive: true, percentComplete: 0.4)
        let released = try XCTUnwrap(page.sample(modelFrame: frame(x: 186.4), visibleFrame: frame(x: 150),
                                                 isInteractive: false, percentComplete: 0.4))
        XCTAssertEqual(released, 150.0 / 466, accuracy: 0.000001)
        let settling = try XCTUnwrap(page.sample(modelFrame: frame(x: 466), visibleFrame: frame(x: 233),
                                                 isInteractive: false, percentComplete: 0.4))
        XCTAssertEqual(settling, 0.5, accuracy: 0.000001)
    }

    func testQuickReleaseKeepsFullTravelWhenPresentationStartsAtRest() throws {
        var page = SharedElementPageProgress(startFrame: frame(x: 0))
        let samples = [(model: 186.4, visible: 0.0, dragging: true),
                       (model: 186.4, visible: 100.0, dragging: false),
                       (model: 466.0, visible: 150.0, dragging: false)]
        for sample in samples {
            let progress = try XCTUnwrap(page.sample(modelFrame: frame(x: sample.model), visibleFrame: frame(x: sample.visible),
                                                     isInteractive: sample.dragging, percentComplete: 0.4))
            XCTAssertEqual(progress, sample.visible / 466, accuracy: 0.000001)
            XCTAssertEqual(try XCTUnwrap(page.endFrame).minX, 466, accuracy: 0.000001)
        }
    }

    func testPartialScrubCanBeConfirmedOnRelease() throws {
        let start = frame(x: 0)
        let end = start.offsetBy(dx: 0, dy: 200)
        let paused = start.offsetBy(dx: 0, dy: 80)
        var page = SharedElementPageProgress(startFrame: start)
        _ = page.sample(modelFrame: end, visibleFrame: paused, isInteractive: true, percentComplete: 0.4)
        let released = try XCTUnwrap(page.sample(modelFrame: end, visibleFrame: paused,
                                                 isInteractive: false, percentComplete: 0.4))
        XCTAssertEqual(released, 0.4, accuracy: 0.000001)
        XCTAssertEqual(page.endFrame, end)
        let returning = try XCTUnwrap(page.sample(modelFrame: start, visibleFrame: start.offsetBy(dx: 0, dy: 20),
                                                  isInteractive: false, percentComplete: 0.4))
        XCTAssertEqual(returning, 0.1, accuracy: 0.000001)
    }

    // iOS 27 rounds the model to a pixel, so a tiny advance can leave it in place.
    func testRoundedModelThatFollowsTheFingerKeepsItsRecoveredTravel() throws {
        let start = CGRect(x: 0, y: 0, width: 402, height: 874)
        var page = SharedElementPageProgress(startFrame: start)
        for (model, visible, percent) in [(55.666666666666629, 0.0, 0.1385), (55.666666666666629, 9.0, 0.1390),
                                          (74.333333333333314, 36.900928685474781, 0.1849), (130, 96.646472464852309, 0.3234)] {
            let progress = try XCTUnwrap(page.sample(modelFrame: start.offsetBy(dx: model, dy: 0),
                                                     visibleFrame: start.offsetBy(dx: visible, dy: 0),
                                                     isInteractive: true, percentComplete: percent))
            XCTAssertEqual(progress, visible / 402, accuracy: 0.001)
        }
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
