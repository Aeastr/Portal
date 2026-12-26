import NowPlayingUI
import AppKit
import SwiftUI

private enum Control: Int, CaseIterable {
    case play, skip, star
    var file: String { ["PlayPauseStop", "ForwardBackward", "Favorite"][rawValue] }
    var label: String { ["Play / pause", "Skip forward", "Favorite"][rawValue] }
    var states: [String] { [["play", "pause"], ["State 1", "State 2", "State 3", "State 4"], ["Off", "On"]][rawValue] }
}

@MainActor private final class ReferenceView: NSView {
    var current = ""
    func install(_ archive: ReferenceArchive) {
        wantsLayer = true
        let root = archive.root
        root.position = CGPoint(x: 72, y: 72)
        root.setAffineTransform(.init(scaleX: 1.7, y: 1.7))
        layer?.addSublayer(root)
    }
}

private struct Reference: NSViewRepresentable {
    let archive: ReferenceArchive
    let state: String
    let speed: Double
    func makeNSView(context: Context) -> ReferenceView {
        let view = ReferenceView(frame: NSRect(x: 0, y: 0, width: 144, height: 144))
        view.install(archive)
        return view
    }
    func updateNSView(_ view: ReferenceView, context: Context) {
        guard view.current != state else { return }
        precondition(archive.showState(state, speed: view.current.isEmpty ? 0 : Float(speed)))
        view.current = state
    }
}

private struct Inspector: View {
    let root: CALayer
    private func rows(_ layer: CALayer, depth: Int = 0) -> [String] {
        let live = layer.presentation() ?? layer
        let transform = live.transform
        let scale = hypot(transform.m11, transform.m12)
        let name = String(repeating: " ", count: depth) + (layer.name ?? "layer")
        let values = String(format: "%7.1f %5.2f %5.2f", live.position.x, scale, live.opacity)
        return [name.padding(toLength: 34, withPad: " ", startingAt: 0) + values]
            + (layer.sublayers ?? []).flatMap { rows($0, depth: depth + 1) }
            + (layer.mask.map { rows($0, depth: depth + 1) } ?? [])
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Presentation layers").font(.headline)
            Text("Layer                                   x scale alpha").foregroundStyle(.secondary)
            TimelineView(.animation(minimumInterval: 1.0 / 24)) { _ in
                Text(rows(root).joined(separator: "\n")).lineSpacing(1).fixedSize()
            }
            Spacer()
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(16).frame(width: 412, height: 472, alignment: .topLeading)
        .background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 16))
    }
}

@MainActor @Observable private final class Playback {
    let player = Player()
    let art = ArtworkViewModel(model: .init(seed: .bundleImage(name: "PortalCover0")), placeholder: nil)
    let wave = WaveformViewModel(model: .init(pid: nil, artworkSeed: nil), state: .paused, useArtwork: false)

    func changeTrack(_ delta: Int) {
        player.select(player.index + delta)
        art.pendingFlipDirection = delta > 0 ? .forward : .backward
        art.update(with: .init(seed: .bundleImage(name: "PortalCover" + String(player.index))))
    }

    var steps = [0, 0, 0]
    var speed = 1.0
    var focus = Control.play
    func advance(_ control: Control) {
        focus = control
        steps[control.rawValue] += 1
        switch control {
        case .play:
            player.toggle()
            wave.updateState(to: player.playing ? .playing(mode: .unavailable) : .paused)
        case .skip: changeTrack(1)
        case .star: break
        }
    }
}

private struct Comparison: View {
    let archives: [ReferenceArchive]
    @Bindable var playback: Playback
    let runtime: String

    @ViewBuilder func portal(_ control: Control, _ step: Int) -> some View {
        switch control {
        case .play:
            PlayPauseGlyph(playing: step % 2 == 1, speed: playback.speed).frame(width: PlayerLayout.playSize, height: PlayerLayout.playSize)
        case .skip:
            SkipGlyph(direction: 1, step: step, speed: playback.speed)
        case .star:
            FavoriteGlyph(selected: step % 2 == 1, pulse: (step + 1) / 2, speed: playback.speed)
                .frame(width: PlayerLayout.starSize, height: PlayerLayout.starSize)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Now Playing").font(.title.bold())
                    Text(runtime + "  ·  NowPlayingUI").foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Glyph speed", selection: $playback.speed) {
                    Text("¼×").tag(0.25)
                    Text("½×").tag(0.5)
                    Text("1×").tag(1.0)
                }.pickerStyle(.segmented).frame(width: 230)
                Button("Play all") {
                    let selected = playback.focus
                    for control in Control.allCases { playback.advance(control) }
                    playback.focus = selected
                }.keyboardShortcut(.space, modifiers: [])
            }
            HStack(spacing: 20) {
                let song = playback.player.song
                VStack(alignment: .leading, spacing: 10) {
                    Text("macOS · NowPlayingUI").font(.headline)
                    HStack(spacing: 14) {
                        FlippingArtworkView(viewModel: playback.art).frame(width: PlayerLayout.coverSize, height: PlayerLayout.coverSize)
                        MetadataView(primaryText: song.title, secondaryText: song.artist,
                                     showsExplicitBadge: false, shouldMarquee: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        NowPlayingUI.Waveform(viewModel: playback.wave, size: .regular)
                            .frame(width: 34, height: 24)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Portal").font(.headline)
                    HStack(spacing: 14) {
                        TrackCover(player: playback.player, size: PlayerLayout.coverSize)
                        TrackMetadata(song: song).frame(maxWidth: .infinity, alignment: .leading)
                        PlaybackBars(playing: playback.player.playing)
                            .foregroundStyle(.secondary).frame(width: 34, height: 24)
                    }
                }
                HStack {
                    Button { playback.changeTrack(-1) } label: { Image(systemName: "backward.fill") }
                        .help("Previous track")
                    Button { playback.advance(.play) } label: {
                        Image(systemName: playback.player.playing ? "pause.fill" : "play.fill")
                    }.help("Toggle waveform")
                    Button { playback.advance(.skip) } label: { Image(systemName: "forward.fill") }
                        .help("Next track")
                }
            }
            .padding(16).background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
            HStack(spacing: 20) {
                VStack(spacing: 6) {
                    HStack(spacing: 0) {
                        Text("Control").frame(width: 120, alignment: .leading)
                        Text("Apple archive").frame(width: 144)
                        Text("Portal").frame(width: 144)
                    }.font(.headline).foregroundStyle(.secondary)
                    ForEach(Control.allCases, id: \.self) { control in
                        let step = playback.steps[control.rawValue]
                        let state = control.states[step % control.states.count]
                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(control.label).font(.headline)
                                Text(state).foregroundStyle(.secondary)
                            }.frame(width: 120, alignment: .leading)
                            Reference(archive: archives[control.rawValue], state: state, speed: playback.speed)
                                .frame(width: 144, height: 144)
                            portal(control, step).scaleEffect(1.7).frame(width: 144, height: 144)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .background(.white.opacity(playback.focus == control ? 0.1 : 0.04),
                                    in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(Rectangle())
                        .onTapGesture { playback.advance(control) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { playback.advance(control) }
                    }
                }
                Inspector(root: archives[playback.focus.rawValue].root)
            }
            Text("Click a row to animate both versions and inspect the archive. Press Space to play all three.")
                .foregroundStyle(.secondary)
        }.frame(width: 864).padding(20).preferredColorScheme(.dark)
    }
}

@main @MainActor private final class Compare: NSObject, NSApplicationDelegate {
    let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable],
                          backing: .buffered, defer: false)
    let playback = Playback()
    var archives: [ReferenceArchive] = []
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        // The native bundle-image loader uses the sample illustrations only.
        let directory = Bundle.main.bundleURL
        for i in Player().songs.indices {
            let renderer = ImageRenderer(content: Cover(index: i, size: 160))
            let file = directory.appendingPathComponent("PortalCover" + String(i) + ".tiff")
            do {
                try renderer.nsImage?.tiffRepresentation?.write(to: file, options: .atomic)
            } catch {
                print(error)
                return
            }
        }
        let delegate = Compare()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let dir = URL(fileURLWithPath: CommandLine.arguments[1])
        do {
            archives = try Control.allCases.map {
                try ReferenceArchive.load(dir.appendingPathComponent($0.file + ".caar"))
            }
        } catch {
            print(error)
            NSApp.terminate(nil)
            return
        }
        let runtime = dir.pathComponents.first { $0.hasSuffix(".simruntime") } ?? ""
        let host = NSHostingView(rootView: Comparison(archives: archives, playback: playback,
                                                      runtime: runtime.replacingOccurrences(of: ".simruntime", with: "")))
        window.isReleasedWhenClosed = false
        window.title = "Portal · Motion comparison"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
