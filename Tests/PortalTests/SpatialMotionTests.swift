import XCTest
@testable import Portal

final class SpatialMotionTests: XCTestCase {
    func testElevation() {
        XCTAssertEqual(SpatialMotion.elevation(24, presented: true, reduceMotion: false), 24)
        XCTAssertEqual(SpatialMotion.elevation(24, presented: false, reduceMotion: false), 0)
        XCTAssertEqual(SpatialMotion.elevation(24, presented: true, reduceMotion: true), 0)
        for value: CGFloat in [-1, .nan, .infinity] {
            XCTAssertEqual(SpatialMotion.elevation(value, presented: true, reduceMotion: false), 0)
        }
    }

    func testArcCanBeScrubbedInEitherDirection() {
        for progress: CGFloat in [0, 0.25, 0.5, 0.75, 1] {
            let forward = SpatialMotion.arc(32, progress: progress, reduceMotion: false)
            XCTAssertEqual(forward, SpatialMotion.arc(32, progress: 1 - progress, reduceMotion: false))
            XCTAssertEqual(SpatialMotion.arc(32, progress: progress, reduceMotion: true), 0)
        }
        XCTAssertEqual(SpatialMotion.arc(32, progress: 0.5, reduceMotion: false), 32)
        XCTAssertEqual(SpatialMotion.arc(32, progress: 0.25, reduceMotion: false), 24)
        for progress: CGFloat in [-1, 0, 1, 2, .nan, .infinity] {
            XCTAssertEqual(SpatialMotion.arc(32, progress: progress, reduceMotion: false), 0)
        }
    }

    #if os(visionOS)
    @MainActor
    func testVolumeRestorationAndOverlappingLifetimes() {
        let volume = LiftVolume<String>(id: "record")
        let first = UUID()
        let second = UUID()
        XCTAssertFalse(volume.isPresented("Blue"))
        volume.register("Blue", token: first)
        volume.register("Blue", token: second)
        volume.unregister(first)
        XCTAssertTrue(volume.isPresented("Blue"))
        XCTAssertFalse(volume.isPresented("Gold"))
        volume.unregister(second)
        XCTAssertFalse(volume.isPresented("Blue"))
    }
    #endif
}
