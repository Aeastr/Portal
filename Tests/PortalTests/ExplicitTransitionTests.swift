#if canImport(UIKit) || os(macOS)
import SwiftUI
import XCTest
@testable import Portal

@available(iOS 16, macOS 15, *)
@MainActor final class ExplicitTransitionTests: XCTestCase {
    private final class State: ObservableObject {
        @Published var progress: CGFloat = 0
        @Published var presented = false
        var namespace: Namespace.ID?
        var reduceMotion: Bool?
    }

    private struct Example: View {
        @Namespace var namespace
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @ObservedObject var state: State
        let interactive: Bool

        var body: some View {
            HStack {
                Color.red.frame(width: 20, height: 20)
                    .sharedElementSource(id: 1, in: namespace)
                Color.blue.frame(width: 60, height: 60)
                    .sharedElementDestination(id: 1, in: namespace)
            }
            .background {
                if interactive {
                    Color.clear.sharedElementTransition(progress: state.progress, in: namespace)
                } else {
                    Color.clear.sharedElementTransition(isPresented: state.presented, in: namespace)
                }
            }
            .onAppear {
                state.namespace = namespace
                state.reduceMotion = reduceMotion
            }
        }
    }

    private func exercise(interactive: Bool) async throws {
        let state = State()
        let view = Example(state: state, interactive: interactive)
        let rect = CGRect(x: 100, y: 100, width: 300, height: 180)
        #if os(macOS)
        _ = NSApplication.shared
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        #else
        let window = UIWindow(frame: rect)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        #endif
        try await Task.sleep(for: .milliseconds(150))
        let key = SharedElementKey(id: 1, namespace: try XCTUnwrap(state.namespace))
        let driver = try XCTUnwrap(ElementDriver.active(for: key))
        let reduceMotion = try XCTUnwrap(state.reduceMotion)
        XCTAssertEqual(driver.progress, 0)
        if interactive {
            state.progress = 0.6
            try await Task.sleep(for: .milliseconds(80))
            XCTAssertEqual(driver.progress, reduceMotion ? 1 : 0.6, accuracy: 0.001)
            XCTAssertEqual(driver.isMoving(key), !reduceMotion)
            state.progress = 0.2
            try await Task.sleep(for: .milliseconds(80))
            XCTAssertEqual(driver.progress, reduceMotion ? 0 : 0.2, accuracy: 0.001)
            XCTAssertEqual(driver.isMoving(key), !reduceMotion)
            state.progress = 1
        } else {
            withAnimation(.linear(duration: 0.45)) { state.presented = true }
            try await Task.sleep(for: .milliseconds(180))
            if reduceMotion {
                XCTAssertFalse(driver.isMoving(key))
                XCTAssertTrue(driver.progress == 0 || driver.progress == 1)
            } else {
                XCTAssertTrue(driver.isMoving(key))
            }
        }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(driver.progress, 1)
        XCTAssertFalse(driver.isMoving(key))
        state.progress = 0
        state.presented = false
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertEqual(driver.progress, 0)
        XCTAssertFalse(driver.isMoving(key))
    }

    func testExplicitProgress() async throws { try await exercise(interactive: true) }
    func testAnimatedBoolean() async throws { try await exercise(interactive: false) }

    func testBoundaries() {
        XCTAssertEqual(SharedElementBoundary.automatic.usesScreen(sameWindow: true), false)
        XCTAssertNil(SharedElementBoundary.window.usesScreen(sameWindow: false))
        #if os(macOS)
        XCTAssertEqual(SharedElementBoundary.automatic.usesScreen(sameWindow: false), true)
        XCTAssertEqual(SharedElementBoundary.screen.usesScreen(sameWindow: true), true)
        #else
        XCTAssertNil(SharedElementBoundary.automatic.usesScreen(sameWindow: false))
        #endif
    }
}
#endif
