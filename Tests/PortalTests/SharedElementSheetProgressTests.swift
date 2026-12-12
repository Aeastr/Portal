import CoreGraphics
import XCTest
@testable import Portal

final class SharedElementSheetProgressTests: XCTestCase {
    private let window = CGRect(x: 0, y: 0, width: 951, height: 669)
    private let restingSheet = CGRect(x: 149, y: 8, width: 653, height: 661)
    private let destination = CGRect(x: 165, y: 150, width: 621, height: 260)
    private let source = CGRect(x: 40, y: 392.6666666666667, width: 72, height: 72)

    func testInsetFlickPreservesReleaseAndSettlesBeyondWindowEdge() throws {
        let motion = SharedElementSheetProgress(restingFrame: sheet(y: 235.7893864),
                                                containerFrame: CGRect(x: 0, y: 0, width: 402, height: 874))
        let end = 892.1227197
        let distance = end - motion.restingFrame.minY
        var release = SharedElementSheetProgress.Release()
        let drag = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: 690)))
        _ = release.adjust(drag, interactive: true, modelDisplacement: drag.displacement)
        XCTAssertEqual(release.adjust(drag, interactive: false, modelDisplacement: distance).progress, drag.progress)
        let beyond = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: end + 12)))
        XCTAssertGreaterThan(release.adjust(beyond, interactive: false, modelDisplacement: distance).progress, 1)
        let final = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: end)))
        XCTAssertEqual(release.adjust(final, interactive: false, modelDisplacement: distance).progress, 1, accuracy: 1e-8)
    }

    func testTapDismissalUsesModelEndpointWithoutAPrecedingDrag() throws {
        let resting = CGRect(x: 8, y: 127 + 1.0 / 3, width: 450, height: 542 + 2.0 / 3)
        let motion = SharedElementSheetProgress(restingFrame: resting,
                                                containerFrame: CGRect(x: 0, y: 0, width: 466, height: 678))
        let avatar = CGRect(x: 338, y: 28, width: 40, height: 40)
        for endY: CGFloat in [670, 678, 696] {
            var release = SharedElementSheetProgress.Release()
            let initial = try XCTUnwrap(motion.sample(visibleFrame: resting))
            XCTAssertEqual(release.adjust(initial, interactive: false, modelDisplacement: 0).progress, 0)
            let distance = endY - resting.minY
            for fraction in [0.25, 0.9, 1.01, 1.0] {
                let frame = resting.offsetBy(dx: 0, dy: distance * fraction)
                let sample = try XCTUnwrap(motion.sample(visibleFrame: frame))
                let adjusted = release.adjust(sample, interactive: false, modelDisplacement: distance)
                XCTAssertEqual(adjusted.progress, fraction, accuracy: 1e-8)
                if fraction == 1 {
                    let image = CGRect(x: 24, y: endY + 16, width: 418, height: 418)
                    XCTAssertEqual(adjusted.elementFrame(visibleDestination: image, source: avatar), avatar)
                }
            }
        }
    }

    func testDuoFlickEndsAtInsetBottomWithoutResizingAtHandoff() throws {
        let resting = CGRect(x: 8, y: 127 + 1.0 / 3, width: 450, height: 542 + 2.0 / 3)
        let motion = SharedElementSheetProgress(restingFrame: resting,
                                                containerFrame: CGRect(x: 0, y: 0, width: 466, height: 678))
        let avatar = CGRect(x: 338, y: 28, width: 40, height: 40)
        var release = SharedElementSheetProgress.Release()
        let drag = try XCTUnwrap(motion.sample(visibleFrame: resting.offsetBy(dx: 0, dy: 194)))
        _ = release.adjust(drag, interactive: true, modelDisplacement: 252)
        XCTAssertEqual(release.adjust(drag, interactive: false, modelDisplacement: 252).progress, drag.progress)
        let distance = 670 - resting.minY
        XCTAssertEqual(release.adjust(drag, interactive: false, modelDisplacement: distance).progress, drag.progress)
        let overshoot = try XCTUnwrap(motion.sample(visibleFrame: resting.offsetBy(dx: 0, dy: distance + 4)))
        XCTAssertGreaterThan(release.adjust(overshoot, interactive: false, modelDisplacement: distance).progress, 1)
        let final = try XCTUnwrap(motion.sample(visibleFrame: resting.offsetBy(dx: 0, dy: distance)))
        let landing = release.adjust(final, interactive: false, modelDisplacement: distance)
        let image = CGRect(x: 24, y: 686, width: 418, height: 418)
        XCTAssertEqual(landing.elementFrame(visibleDestination: image, source: avatar), avatar)
    }

    func testRecordedDragAndReversalFollowVisibleSheetPosition() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        // Presentation positions and coordinator progress from the device trace.
        let samples = [(28.333333333333314, 0.030761472516389325),
                       (55.333333333333314, 0.07160867372667677),
                       (123.33333333333331, 0.17448310640443773),
                       (177.0, 0.2556732223903177),
                       (99.0, 0.13767019667170954),
                       (10.0, 0.0030257186081694403)]
        for (y, expected) in samples {
            let sample = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: y)))
            XCTAssertEqual(sample.progress, expected, accuracy: 0.000001)
            let frame = sample.elementFrame(visibleDestination: destination.offsetBy(dx: 0, dy: y - 8), source: source)
            XCTAssertEqual(frame, PresentationGeometry.interpolate(from: destination, to: source, progress: sample.progress))
            XCTAssertTrue(PresentationGeometry.isUsable(frame))
        }
    }

    func testThreeRecordedUpwardOvershootsStayWithTheFullSizeDestination() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        // The old fallback divided changing sheet bounds by a subpoint height
        // difference and reported 900%, 1100%, and 1200% dismissal progress.
        let samples = [(selectedHeight: 661.6666666666666, finalHeight: 667.0, elementY: 144.0, oldProgress: 9.0),
                       (selectedHeight: 661.6666666666666, finalHeight: 668.3333333333334, elementY: 142.66666666666669, oldProgress: 11.0),
                       (selectedHeight: 661.3333333333334, finalHeight: 665.0, elementY: 146.0, oldProgress: 12.0)]
        for recorded in samples {
            let old = try XCTUnwrap(PresentationGeometry.progress(
                from: [0, 0, 653, 661], to: [0, 0, 653, recorded.selectedHeight],
                current: [0, 0, 653, recorded.finalHeight]))
            XCTAssertEqual(old, recorded.oldProgress, accuracy: 0.000001)
            let visible = sheet(y: 669 - recorded.finalHeight, height: recorded.finalHeight)
            let sample = try XCTUnwrap(motion.sample(visibleFrame: visible))
            XCTAssertLessThan(sample.progress, 0)
            XCTAssertEqual(SharedElementFlightGeometry.contentProgress(sample.progress), 0)
            let liveElement = CGRect(x: 165, y: recorded.elementY, width: 621, height: 260)
            let frame = sample.elementFrame(visibleDestination: liveElement, source: source)
            XCTAssertEqual(frame, liveElement)
            XCTAssertTrue(PresentationGeometry.isUsable(frame))
        }
    }

    func testChangingBoundsAloneCannotAdvanceTheDismissal() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        for height in [661.3333333333334, 663, 667, 668.3333333333334, 661] {
            let sample = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: 8, height: height)))
            XCTAssertEqual(sample.progress, 0)
            XCTAssertEqual(sample.elementFrame(visibleDestination: destination, source: source), destination)
        }
    }

    func testDragReleaseAndRubberBandReuseOneElementPath() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        let first = try XCTUnwrap(motion.sample(visibleFrame: restingSheet))
        let path = first.elementPath(visibleDestination: destination, source: source)
        for displacement in [0.0, 127.3333333333, 304.44, 661, 665.83, 660.9, -6, -0.2, 0] {
            let sample = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: 8 + displacement)))
            let liveElement = destination.offsetBy(dx: 0, dy: displacement)
            let next = sample.elementPath(visibleDestination: liveElement, source: source)
            XCTAssertTrue(path.hasSameLayout(as: next))
            let evaluated = path.frame(at: sample.progress)
            let measured = sample.elementFrame(visibleDestination: liveElement, source: source)
            XCTAssertEqual(evaluated.minY, measured.minY, accuracy: 0.000001)
            XCTAssertEqual(evaluated.size, measured.size)
        }
    }

    func testElementLayoutChangesRemainSeparateFromSheetTranslation() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        let sample = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: 135)))
        let path = sample.elementPath(visibleDestination: destination.offsetBy(dx: 0, dy: 127), source: source)
        let relaidOut = destination.offsetBy(dx: 4, dy: 130)
        let next = sample.elementPath(visibleDestination: relaidOut, source: source)
        XCTAssertFalse(path.hasSameLayout(as: next))
        XCTAssertEqual(next.start, destination.offsetBy(dx: 4, dy: 3))
        XCTAssertEqual(next.frame(at: 1), source)
    }

    func testReleaseAndCancellationKeepTheSameFullTravel() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        // No new denominator is selected when UIKit installs its release spring.
        for y in [8.0, 103, 135.33333333333337, 167.68403302381438, 244.77414003511274, 669,
                  244.77414003511274, 135.33333333333337, 8] {
            let sample = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: y)))
            XCTAssertEqual(sample.progress, (y - 8) / 661, accuracy: 0.000001)
        }
    }

    func testDismissalPastWindowEdgeKeepsMovingWithPositiveSourceSize() throws {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        let sample = try XCTUnwrap(motion.sample(visibleFrame: sheet(y: 800)))
        XCTAssertGreaterThan(sample.progress, 1)
        let frame = sample.elementFrame(visibleDestination: destination.offsetBy(dx: 0, dy: 792), source: source)
        XCTAssertEqual(frame.size, source.size)
        XCTAssertNotEqual(frame.origin, source.origin)
        XCTAssertLessThan(hypot(frame.midX - source.midX, frame.midY - source.midY), source.width)
    }

    func testRecordedSheetSpringDoesNotFreezeForItsLastThreeHundredMilliseconds() throws {
        let motion = SharedElementSheetProgress(restingFrame: CGRect(x: 8, y: 8, width: 450, height: 670),
                                                containerFrame: CGRect(x: 0, y: 0, width: 466, height: 678))
        let destination = CGRect(x: 24, y: 98, width: 342, height: 260)
        // The first 100% crossing was followed by roughly 300 ms of native settling.
        let displacements = [669.5882709821066, 671.8706818421682, 674.8061847686768,
                             673.9879957834879, 670.0]
        var frames: [CGRect] = []
        var playhead = SharedElementPlayhead()
        for displacement in displacements {
            let sample = try XCTUnwrap(motion.sample(visibleFrame: CGRect(x: 8, y: 8 + displacement, width: 450, height: 670)))
            playhead.sample(sheet: sample.progress, layer: nil, probe: nil, interactive: nil)
            XCTAssertEqual(playhead.value, displacement / 670, accuracy: 0.000001)
            frames.append(sample.elementFrame(visibleDestination: destination.offsetBy(dx: 0, dy: displacement), source: source))
        }
        XCTAssertLessThan(frames[0].midY, source.midY)
        XCTAssertGreaterThan(frames[1].midY, source.midY)
        XCTAssertGreaterThan(frames[2].midY, frames[1].midY)
        XCTAssertLessThan(frames[3].midY, frames[2].midY)
        XCTAssertEqual(frames[4], source)
        XCTAssertTrue(frames.allSatisfy(PresentationGeometry.isUsable))
    }

    func testSheetMeasurementTakesPrecedenceOverRubberBandBoundsAndProbe() {
        var playhead = SharedElementPlayhead()
        playhead.sample(sheet: 0, layer: 12, probe: 0.5, interactive: 0.0010085728693898207)
        XCTAssertEqual(playhead.value, 0)
        XCTAssertEqual(playhead.source, .sheet)
        playhead.sample(sheet: nil, layer: nil, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0)
        XCTAssertEqual(playhead.source, .held)
    }

    func testMissingFramesAndZeroTravelDoNotInventProgress() {
        let motion = SharedElementSheetProgress(restingFrame: restingSheet, containerFrame: window)
        XCTAssertNil(motion.sample(visibleFrame: .null))
        XCTAssertNil(motion.sample(visibleFrame: .zero))
        XCTAssertNil(SharedElementSheetProgress(restingFrame: sheet(y: 669), containerFrame: window)
            .sample(visibleFrame: sheet(y: 669)))
    }

    private func sheet(y: Double, height: Double = 661) -> CGRect {
        CGRect(x: 149, y: y, width: 653, height: height)
    }
}
