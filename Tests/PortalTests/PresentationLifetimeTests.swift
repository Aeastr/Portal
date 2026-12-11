import XCTest
@testable import Portal

final class PresentationLifetimeTests: XCTestCase {
    func testContentRemainsLiftedUntilReturnFinishes() {
        var lifetime = PresentationLifetime()
        let opening = lifetime.setPresented(true)
        XCTAssertTrue(lifetime.complete(generation: opening))
        XCTAssertEqual(lifetime.phase, .presented)
        let closing = lifetime.setPresented(false)
        XCTAssertTrue(lifetime.occupiesPresentationLayer)
        XCTAssertTrue(lifetime.complete(generation: closing))
        XCTAssertFalse(lifetime.occupiesPresentationLayer)
    }

    func testReopeningRejectsOldReturnCompletion() {
        var lifetime = PresentationLifetime()
        _ = lifetime.setPresented(true)
        let closing = lifetime.setPresented(false)
        let reopened = lifetime.setPresented(true)
        XCTAssertFalse(lifetime.complete(generation: closing))
        XCTAssertTrue(lifetime.occupiesPresentationLayer)
        XCTAssertTrue(lifetime.complete(generation: reopened))
        XCTAssertEqual(lifetime.phase, .presented)
    }

    func testClosingDuringOpeningRejectsOldOpeningCompletion() {
        var lifetime = PresentationLifetime()
        let opening = lifetime.setPresented(true)
        let closing = lifetime.setPresented(false)
        XCTAssertFalse(lifetime.complete(generation: opening))
        XCTAssertEqual(lifetime.phase, .returning)
        XCTAssertTrue(lifetime.complete(generation: closing))
        XCTAssertEqual(lifetime.phase, .inline)
    }

    func testSourceRemovalInvalidatesPendingCompletions() {
        var lifetime = PresentationLifetime()
        let opening = lifetime.setPresented(true)
        lifetime.reset()
        XCTAssertFalse(lifetime.complete(generation: opening))
        XCTAssertEqual(lifetime.phase, .inline)
    }

    func testCompletionIsAppliedOnce() {
        var lifetime = PresentationLifetime()
        let generation = lifetime.setPresented(true)
        XCTAssertTrue(lifetime.complete(generation: generation))
        XCTAssertFalse(lifetime.complete(generation: generation))
    }
}
