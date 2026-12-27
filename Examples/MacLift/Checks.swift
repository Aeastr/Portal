@testable import Portal
import AppKit
import SwiftUI

private struct Editor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSTextField { NSTextField(string: "Target") }
    func updateNSView(_ nsView: NSTextField, context: Context) {}
}

private struct Probe: View {
    @State private var token = UUID()
    let expanded: Bool
    let report: (UUID) -> Void

    var body: some View {
        Editor().frame(width: 84, height: 24)
            .frame(width: expanded ? 260 : 100, height: expanded ? 140 : 36)
            .background(Color.accentColor)
            .onChange(of: expanded, initial: true) { report(token) }
    }
}

@Observable @MainActor private final class Model {
    var open = false
}

private struct Fixture: View {
    @Bindable var model: Model
    let report: (UUID) -> Void

    var body: some View {
        Lift(isPresented: $model.open) {
            Probe(expanded: model.open, report: report)
        }
        .frame(width: 120, height: 48)
        .clipped()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }
}

private extension NSView {
    func descendant<T: NSView>(_ type: T.Type) -> T? {
        if let match = self as? T { return match }
        for child in subviews {
            if let match = child.descendant(type) { return match }
        }
        return nil
    }
}

@MainActor private func check(_ success: Bool, _ description: String) {
    print(success ? "PASS" : "FAIL", description)
    if !success { exit(1) }
}

@MainActor func runChecks() {
    _ = NSApplication.shared
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
                          styleMask: [.titled, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    let model = Model()
    var tokens = [UUID]()
    let content = NSHostingView(rootView: Fixture(model: model) { tokens.append($0) })
    content.sizingOptions = []
    window.contentView = content
    func settle(_ duration: TimeInterval = 0.06) {
        content.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(duration))
        content.layoutSubtreeIfNeeded()
    }
    func change(_ value: Bool, animation: Animation? = nil) {
        withAnimation(animation) { model.open = value }
        settle()
    }
    settle()
    guard let slot = content.descendant(LiftSlot<Probe>.self) else {
        check(false, "SwiftUI installed the inline slot")
        return
    }
    let host = slot.host.view
    let initial = slot.bounds.size
    check(initial == CGSize(width: 100, height: 36), "Inline content measured at its own size \(initial)")
    guard let field = host.descendant(NSTextField.self) else {
        check(false, "Hosted a native text field")
        return
    }
    field.selectText(nil)
    let editor = field.currentEditor()
    editor?.selectedRange = NSRange(location: 1, length: 3)
    func checkSelection() {
        check(editor != nil && field.currentEditor() === editor && window.firstResponder === editor &&
              editor?.selectedRange == NSRange(location: 1, length: 3), "Kept the focused text editor and selection")
    }
    change(true)
    checkSelection()
    guard let surface = slot.surface else {
        check(false, "Installed a surface")
        return
    }
    check(host.superview === surface && surface.superview === content, "Moved the same host above the clip")
    check(slot.bounds.size == initial, "Kept the inline footprint")
    check(host.frame.size == CGSize(width: 260, height: 140), "Measured expanded content \(host.frame)")
    func checkEdges() {
        let available = surface.convert(window.contentLayoutRect, from: nil)
        check(abs(host.frame.maxX - available.maxX + 12) < 1 && abs(host.frame.minY - available.minY - 12) < 1,
              "Kept clear of the title bar and trailing edge \(host.frame) in \(available)")
    }
    checkEdges()
    window.setContentSize(NSSize(width: 510, height: 320))
    settle()
    checkEdges()
    let center = NSPoint(x: host.frame.midX, y: host.frame.midY)
    let hit = content.hitTest(surface.convert(center, to: content.superview))
    check(hit?.isDescendant(of: host) == true, "Hit-tested lifted content outside the clip")
    let outside = NSPoint(x: 20, y: 20)
    let click = NSEvent.mouseEvent(with: .leftMouseDown, location: outside, modifierFlags: [],
                                   timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                   eventNumber: 0, clickCount: 1, pressure: 1)!
    check(slot.handle(click) && !model.open, "Consumed an outside click and updated the binding")
    change(false)
    checkSelection()
    check(surface.superview == nil && host.superview === slot, "Returned the original host and removed the surface")
    check(tokens.count >= 3 && Set(tokens).count == 1, "Preserved SwiftUI State across both moves (\(tokens.count) samples)")
    change(true, animation: .linear(duration: 0.25))
    settle(0.3)
    check(host.frame.size == CGSize(width: 260, height: 140), "Measured animated destination \(host.frame)")
    change(false, animation: .linear(duration: 0.35))
    check(slot.lifetime.phase == .returning, "Started an animated return")
    change(true, animation: .linear(duration: 0.15))
    settle(0.45)
    check(slot.lifetime.phase == .presented && slot.surface === host.superview, "Reopened during return")
    let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                  timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                  characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                  isARepeat: false, keyCode: 53)!
    NSApp.sendEvent(escape)
    settle()
    check(!model.open, "Escape reached the reinstalled event monitor")
    change(true)
    slot.removeFromSuperview()
    settle()
    check(!model.open && content.descendant(LiftSurface.self) == nil, "Cleaned up on removal")
    window.close()
}

@MainActor func checkExamples(dates: Binding<Bool>, boundary: Binding<LiftBoundary>) async {
    func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    await wait(450)
    guard let window = NSApp.windows.first(where: { $0.contentView?.descendant(WheelView.self) != nil }),
          let content = window.contentView else { check(false, "Found example window"); return }
    let external = CommandLine.arguments.contains("--screen")
    let darkMode = CommandLine.arguments.contains("--dark")
    NSApp.appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
    boundary.wrappedValue = external ? .screen : .window
    window.setContentSize(CGSize(width: 432, height: 400))
    let display = CommandLine.arguments.contains("--secondary") ? NSScreen.screens.dropFirst().first : nil
    if let display {
        let area = display.visibleFrame
        window.setFrameOrigin(CGPoint(x: round(area.midX - window.frame.width / 2),
                                      y: round(area.midY - window.frame.height / 2)))
    } else {
        check(!CommandLine.arguments.contains("--secondary"), "Found the requested display")
        window.center()
    }
    window.alphaValue = 0
    window.ignoresMouseEvents = true
    // Physical trackpad momentum can otherwise reach the invisible test
    // window while the synthetic mouse sequence is in flight.
    let scrollGuard = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { _ in nil }
    defer { if let scrollGuard { NSEvent.removeMonitor(scrollGuard) } }
    await wait(550)
    if let display { check(window.screen == display, "Placed the window on " + display.localizedName) }
    func wheels(_ view: NSView) -> [WheelView] {
        if let wheel = view as? WheelView { return [wheel] }
        return view.subviews.flatMap { wheels($0) }
    }
    func center(_ wheel: WheelView) -> CGPoint {
        window.convertPoint(fromScreen: CGPoint(x: wheel.screenRect.midX, y: wheel.screenRect.midY))
    }
    func event(_ type: NSEvent.EventType, _ point: CGPoint, in sender: NSWindow) {
        let local = sender.convertPoint(fromScreen: window.convertPoint(toScreen: point))
        NSApp.sendEvent(NSEvent.mouseEvent(with: type, location: local, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sender.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
    }
    func click(_ point: CGPoint, in sender: NSWindow) async {
        event(.leftMouseDown, point, in: sender)
        await wait(50)
        event(.leftMouseUp, point, in: sender)
        await wait(800)
    }
    func checkDateInk(_ view: WheelView) {
        check(view.bounds.size == CGSize(width: 36, height: 36), "Matched the compact toolbar button size")
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            check(false, "Read collapsed date drawing")
            return
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let dark = view.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        // Count equivalent opaque pixels, including antialiased strokes at 1x.
        var coverage: [CGFloat] = [0, 0]
        // Exclude the capsule edge. Both the weekday and number must
        // contain high-contrast strokes, even after returning to the toolbar.
        for y in (bitmap.pixelsHigh / 10)..<(9 * bitmap.pixelsHigh / 10) {
            for x in (bitmap.pixelsWide / 4)..<(3 * bitmap.pixelsWide / 4) {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if dark ? pixel.redComponent > 0.7 : pixel.redComponent < 0.3 {
                    coverage[y < bitmap.pixelsHigh / 2 ? 0 : 1] += pixel.alphaComponent
                }
            }
        }
        check(coverage.allSatisfy { $0 >= 4 }, "Drew both weekday and date inside the collapsed toolbar capsule")
    }
    func checkSurface(_ wheel: WheelView) {
        guard let bitmap = wheel.bitmapImageRepForCachingDisplay(in: wheel.bounds) else {
            check(false, "Read the picker drawing")
            return
        }
        wheel.cacheDisplay(in: wheel.bounds, to: bitmap)
        // The SwiftUI material sits behind this AppKit ink layer.
        let sample = bitmap.colorAt(x: bitmap.pixelsWide * 3 / 4, y: bitmap.pixelsHigh / 2)
        check(sample?.alphaComponent == 0, "Kept the space between labels clear for thin material")
    }
    func checkMask(_ wheel: WheelView) {
        guard let list = wheel.list.view, let mask = list.layer?.mask,
              let image = mask.contents as! CGImage?, let data = image.dataProvider?.data,
              let bytes = CFDataGetBytePtr(data) else {
            check(false, "Installed the list mask")
            return
        }
        let rect = list.localRect(wheel.screenRect)
        let x = Int(rect.midX * CGFloat(image.width) / list.bounds.width)
        let y = Int(rect.midY * CGFloat(image.height) / list.bounds.height)
        guard (0..<image.width).contains(x), (0..<image.height).contains(y) else {
            check(false, "Located the aperture inside the list")
            return
        }
        let centre = bytes[y * image.bytesPerRow + x * 4 + 3]
        let corner = bytes[(image.height - 1) * image.bytesPerRow + 3]
        check(centre < 30 && corner == 255 && !wheel.isDescendant(of: list),
              "Masked the underlying content and left distant content and the wheel intact")
    }
    let all = wheels(content)
    check(all.count == 9, "Found nine set wheels")
    let target = all.first { $0.kind == .target }!
    let weight = all.first { $0.kind == .weight }!
    check(target.bounds.size == CGSize(width: 42, height: 32) && weight.bounds.size == CGSize(width: 42, height: 32),
          "Kept the compact Mac wheel sizes")
    let start = center(target)
    let other = center(weight)
    event(.leftMouseDown, start, in: window)
    var sampled = false
    for _ in 0..<16 {
        await wait(15)
        if target.progress > 0.03 && target.progress < 0.95 &&
           target.backdropOpacity > 0 && target.backdropOpacity < 1 { sampled = true }
    }
    if !sampled { print(target.open, target.bounds, NSApp.isActive) }
    check(sampled, "Sampled the capsule and backdrop in flight")
    event(.leftMouseUp, start, in: window)
    await wait(600)
    check(target.open && target.bounds.size == target.kind.size(true) && center(weight) == other, "Expanded just Target")
    check(target.window?.screen == window.screen, "Kept the numeric wheel on its source display")
    checkSurface(target)
    checkMask(target)
    let previous = target.value
    let middle = center(target)
    await click(CGPoint(x: middle.x + target.kind.pitch, y: middle.y - 11), in: target.window!)
    check(target.value == previous + 1, "Clicked a neighbouring number")
    await click(CGPoint(x: 30, y: 40), in: window)
    check(!target.open && target.value == previous + 1, "Kept the selected value on outside dismissal")
    check(target.list.view?.layer?.mask == nil, "Removed the content mask after dismissal")
    let result = all.first { $0.kind == .result }!
    let cell = center(result)
    await click(cell, in: window)
    check(result.open, "Opened Result")
    await click(cell, in: result.window!)
    guard let editor = result.descendant(NSTextField.self) else {
        check(false, "Clicked the same spot to edit Result")
        return
    }
    editor.currentEditor()?.string = "27"
    editor.window?.makeFirstResponder(nil)
    await wait(750)
    check(!result.open && result.value == 27, "Typed a result into the wheel")
    let initialWeight = weight.value
    let weightPoint = center(weight)
    event(.leftMouseDown, weightPoint, in: window)
    await wait(100)
    let end = CGPoint(x: weightPoint.x, y: weightPoint.y + 2 * weight.kind.pitch)
    event(.leftMouseDragged, end, in: window)
    await wait(450)
    check(weight.open && weight.bounds.size == weight.kind.size(true) && weight.value == initialWeight + 2,
          "Dragged kg continuously from its slot")
    event(.leftMouseUp, end, in: window)
    await wait(1100)
    check(!weight.open && weight.value == initialWeight + 2, "Snapped and returned kg")
    dates.wrappedValue = true
    await wait(450)
    guard let date = wheels(content.superview ?? content).first(where: { $0.kind == .date }) else {
        check(false, "Found toolbar date")
        return
    }
    checkDateInk(date)
    let origin = center(date)
    event(.leftMouseDown, origin, in: window)
    var focusSamples = [CGFloat]()
    for _ in 0..<12 {
        await wait(24)
        focusSamples.append(center(date).x + date.focus.x - date.bounds.midX)
    }
    event(.leftMouseUp, origin, in: window)
    await wait(400)
    check(date.open && date.bounds.width > 220, "Expanded the actual toolbar date")
    check(date.window?.screen == window.screen, "Kept the date on its source display")
    let motion = focusSamples.map { abs($0 - origin.x) }.max() ?? 0
    print("Largest sampled date displacement", motion)
    check(motion < 4, "Kept the date aligned during expansion")
    let offset = external ? 36.0 : -36.0
    if external {
        let nextDay = window.convertPoint(toScreen: CGPoint(x: origin.x + offset, y: center(date).y))
        check(date.window?.parent === window && date.screenRect.contains(nextDay) && nextDay.x > window.frame.maxX,
              "The adjacent day is outside the window in a child panel")
    }
    let dayPoint = CGPoint(x: origin.x + offset, y: center(date).y)
    event(.leftMouseDown, dayPoint, in: date.window!)
    await wait(50)
    event(.leftMouseUp, dayPoint, in: date.window!)
    await wait(450)
    check(date.value == (external ? 1 : -1), "Chose the adjacent day")
    var returning = false
    for _ in 0..<45 {
        await wait(20)
        if date.progress > 0.02 && date.progress < 0.98 {
            returning = true
            check(abs(center(date).x + date.focus.x - date.bounds.midX - origin.x) < 4, "Kept the date aligned on return")
            break
        }
    }
    check(returning, "Sampled date return animation")
    await wait(700)
    check(!date.open && center(date) == origin && date.window === window, "Returned the date to its toolbar item")
    checkDateInk(date)
    check(window.childWindows?.contains(where: { $0 is LiftPanel }) != true, "Removed child panels")
    exit(0)
}
