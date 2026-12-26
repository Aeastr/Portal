import Portal
import AppKit
import SwiftUI

private struct StatusGlyph: View {
    let scene: Scene
    @Namespace private var glyph

    var body: some View {
        SharedGlyph(scene: scene, handoff: Handoff(), sourceTint: scene.sourceTint, inline: true)
            .frame(width: 17, height: 17)
            .sharedElementSource(id: scene.example, in: glyph)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sharedElementTransition(progress: scene.glyph.lift, in: glyph)
            .onAppear { scene.glyphNamespace = glyph }
    }
}

private struct PanelContent: View {
    let scene: Scene

    var body: some View {
        let example = scene.example
        let side = example.expandedIconSize
        Card(scene: scene)
            // Leave the destination at rest while the glass expands behind it.
            .overlay(alignment: example == .playing ? .topLeading : .top) {
                if let namespace = scene.glyphNamespace {
                    SharedGlyph(scene: scene, handoff: scene.glyph, sourceTint: scene.sourceTint)
                        .frame(width: side, height: side)
                        .background {
                            if CommandLine.arguments.contains("--check") { GlyphProbe(scene: scene) }
                        }
                        .sharedElementDestination(id: example, in: namespace)
                        .padding(.top, example.destination - side / 2)
                        .padding(.leading, example == .playing ? 14 : 0)
                }
            }
    }
}

// Only installed during checks. Measure the real host, including its window handoff.
private struct GlyphProbe: NSViewRepresentable {
    let scene: Scene
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        scene.checkedGlyph = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

@main @MainActor final class Demo: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let controller = Demo()
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }

    let scene = Scene()
    let item = NSStatusBar.system.statusItem(withLength: 28)
    lazy var presentation = PanelPresentation { [scene] in PanelContent(scene: scene) }
    var panel: NSPanel { presentation.window }
    lazy var highlight = StatusItemSelection(item: item)
    var clock: Timer?
    var lastTimerSecond = -1
    var motion = Motion()
    // Outside dismissal scales the current layout, including an expanded transcript.
    var returningExpansion: Double?
    var handoff = Handoff()
    var presentedScreen: NSScreen?
    var anchor = CGRect.zero
    var area = CGRect.zero
    var source: CGPoint { CGPoint(x: anchor.midX, y: anchor.midY) }
    var top: CGFloat { area.maxY }
    var maxHeight: CGFloat { min(640, max(186, area.height)) }
    var wheelTime = 0.0
    var releaseTimer: Timer?
    var local: Any?
    var global: Any?
    var checking = false
    var icon = NSImage()
    var chevrons: [NSImage] = []
    var buttonFrame = -1

    func applicationDidFinishLaunching(_ notification: Notification) {
        checking = CommandLine.arguments.contains("--check")
        // Keep the shadow behind the menu bar so adjacent items still receive clicks.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue - 1)
        panel.collectionBehavior.insert(.canJoinAllSpaces)
        if !checking, let name = UserDefaults.standard.string(forKey: "example"),
           let saved = Example(rawValue: name) { scene.example = saved }
        scene.choose = { [weak self] in self?.choose($0) }
        scene.expand = { [weak self] in
            guard let self else { return }
            settle(scene.expansion > 0.5 ? 1 : 2)
        }
        refreshIcon()
        clock = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateTime() }
        }
        // Keep the status item width constant as its glyph changes.
        let symbol = NSImage(systemSymbolName: "chevron.up", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))!
        chevrons = (0...24).map { index in
            let opacity = CGFloat(index) / 24
            let frame = NSImage(size: icon.size, flipped: false) { bounds in
                let rect = CGRect(x: (bounds.width - symbol.size.width) / 2,
                                  y: (bounds.height - symbol.size.height) / 2,
                                  width: symbol.size.width, height: symbol.size.height)
                symbol.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
                return true
            }
            frame.isTemplate = true
            return frame
        }

        // Expanded interface sessions force a binary highlight. Own activation
        // so partial pulls and reversals never compete with the system capsule.
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePanel)
            button.sendAction(on: .leftMouseDown)
        }
        let artwork = NSHostingView(rootView: StatusGlyph(scene: scene))
        artwork.sizingOptions = []
        highlight.installContent(artwork)
        updateAnchor()
        highlight.onMove = { [weak self] in
            guard let self else { return }
            updateAnchor()
            if panel.isVisible { render() }
        }
        highlight.sync()
        local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .leftMouseDown, .rightMouseDown]) {
            [weak self] event in self?.handle(event) == true ? nil : event
        }
        if !checking {
            global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) {
                [weak self] event in
                guard let self else { return }
                // A status click can arrive globally before its local action.
                if self.item.button?.window?.frame.contains(NSEvent.mouseLocation) == true { return }
                self.dismiss()
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if checking { Task { await self.check() } }
    }

    func updateTime() {
        highlight.sync()
        let now = Date()
        scene.timer.tick(now)
        let oldIndex = scene.player.index
        scene.player.tick(now)
        if scene.example == .playing && oldIndex != scene.player.index { refreshIcon() }
        if scene.example == .focus &&
            lastTimerSecond != Int(ceil(scene.timer.remaining)) { refreshIcon() }
    }

    func refreshIcon() {
        let view = SharedGlyph(scene: scene, handoff: Handoff(), sourceTint: scene.sourceTint, inline: true)
            .frame(width: 20, height: 19)
        let renderer = ImageRenderer(content: view)
        renderer.scale = item.button?.window?.backingScaleFactor ?? 1
        icon = renderer.nsImage!
        icon.isTemplate = scene.example == .assistant
        highlight.setImage(icon, contentOnly: true)
        lastTimerSecond = Int(ceil(scene.timer.remaining))
        let name = scene.example.rawValue
        let time = scene.example == .focus ? " · " + clockText(lastTimerSecond) : ""
        item.button?.toolTip = "Portal Mac · " + name + time + " · Option-click to quit"
        highlight.sync()
        item.button?.setAccessibilityLabel("Portal Mac · " + name)
    }

    func choose(_ example: Example) {
        guard scene.example != example else { return }
        scene.example = example
        if example == .playing { scene.player.startPreview() }
        if !checking { UserDefaults.standard.set(example.rawValue, forKey: "example") }
        scene.history = 0
        returningExpansion = nil
        refreshIcon()
        if panel.isVisible {
            updateAnchor()
            motion = Motion(value: 1, target: 1)
            handoff = Handoff(flight: Motion(value: 1, target: 1))
            settle(1)
            render()
        }
    }

    @objc func togglePanel() {
        if NSEvent.modifierFlags.contains(.option) { NSApp.terminate(nil); return }
        highlight.sync()
        if presentation.isPresented && presentedScreen == item.button?.window?.screen { dismiss() }
        else { present() }
    }

    func updateAnchor() {
        guard let button = item.button, let window = button.window, let screen = window.screen else { return }
        let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
        anchor = highlight.frame ?? rect
        let visible = screen.visibleFrame
        let edge = min(visible.maxY, screen.frame.maxY - NSStatusBar.system.thickness) - 5
        area = CGRect(x: visible.minX + 8, y: visible.minY + 12,
                      width: visible.width - 16, height: edge - visible.minY - 12)
        let dark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tint = dark ? NSColor.white : NSColor.black
        scene.sourceTint = Color(nsColor: tint.withAlphaComponent(0.92))
    }

    func present() {
        presentedScreen = item.button?.window?.screen
        updateAnchor()
        if scene.example == .playing { scene.player.startPreview() }
        if !panel.isVisible {
            returningExpansion = nil
            scene.history = 0
        }
        render()
        settle(1)
    }

    @objc func reposition() {
        highlight.sync()
        if panel.isVisible { dismiss() }
    }

    func dismiss() {
        guard panel.isVisible else { return }
        settle(0)
    }

    func settle(_ target: Double) {
        releaseTimer?.invalidate()
        if target == 0 && motion.value > 1 {
            returningExpansion = scene.expansion
            motion.value = 1
            motion.velocity = 0
        }
        if motion.tracking || handoff.flight.tracking {
            handoff.flight.velocity = motion.velocity
        }
        handoff.animate(to: min(1, target), panelValue: motion.value)
        motion.animate(to: target)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            handoff = Handoff(flight: Motion(value: min(1, target), target: min(1, target)))
            motion.value = target
            motion.velocity = 0
        }
        presentation.setPresented(target != 0, makeKey: !checking) { [weak self] dt in
            guard let self else { return true }
            motion.tick(dt)
            handoff.tick(dt, panel: motion, syncReturn: scene.example == .focus)
            render()
            return motion.settled && handoff.flight.settled
        } completion: { [weak self] in
            guard let self else { return }
            if motion.target == 0 {
                handoff = Handoff()
                returningExpansion = nil
            } else if let expanded = returningExpansion {
                returningExpansion = nil
                motion.value = 1 + expanded
                settle(expanded >= 0.5 ? 2 : 1)
            }
        }
    }

    func render() {
        let p = min(1, max(0, motion.value))
        scene.reveal = p
        highlight.progress = p
        scene.expansion = returningExpansion ?? min(1, max(0, motion.value - 1))
        scene.travel = max(1, min(maxHeight, scene.expanded) - scene.compact)
        if motion.tracking {
            handoff = Handoff(flight: Motion(value: p, target: min(1, motion.target), tracking: true))
        }
        let frameIndex = handoff.atSource ? -1 : Int((handoff.chevron * 24).rounded())
        if buttonFrame != frameIndex {
            buttonFrame = frameIndex
            highlight.setIndicatorImage(frameIndex < 0 ? nil : chevrons[frameIndex])
            if frameIndex < 0 { refreshIcon() }
        }
        let height = ceil(scene.height)
        let x = min(max(source.x - scene.cardWidth / 2, area.minX), area.maxX - scene.cardWidth)
        let card = CGRect(x: round(x), y: top - height, width: scene.cardWidth, height: height)
        scene.glyph = handoff
        presentation.layout(card)
    }

    func handle(_ event: NSEvent) -> Bool {
        if highlight.contains(event) { return false }
        if event.type == .keyDown && event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers == "q" {
            NSApp.terminate(nil)
            return true
        }
        guard panel.isVisible else { return false }
        if event.type == .keyDown {
            if event.modifierFlags.contains(.command), let key = event.charactersIgnoringModifiers,
               let number = Int(key), (1...Example.allCases.count).contains(number) {
                choose(Example.allCases[number - 1])
                return true
            }
            if event.keyCode == 53 { dismiss(); return true }
            return false
        }
        guard event.window === panel else {
            if event.window !== item.button?.window && event.type != .scrollWheel { dismiss() }
            return false
        }
        let point = panel.convertPoint(toScreen: event.locationInWindow)
        if event.type != .scrollWheel {
            if !presentation.cardFrame.contains(point) { dismiss(); return true }
            return false
        }
        if !event.momentumPhase.isEmpty {
            if motion.settled && motion.value == 2 && scene.history > 0 {
                scene.history = min(scene.historyLimit, max(0, scene.history + event.scrollingDeltaY))
            }
            return true
        }
        if event.phase.contains(.cancelled) { settle(motion.target); return true }
        if event.phase.contains(.ended) {
            if event.timestamp - wheelTime > 0.09 { motion.velocity = 0 }
            release()
            return true
        }
        let delta = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16)
        if delta != 0 && abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) {
            pull(delta, time: event.timestamp)
            releaseTimer?.invalidate()
            if event.phase.isEmpty {
                releaseTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: false) { [weak self] _ in
                    MainActor.assumeIsolated { self?.release() }
                }
            }
        }
        return true
    }

    func pull(_ delta: Double, time: Double) {
        var remaining = delta
        if scene.example == .assistant && (motion.value >= 1.999 || scene.history > 0) {
            let previous = scene.history
            scene.history = min(scene.historyLimit, max(0, previous + delta))
            remaining -= scene.history - previous
        }
        if abs(remaining) > 0.001 {
            motion.pull(remaining, travel: max(1, scene.travel), dt: min(0.04, time - wheelTime))
            render()
        }
        wheelTime = time
    }

    func release() {
        guard motion.tracking else { return }
        motion.release()
        if motion.target == 0 { dismiss() } else { settle(motion.target) }
    }

    func waitForRest() async {
        for _ in 0..<150 {
            try? await Task.sleep(for: .milliseconds(20))
            if !presentation.isAnimating { return }
        }
        preconditionFailure("Panel stopped animating before reaching its destination")
    }

    func checkGlyph() async {
        try? await Task.sleep(for: .milliseconds(80))
        guard let glyph = scene.checkedGlyph, glyph.window === panel else {
            preconditionFailure("Shared glyph did not settle inline")
        }
        guard let screen = item.button?.window?.screen else { preconditionFailure("Missing status display") }
        precondition(panel.screen == screen && screen.visibleFrame.contains(presentation.cardFrame))
        print(scene.example.rawValue, screen.localizedName, panel.backingScaleFactor)
        let landing = panel.convertToScreen(glyph.convert(glyph.bounds, to: nil))
        let offset = scene.example == .playing ? PlayerLayout.coverOffset.x : 0
        precondition(abs(landing.midX - panel.frame.midX - offset) < 1)
        precondition(abs(landing.midY - top + scene.example.destination) < 1)
        pull(-90, time: 0.01)
        try? await Task.sleep(for: .milliseconds(100))
        guard let surface = glyph.window, surface !== panel, surface.ignoresMouseEvents else {
            preconditionFailure("Missing shared element during gesture")
        }
        precondition(surface.screen == screen)
        let halfway = surface.convertToScreen(glyph.convert(glyph.bounds, to: nil))
        precondition(abs(halfway.midY - (landing.midY + source.y) / 2) < 1)
        pull(90, time: 0.02)
        release()
        await waitForRest()
        precondition(glyph.window === panel && scene.checkedGlyph === glyph && !surface.isVisible)
    }

    func check() async {
        try? await Task.sleep(for: .milliseconds(900))
        var sample = Handoff()
        var opening = Motion(target: 1)
        sample.animate(to: 1, panelValue: 0)
        for _ in 0..<8 {
            opening.tick(0.01)
            sample.tick(0.01, panel: opening)
            precondition(sample.lift == opening.value)
        }
        precondition(!sample.atSource && sample.fill > 0.9 && sample.chevron == 0)
        opening.tick(0.08)
        sample.tick(0.08, panel: opening)
        precondition(sample.chevron > 0 && sample.chevron < 1)
        sample.flight = Motion(value: 1, target: 1)
        sample.animate(to: 0, panelValue: 1)
        sample.tick(0.06, panel: opening)
        precondition((0.45...0.6).contains(sample.chevron) && sample.lift > 0.8)
        precondition(sample.size < 31)
        sample.tick(0.09, panel: opening)
        precondition(!sample.atSource && sample.fill < 0.2 && sample.chevron == 0)
        sample.tick(0.25, panel: opening)
        precondition(!sample.atSource && sample.lift < 0.008)
        sample.tick(0.2, panel: opening)
        precondition(sample.atSource && sample.size == 17)
        present()
        precondition(buttonFrame == -1 && scene.glyph.atSource)
        await waitForRest()
        precondition(panel.isVisible && motion.value == 1)
        if NSScreen.screensHaveSeparateSpaces && NSScreen.screens.count > 1 {
            precondition(item.button?.image === icon, "Inactive menu bars must retain the artwork")
        }
        precondition(buttonFrame == 24 && chevrons.allSatisfy { $0.size == icon.size })
        precondition(highlight.isVisible && highlight.opacity == 1)
        precondition(highlight.frame == item.button?.window?.frame)
        for column in -2...2 {
            for row in -1...1 {
                let point = CGPoint(x: anchor.midX + CGFloat(column) * anchor.width,
                                    y: anchor.midY + CGFloat(row) * anchor.height / 3)
                precondition(NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) != panel.windowNumber,
                             "The panel intercepted a menu bar click")
            }
        }
        let compact = panel.frame
        await checkGlyph()
        togglePanel()
        await waitForRest()
        precondition(!panel.isVisible && !highlight.isVisible)
        precondition(scene.glyph.atSource && buttonFrame == -1)
        togglePanel()
        await waitForRest()
        precondition(panel.isVisible && highlight.isVisible)
        for (i, delta) in [-90.0, 45, -90, 135].enumerated() {
            pull(delta, time: 0.1 * Double(i + 1))
            precondition(abs(highlight.opacity - scene.reveal) < 0.001)
        }
        release()
        await waitForRest()
        precondition(highlight.isVisible && highlight.opacity == 1)
        pull(110, time: 1)
        precondition(panel.frame.maxY == compact.maxY && panel.frame.height > compact.height)
        precondition(highlight.opacity == 1)
        pull(400, time: 1.1)
        release()
        await waitForRest()
        precondition(motion.value == 2)
        try? await Task.sleep(for: .milliseconds(150))
        precondition(scene.historyLimit > 0)
        let initial = scene.history
        pull(36, time: 1.4)
        precondition(scene.history > initial && motion.value == 2)
        dismiss()
        precondition(returningExpansion == 1)
        await waitForRest()
        precondition(!panel.isVisible)
        present()
        await waitForRest()
        settle(2)
        await waitForRest()
        pull(-scene.history - scene.travel, time: 2)
        release()
        await waitForRest()
        precondition(panel.frame.size == compact.size)
        pull(-130, time: 3)
        release()
        try? await Task.sleep(for: .milliseconds(80))
        present()
        await waitForRest()
        precondition(panel.isVisible && motion.value == 1, "reversal: \(motion) visible \(panel.isVisible)")
        let outside = NSEvent.mouseEvent(with: .leftMouseDown, location: CGPoint(x: 2, y: 2),
            modifierFlags: [], timestamp: 4, windowNumber: panel.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1)!
        precondition(handle(outside))
        await waitForRest()
        precondition(!panel.isVisible && !highlight.isVisible && buttonFrame == -1)
        let button = item.button
        let player = scene.player
        let timer = scene.timer
        timer.reset(minutes: 1)
        timer.toggle()
        let end = timer.deadline!
        choose(.playing)
        present()
        await waitForRest()
        precondition(presentation.cardFrame.height == scene.compact)
        await checkGlyph()
        if !player.playing { player.toggle() }
        player.scrubbing = true
        player.seek(to: player.duration / 2)
        player.tick(player.lastTick.addingTimeInterval(2))
        precondition(player.elapsed == player.duration / 2)
        player.scrubbing = false
        player.tick(player.lastTick.addingTimeInterval(player.duration - player.elapsed + 1))
        precondition(player.index == 1 && abs(player.elapsed - 1) < 0.01)
        player.toggle()
        scene.expand()
        await waitForRest()
        precondition(scene.expansion == 1 && scene.glyph.lift == 1 && scene.glyphNamespace != nil)
        choose(.focus)
        var closing = Motion(value: 1, target: 0)
        var ring = Handoff(flight: Motion(value: 1, target: 1))
        ring.animate(to: 0, panelValue: 1)
        for _ in 0..<90 {
            closing.tick(1.0 / 120)
            ring.tick(1.0 / 120, panel: closing, syncReturn: true)
            precondition(ring.lift == closing.value)
        }
        precondition(ring.atSource)
        precondition(timer.deadline == end && scene.expansion == 0)
        await waitForRest()
        await checkGlyph()
        timer.tick(end)
        precondition(timer.completed.count == 1 && !timer.running)
        scene.expand()
        await waitForRest()
        precondition(scene.expansion == 1 && scene.checkedGlyph?.window === panel)
        dismiss()
        await waitForRest()
        precondition(!panel.isVisible && buttonFrame == -1 && !icon.isTemplate)
        choose(.playing)
        precondition(player.index == 1 && !player.playing)
        present()
        await waitForRest()
        dismiss()
        await waitForRest()
        choose(.assistant)
        precondition(button === item.button && icon.isTemplate && !panel.isVisible)
        print("Passed interactive selection, Assistant motion, player queue, focus countdown, switching and dismissal checks")
        NSApp.terminate(nil)
    }
}
