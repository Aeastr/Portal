import XCTest
@testable import Portal

final class SharedElementPlayheadTests: XCTestCase {
    func testInsetSheetOpeningReachesDestinationWithUIKit() {
        var playhead = SharedElementPlayhead()
        // iPhone 18 Pro, 80% detent. The position range was captured before
        // UIKit inset the sheet by eight points on each side.
        playhead.sample(layer: 0.2, probe: nil, interactive: nil, openingSheet: true)
        XCTAssertEqual(playhead.value, 0.2)
        for (layer, probe) in [(0.7141855795, 0.7286868095), (0.9788629000, 0.9987382889),
                               (0.9800995025, 1.0)] {
            playhead.sample(layer: layer, probe: probe, interactive: nil, openingSheet: true)
            XCTAssertEqual(playhead.value, probe)
        }
        playhead.sample(layer: 0.7, probe: 1, interactive: nil)
        XCTAssertEqual(playhead.value, 0.7)
    }

    func testRecordedSheetReleaseContinuesFromGestureProgress() {
        // Device trace, 2026-12-11: the drag ended at 78.86%, then UIKit's
        // remaining-distance spring emitted these local progress measurements.
        let releasedAt = 0.7885572139303483
        let samples = [0.0, 0.02994003146886853, 0.06327895820140814,
                       0.16445040702819802, 0.27729946374893194, 0.38845071196556075,
                       0.9986327290534975, 0.9989610314369204, 1.0]
        var playhead = SharedElementPlayhead()
        playhead.sample(layer: nil, probe: nil, interactive: 0.781592039800995)
        playhead.interactionChanged(isInteractive: false, cancelled: false, percentComplete: releasedAt)
        playhead.selectLayer(startsAtTransitionOrigin: false)
        var previous = releasedAt
        for sample in samples {
            playhead.sample(layer: sample, probe: nil, interactive: nil)
            XCTAssertGreaterThanOrEqual(playhead.value, previous)
            XCTAssertGreaterThanOrEqual(playhead.value, releasedAt)
            previous = playhead.value
        }
        XCTAssertEqual(playhead.value, 1)
        // A local zero used to reset the tile to its full-size destination.
        playhead.sample(layer: 0, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, releasedAt)
    }

    func testRecordedRapidNavigationUsesChangingProbePresentationValues() {
        // Every sample was previously rejected because animationKeys() was empty,
        // although the probe's presentation position was moving with navigation.
        let samples = [0.0, 0.036763837428258284, 0.17267078633263908,
                       0.28162861611907297, 0.3895615211823299, 0.4897128188978754,
                       0.6189848211289852, 0.6902035500292331, 0.7500682802354349,
                       0.7996885350196032, 0.8403593014831852, 0.873390904542599,
                       0.9000144691188373, 0.9213352524968702, 0.9344301313093318,
                       0.9546716373907451, 0.9623970714057848, 0.9707509241448171]
        var playhead = SharedElementPlayhead()
        for sample in samples {
            playhead.sample(layer: nil, probe: sample, interactive: nil)
            XCTAssertEqual(playhead.value, sample)
            XCTAssertEqual(playhead.source, .probe)
        }
    }

    func testCancelledSheetSettlesFromReleaseProgressBackToZero() {
        var playhead = SharedElementPlayhead()
        playhead.sample(layer: nil, probe: nil, interactive: 0.4)
        playhead.interactionChanged(isInteractive: false, cancelled: true, percentComplete: 0.4)
        playhead.selectLayer(startsAtTransitionOrigin: false)
        playhead.sample(layer: 0, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0.4)
        playhead.sample(layer: 0.5, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0.2)
        playhead.sample(layer: 1, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0)
    }

    func testFullTransitionLayerDiscoveredAfterReleaseIsNotScaledTwice() {
        var playhead = SharedElementPlayhead()
        playhead.sample(layer: nil, probe: nil, interactive: 0.4)
        playhead.interactionChanged(isInteractive: false, cancelled: false, percentComplete: 0.4)
        playhead.selectLayer(startsAtTransitionOrigin: true)
        playhead.sample(layer: 0.4, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0.4)
        playhead.sample(layer: 0.7, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0.7)
    }

    func testExistingFullTransitionMeasurementKeepsItsRangeThroughCancellation() {
        var playhead = SharedElementPlayhead()
        playhead.selectLayer(startsAtTransitionOrigin: true)
        playhead.sample(layer: 0.4, probe: nil, interactive: nil)
        playhead.interactionChanged(isInteractive: false, cancelled: true, percentComplete: 0.4)
        playhead.sample(layer: 0.2, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0.2)
        playhead.sample(layer: 0, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0)
    }

    func testSettlingPreservesNativeSpringOvershootAndReversal() {
        var playhead = SharedElementPlayhead()
        playhead.interactionChanged(isInteractive: false, cancelled: false, percentComplete: 0.4)
        playhead.selectLayer(startsAtTransitionOrigin: false)
        playhead.sample(layer: 1.1, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 1.06, accuracy: 0.000001)
        playhead.sample(layer: 0.9, probe: nil, interactive: nil)
        XCTAssertEqual(playhead.value, 0.94, accuracy: 0.000001)
    }

    func testMissingAndInvalidMeasurementsHoldTheLastValidProgress() {
        var playhead = SharedElementPlayhead()
        playhead.sample(layer: nil, probe: nil, interactive: 0.4)
        playhead.sample(layer: .nan, probe: .infinity, interactive: nil)
        XCTAssertEqual(playhead.value, 0.4)
        XCTAssertEqual(playhead.source, .held)
        playhead.sample(layer: nil, probe: nil, interactive: 0.2)
        XCTAssertEqual(playhead.value, 0.2)
    }
}
