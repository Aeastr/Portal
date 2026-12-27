#if os(macOS)
import AppKit
import XCTest
@testable import Portal

@available(macOS 15, *)
@MainActor final class MacLiftTests: XCTestCase {
    func test_fittedEndpointsAndSubpixelTravel() {
        let presentation = LiftPresentation()
        let source = CGRect(x: 4, y: 815.5, width: 44, height: 33)
        let limits = CGRect(x: 8, y: 12, width: 984, height: 798)
        let path = presentation.place(size: CGSize(width: 350, height: 167), source: source, limits: limits,
                                      anchor: CGPoint(x: 0.5, y: 1),
                                      offset: CGSize(width: 0, height: limits.maxY - source.maxY))
        XCTAssert(path.destination == CGRect(x: 8, y: 643, width: 350, height: 167))
        XCTAssert(path.frame(at: 0) == source)
        XCTAssert(path.frame(at: 1) == path.destination)
        let delta = path.frame(at: 0.001).midX - source.midX
        XCTAssert(delta > 0 && delta < 0.5)
        XCTAssert(path.bounds(padding: 2).contains(source.union(path.destination)))
    }

    func test_interruptedReturnDoesNotFinishTwice() {
        let presentation = LiftPresentation()
        let parent = NSView()
        let surface = NSView()
        presentation.mount(surface, in: .window(parent), source: .zero)
        presentation.transition(true, animation: nil, changes: {}, completion: nil)
        XCTAssert(presentation.lifetime.phase == .presented)
        var stale = false
        presentation.transition(false, animation: nil, changes: {
            presentation.transition(true, animation: nil, changes: {}, completion: nil)
        }, completion: { stale = true })
        XCTAssert(!stale)
        XCTAssert(presentation.lifetime.phase == .presented)
        XCTAssert(surface.superview === parent)
        presentation.detach()
        XCTAssert(surface.superview == nil)
        XCTAssert(presentation.lifetime.phase == .inline)
    }
}
#endif
