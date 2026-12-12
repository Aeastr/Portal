import XCTest
@testable import Portal

final class CollapsingHeaderLayoutTests: XCTestCase {
    private let expanded = CollapsingHeaderLayout.Frames(
        title: CGRect(x: 40, y: 196, width: 280, height: 34),
        accessory: CGRect(x: 148, y: 120, width: 64, height: 64))
    private let compact = CollapsingHeaderLayout.Frames(
        title: CGRect(x: 120, y: 60, width: 180, height: 22),
        accessory: CGRect(x: 87, y: 58.5, width: 25, height: 25))

    func testNavigationSubtitleSharesSpaceWithTheTitleAndAccessory() {
        let title = CGSize(width: 70, height: 20)
        let subtitle = CGSize(width: 110, height: 15)
        let slot = CGSize(width: 150, height: 44)
        let image = CGSize(width: 64, height: 64)
        let side = CollapsingHeaderLayout.Compact(title: title, subtitle: subtitle, accessory: image,
                                                  horizontal: true, height: slot.height, imageLimit: 25)
        XCTAssertEqual(side.preferredWidth, 143)
        for rtl in [true, false] {
            let frames = side.frames(in: slot, title: title, rightToLeft: rtl)
            XCTAssertEqual(abs(frames.title.midX - frames.accessory.midX), 75.5)
            XCTAssertEqual(frames.title.maxY + subtitle.height, slot.height - frames.title.minY)
        }
        let stack = CollapsingHeaderLayout.Compact(title: title, subtitle: subtitle, accessory: image,
                                                   horizontal: false, height: slot.height, imageLimit: 25)
        XCTAssertEqual(stack.titleSpace(in: slot).height, title.height)
        XCTAssertEqual(stack.accessory.height, 7)
        let small = CollapsingHeaderLayout.Compact(title: title, subtitle: subtitle, accessory: .zero,
                                                   horizontal: true, height: 32, imageLimit: 25)
        XCTAssertEqual(small.subtitle, .zero)
        XCTAssertEqual(small.preferredWidth, title.width)
    }

    func testTitleOnlyWaitsForInlineImageToClearToolbar() {
        let plan = makePlan(movesAccessory: false)
        XCTAssertEqual(plan.start, expanded.accessory.maxY - 88)
        XCTAssertEqual(plan.progress(at: plan.start), 0)
        XCTAssertLessThanOrEqual(plan.frames(at: plan.start).accessory.maxY, 88)
        XCTAssertGreaterThan(plan.end - plan.start, 0)
    }

    func testExpandedAccessorySizeChangesCollapseInterval() {
        let first = makePlan()
        var larger = expanded
        larger.accessory.size.height = 144
        larger.title.origin.y += 80
        let second = CollapsingHeaderLayout(expanded: larger, compact: compact,
                                            movesTitle: true, movesAccessory: true, toolbarBottom: 88)
        XCTAssertEqual(second.end - first.end, 80)
    }

    func testEndpointsMatchRealContentAndScrollIsAppliedOnce() {
        let plan = makePlan()
        let start = plan.frames(at: plan.start)
        XCTAssertEqual(start.title, expanded.title.offsetBy(dx: 0, dy: -plan.start))
        XCTAssertEqual(start.accessory, expanded.accessory.offsetBy(dx: 0, dy: -plan.start))
        XCTAssertEqual(plan.frames(at: plan.end), compact)
        XCTAssertEqual(plan.frames(at: plan.end + 500), compact)
        let half = plan.frames(at: (plan.start + plan.end) / 2)
        XCTAssertEqual(half.title.midY, (start.title.midY + compact.title.midY) / 2, accuracy: 0.001)
    }

    func testLongTitleNeverIntersectsAccessoryAndMovesMonotonically() {
        for rtl in [false, true] {
            for titleHeight: CGFloat in [34, 68, 104] {
                var source = expanded
                source.title.size.height = titleHeight
                var target = compact
                if rtl {
                    target.title.origin.x = 60
                    target.accessory.origin.x = target.title.maxX + 8
                }
                let plan = CollapsingHeaderLayout(expanded: source, compact: target,
                                                  movesTitle: true, movesAccessory: true, toolbarBottom: 88)
                var previousY = CGFloat.greatestFiniteMagnitude
                for step in 0...200 {
                    let offset = plan.start + (plan.end - plan.start) * CGFloat(step) / 200
                    let frames = plan.frames(at: offset)
                    XCTAssertFalse(frames.title.insetBy(dx: -3.9, dy: -3.9).intersects(
                        frames.accessory.insetBy(dx: -3.9, dy: -3.9)), "step \(step), RTL \(rtl)")
                    XCTAssertLessThanOrEqual(frames.title.midY, previousY + 0.001)
                    previousY = frames.title.midY
                }
            }
        }
    }

    func testReversalAndRestorationAreFunctionsOfActualOffset() {
        let plan = makePlan()
        let offset = plan.start + (plan.end - plan.start) * 0.63
        let first = plan.frames(at: offset)
        _ = plan.frames(at: plan.end)
        _ = plan.frames(at: -60)
        XCTAssertEqual(plan.frames(at: offset), first)
        XCTAssertEqual(plan.progress(at: offset), 0.63, accuracy: 0.001)
    }

    func testGeometryIsContinuousAtBothHandoffs() {
        let plan = makePlan()
        for boundary in [plan.start, plan.end] {
            let before = plan.frames(at: boundary - 0.00001)
            let after = plan.frames(at: boundary + 0.00001)
            XCTAssertEqual(before.title.midY, after.title.midY, accuracy: 0.001)
            XCTAssertEqual(before.accessory.midY, after.accessory.midY, accuracy: 0.001)
            XCTAssertEqual(before.accessory.midX, after.accessory.midX, accuracy: 0.001)
        }
    }

    func testSnappingUsesReachableScrollEndpoints() {
        let plan = makePlan()
        let middle = (plan.start + plan.end) / 2
        XCTAssertEqual(plan.snapOffset(from: middle, towardEnd: true, maximum: 1000), plan.end)
        XCTAssertEqual(plan.snapOffset(from: middle, towardEnd: false, maximum: 1000), plan.start)
        XCTAssertNil(plan.snapOffset(from: middle, towardEnd: true, maximum: middle))
        XCTAssertNil(plan.snapOffset(from: plan.end, towardEnd: nil, maximum: 1000))
    }

    func testAccessoryOnlyLeavesTitleInScrollHierarchy() {
        let plan = CollapsingHeaderLayout(expanded: expanded, compact: compact,
                                          movesTitle: false, movesAccessory: true, toolbarBottom: 88)
        XCTAssertEqual(plan.frames(at: plan.end).title, expanded.title.offsetBy(dx: 0, dy: -plan.end))
        XCTAssertEqual(plan.frames(at: plan.end).accessory, compact.accessory)
    }

    private func makePlan(movesAccessory: Bool = true) -> CollapsingHeaderLayout {
        .init(expanded: expanded, compact: compact, movesTitle: true, movesAccessory: movesAccessory, toolbarBottom: 88)
    }
}
