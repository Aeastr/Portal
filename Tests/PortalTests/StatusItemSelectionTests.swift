#if os(macOS)
import AppKit
import XCTest
@testable import Portal

@available(macOS 15, *)
@MainActor final class StatusItemSelectionTests: XCTestCase {
    private typealias Layout = StatusItemSelection.Layout
    private let screen = CGRect(x: -1440, y: -300, width: 1440, height: 900)

    func testRetinaAndNonRetinaStatusBars() throws {
        for scale: CGFloat in [1, 2] {
            for width: CGFloat in [38, 44, 90, 164] {
                for height: CGFloat in [22, 24, 33, 38] {
                    let slot = CGRect(x: -420, y: screen.maxY - height, width: width, height: height)
                    let button = slot.insetBy(dx: 8, dy: 0)
                    let layout = try XCTUnwrap(Layout(button: button, window: slot, screen: screen,
                                                      thickness: 22, scale: scale))
                    XCTAssertEqual(layout.slot, slot)
                    XCTAssertEqual(layout.highlight.width, width + 4)
                    XCTAssertEqual(layout.highlight.height, min(height, 24))
                    XCTAssertEqual(layout.highlight.midY, slot.midY, accuracy: 0.5 / scale)
                    XCTAssertEqual(layout.highlight.midX, slot.midX)
                    XCTAssertTrue(screen.contains(layout.highlight))
                }
            }
        }
    }

    func testNewThicknessAndDisplayEdge() throws {
        let slot = CGRect(x: -60, y: 560, width: 60, height: 40)
        let layout = try XCTUnwrap(Layout(button: slot, window: slot, screen: screen, thickness: 32, scale: 2))
        XCTAssertEqual(layout.highlight.maxX, screen.maxX)
        XCTAssertEqual(layout.highlight.height, 34)
        XCTAssertEqual(layout.slot, slot)
    }

    func testRejectsTransientAndOffscreenWindows() {
        let button = CGRect(x: -200, y: 570, width: 32, height: 26)
        for window in [screen, .zero, button.offsetBy(dx: 0, dy: 40), button.offsetBy(dx: -500, dy: 0)] {
            XCTAssertNil(Layout(button: button, window: window, screen: screen, thickness: 22, scale: 2))
        }
    }

    func testGlyphLivesInsideTheNativeButtonForMirroredMenuBars() throws {
        _ = NSApplication.shared
        let item = NSStatusBar.system.statusItem(withLength: 28)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let button = try XCTUnwrap(item.button)
        let first = NSView()
        let second = NSView()
        var selection: StatusItemSelection? = StatusItemSelection(item: item)
        selection?.installContent(first)
        XCTAssertTrue(first.isDescendant(of: button))
        selection?.installContent(second)
        XCTAssertNil(first.superview)
        XCTAssertTrue(second.isDescendant(of: button))
        XCTAssertNil(second.superview?.hitTest(.zero))
        selection = nil
        XCTAssertFalse(second.isDescendant(of: button))
    }

    func testIndicatorKeepsArtworkOnMirroredButton() throws {
        _ = NSApplication.shared
        let item = NSStatusBar.system.statusItem(withLength: 28)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let button = try XCTUnwrap(item.button)
        let selection = StatusItemSelection(item: item)
        selection.installContent(NSView())
        let icon = NSImage(size: NSSize(width: 20, height: 19))
        selection.setImage(icon, contentOnly: true)
        let mirrored = try XCTUnwrap(button.image)
        selection.setIndicatorImage(NSImage(systemSymbolName: "chevron.up", accessibilityDescription: nil))
        let expected = NSScreen.screensHaveSeparateSpaces && NSScreen.screens.count > 1 ? icon : mirrored
        XCTAssertTrue(button.image === expected)
        selection.sync()
        XCTAssertTrue(button.image === expected)
        selection.setIndicatorImage(nil)
        XCTAssertTrue(button.image === mirrored)
    }

    func testNativeMenuKeepsItsOwnButtonAndActions() {
        _ = NSApplication.shared
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(item) }
        item.button?.title = "Example"
        item.menu = NSMenu()
        let original = item.button
        var selection: StatusItemSelection? = StatusItemSelection(item: item)
        selection?.progress = 1
        XCTAssertNil(selection?.frame)
        XCTAssertEqual(selection?.isVisible, false)
        weak var reference = selection
        selection = nil
        XCTAssertNil(reference)
        XCTAssertTrue(item.button === original)
        XCTAssertEqual(item.button?.title, "Example")
    }
}
#endif
