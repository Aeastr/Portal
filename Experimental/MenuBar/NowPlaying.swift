import SwiftUI
import CoreText

@MainActor @Observable final class Player {
    struct Song {
        let title: String
        let artist: String
        let duration: Int
        let lines: [String]
    }
    let songs = [
        Song(title: "Amber Coast", artist: "Evening Swim", duration: 218,
             lines: ["A little farther down the shore", "We let the daylight run", "You traced a path along the sand", "A road back to the sun"]),
        Song(title: "Blue Hour", artist: "North Station", duration: 195,
             lines: ["The last train rolls beneath us", "The sky turns cobalt blue", "A thousand little windows", "And one I know is you"]),
        Song(title: "High Meadow", artist: "Field Notes", duration: 246,
             lines: ["Across the hill the grasses bend", "A silver ripple in the green", "We stay until the swallows turn", "And lose the path between"])
    ]
    private(set) var previousIndex = 0
    private(set) var forward = true
    private(set) var index = 0
    var elapsed = 2.0
    var playing = false
    var lyrics = false
    var favorites: Set<Int> = []
    var headphones = true
    private var started = false

    func startPreview() {
        guard !started else { return }
        started = true
        toggle()
    }
    var lastTick = Date()
    var song: Song { songs[index] }
    var duration: Double { Double(song.duration) }

    func select(_ next: Int) {
        previousIndex = index
        forward = next > index
        index = (next + songs.count) % songs.count
        elapsed = 0
        lastTick = Date()
    }

    var scrubbing = false

    func seek(to seconds: Double) {
        elapsed = min(duration, max(0, seconds))
        lastTick = Date()
    }

    func toggle() {
        lastTick = Date()
        playing.toggle()
    }

    func tick(_ now: Date) {
        guard playing, !scrubbing else { return }
        elapsed += max(0, now.timeIntervalSince(lastTick))
        lastTick = now
        let cycle = songs.reduce(0) { $0 + $1.duration }
        elapsed.formTruncatingRemainder(dividingBy: Double(cycle))
        while elapsed >= duration {
            elapsed -= duration
            previousIndex = index
            forward = true
            index = (index + 1) % songs.count
        }
    }
}

struct Cover: View {
    let index: Int
    let size: Double

    var body: some View {
        Canvas { context, bounds in
            let colors: [[UInt32]] = [
                [0x9E344C, 0xFFAD69, 0xFFEDAE, 0xE96C41, 0xB43835, 0x63233A, 0x261B38],
                [0x201747, 0x9188F5, 0xC2EEFF, 0x636CDD, 0x333BB2, 0x171664, 0x0E1032],
                [0x03635D, 0xC8E997, 0xFFF5B8, 0xA6C851, 0x509053, 0x136055, 0x103A3D]
            ]
            let palette = colors[index].map {
                Color(red: Double($0 >> 16) / 255, green: Double(($0 >> 8) & 255) / 255, blue: Double($0 & 255) / 255)
            }
            context.scaleBy(x: bounds.width / 100, y: bounds.height / 100)
            context.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)),
                         with: .linearGradient(Gradient(colors: Array(palette.prefix(2))),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: 56)))
            let sun = CGRect(x: [49, 20, 40][index], y: 14, width: 34, height: 34)
            context.fill(Path(ellipseIn: sun), with: .color(palette[2]))
            for layer in 0..<4 {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: 100))
                for x in 0...100 {
                    let phase = Double(x) / 21 + Double(layer * 2 + index)
                    let y = 49 + Double(layer * 11) + 11 * sin(phase) + 3 * cos(phase * 2.5)
                    path.addLine(to: CGPoint(x: Double(x), y: y))
                }
                path.addLine(to: CGPoint(x: 100, y: 100))
                path.closeSubpath()
                context.fill(path, with: .color(palette[3 + layer]))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.145))

    }
}

// Spring parameters measured in the iOS 27.1 NowPlayingUI animation archives.
// Keep the outgoing glyph quicker than the one springing into place.
private enum TransportMotion {
    static let enter = Animation.interpolatingSpring(mass: 2, stiffness: 300, damping: 30)
    static let fade = Animation.interpolatingSpring(mass: 2, stiffness: 300, damping: 50)
    static let exit = Animation.interpolatingSpring(stiffness: 845.74, damping: 58.1632)
}

private struct TransportPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                Circle().fill(Color.primary.opacity(configuration.isPressed ? 0.12 : 0))
                    .frame(width: 52, height: 52)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.08) : TransportMotion.enter,
                       value: configuration.isPressed)
    }
}

struct PlayPauseGlyph: View {
    let playing: Bool
    var speed = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func glyph(_ symbol: String, visible: Bool, fade: Animation) -> some View {
        Image(systemName: symbol).resizable().scaledToFit()
            .scaleEffect(visible || reduceMotion ? 1 : 0)
            .animation((visible ? TransportMotion.enter : TransportMotion.exit).speed(speed), value: visible)
            .opacity(visible ? 1 : 0)
            .animation(reduceMotion ? .linear(duration: 0.1) : (visible ? fade : TransportMotion.exit).speed(speed), value: visible)
    }

    var body: some View {
        ZStack {
            glyph("play.fill", visible: !playing, fade: TransportMotion.fade)
            glyph("pause.fill", visible: playing, fade: TransportMotion.enter)
                .scaleEffect(x: 1.007, y: 1.004).offset(x: 0.35, y: 0)
        }
    }
}

struct SkipGlyph: View {
    let direction: CGFloat
    let step: Int
    var speed = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Four persistent layers cycle through left, right, waiting and exiting.
        // Convert the archive's 48-unit pitch to this panel's arrow width.
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                // Layer order in the archive is left, right, waiting, exiting.
                // Rotate right → exiting → waiting → left → right.
                let slot = [[0, 1, 2, 3], [1, 3, 0, 2], [3, 2, 1, 0], [2, 0, 3, 1]][step % 4][i]
                let x = [-26.0, 22, step % 4 == 0 ? -50 : -60, 70][slot]
                let opacity = step % 4 == 3 ? Animation.interpolatingSpring(stiffness: 1311.13, damping: 72.4189)
                    : step % 4 == 2 ? TransportMotion.fade : TransportMotion.exit
                Image(systemName: "play.fill").resizable()
                    .frame(width: PlayerLayout.arrowWidth, height: PlayerLayout.arrowHeight)
                    .scaleEffect(slot < 2 ? 1 : 0)
                    .animation(reduceMotion ? nil : (slot == 3 ? TransportMotion.exit : TransportMotion.enter).speed(speed), value: slot)
                    .opacity(slot < 2 ? 1 : 0)
                    .animation(reduceMotion ? nil : (slot == 3 ? TransportMotion.exit : opacity).speed(speed), value: slot)
                    .offset(x: (x + 2) * PlayerLayout.arrowWidth / 48)
                    .animation(reduceMotion ? nil : TransportMotion.enter.speed(speed), value: slot)
            }
        }
        .scaleEffect(x: direction * 1.006, y: 1.046)
    }
}

// Let both secondary controls pick up the glass beneath them.
private let secondaryControl = Color.primary.opacity(0.5)

// Measured from the full glass reference at 3×, relative to its top edge.
enum PlayerLayout {
    static let width = 350.0
    static let compactHeight = 167.0
    static let coverSize = 57.0
    static let coverOffset = CGPoint(x: -132.5, y: 42.5)
    static let railWidth = 709.0 / 3
    static let starSize = 76.0 / 3
    static let arrowWidth = 17.5
    static let arrowHeight = 20.0
    static let playSize = 100.0 / 3
}

struct FavoriteGlyph: View {
    let selected: Bool
    let pulse: Int
    var speed = 1.0

    // Sample each layer on the same clock. Delays are relative to the tap,
    // so an interrupted burst cannot fire a delayed change on another track.
    nonisolated private func burst(at t: Double) -> some View {
        func response(_ stiffness: Double, _ damping: Double, mass: Double = 1, delay: Double = 0) -> Double {
            Spring(mass: mass, stiffness: stiffness, damping: damping, allowOverDamping: true)
                .value(target: 1.0, time: max(0, t - delay))
        }
        let rise = response(300, 50, mass: 2)
        let settle = 1 - 0.311 * response(600, 30, mass: 2, delay: 0.53)
        let fade = UnitCurve.bezier(startControlPoint: .init(x: 0.13682, y: 0.17662),
                                    endControlPoint: .init(x: 0.46517, y: 0.99751))
        let halo = 1 - fade.value(at: min(1, max(0, (t - 0.01) / 1.06)))
        let flash = response(21115.5, 290.623, delay: 0.0725)
            * (1 - response(4677.97, 136.791, delay: 0.735))
        let filled = Image(systemName: "star.fill").resizable().scaledToFit()
        return ZStack {
            Image(systemName: "star").resizable().scaledToFit().fontWeight(.medium)
                .foregroundStyle(secondaryControl)
                .opacity(1 - response(23682.2, 307.78, delay: 0.105))
            filled.scaleEffect(settle).opacity(response(12526, 223, delay: 0.445))
            filled.blur(radius: 4).scaleEffect(1 + 1.2 * response(75.8775, 17.4215))
                .opacity(rise * halo)
            filled.scaleEffect(settle).opacity(flash)
        }
        .scaleEffect(1 + 0.45 * rise)
    }

    var body: some View {
        Image(systemName: selected ? "star.fill" : "star").resizable().scaledToFit().fontWeight(.medium)
            .keyframeAnimator(initialValue: 1.51, trigger: pulse) { star, time in
                if selected && time < 1.51 {
                    burst(at: time)
                } else {
                    star
                }
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(1.51, duration: 1.51 / speed)
            }
            .scaleEffect(1.012)
    }
}

struct TrackCover: View {
    let player: Player
    let size: CGFloat
    var animate = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let current = player.index
        let shouldFlip = animate && !reduceMotion
        let previous = player.previousIndex
        let direction = player.forward ? -1.0 : 1.0
        Cover(index: current, size: size)
            .keyframeAnimator(initialValue: 180.0, trigger: current) { cover, angle in
                if shouldFlip && angle != 180 {
                    let incoming = angle >= 90
                    let rotation = incoming ? angle - 180 : angle
                    Cover(index: incoming ? current : previous, size: size)
                        .blur(radius: incoming ? max(0, 1 - (angle - 90) / 67) * size * 0.21 : 0)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.145))
                        .rotation3DEffect(.degrees(direction * rotation), axis: (0, 1, 0), perspective: 0.1)
                } else {
                    cover
                }
            } keyframes: { _ in
                MoveKeyframe(0)
                LinearKeyframe(0, duration: 0.015)
                CubicKeyframe(90, duration: 0.18, startVelocity: 0, endVelocity: 785)
                CubicKeyframe(180, duration: 0.20, startVelocity: 785, endVelocity: 175)
                CubicKeyframe(186, duration: 0.075, endVelocity: 0)
                CubicKeyframe(180, duration: 0.14, endVelocity: 0)
            }
    }
}

// Keep the native font metrics and accessibility label. Disable macOS's extra
// stroke smoothing only in this drawing context, matching the iOS text weight.
private struct PlayerLabel: View {
    let value: String
    let font: NSFont

    init(_ value: String, weight: NSFont.Weight = .regular, time: Bool = false) {
        self.value = value
        font = time ? .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
                    : .systemFont(ofSize: 14, weight: weight)
    }

    var body: some View {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: attributes))
        let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
        let baseline = font.ascender
        Text(value).font(Font(font)).lineLimit(1).hidden()
            .overlay {
                Rectangle().fill(.foreground).mask {
                    Canvas { context, size in
                        context.withCGContext { cg in
                            cg.setShouldSmoothFonts(false)
                            cg.setAllowsFontSmoothing(false)
                            cg.textMatrix = .identity
                            cg.translateBy(x: 0, y: baseline)
                            cg.scaleBy(x: 1, y: -1)
                            CTLineDraw(CTLineCreateTruncatedLine(line, size.width + 0.5, .end, token) ?? line, cg)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(value)
    }
}

// Explicit ink keeps Core Text masks legible in an inactive panel, too.
private func playerSecondaryInk(_ scheme: ColorScheme) -> Color {
    scheme == .dark ? Color(red: 0.92, green: 0.92, blue: 0.96).opacity(0.60) : .black.opacity(0.62)
}

struct TrackMetadata: View {
    @Environment(\.colorScheme) private var scheme
    let song: Player.Song
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlayerLabel(song.title, weight: .semibold).foregroundStyle(scheme == .dark ? Color.white : .black)
            PlayerLabel(song.artist).foregroundStyle(playerSecondaryInk(scheme))
        }
    }
}

struct PlaybackBars: View {
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date.now

    var body: some View {
        let active = playing && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !active)) { timeline in
            let t = max(0, timeline.date.timeIntervalSince(startedAt))
            // Six equally spaced bars, with occasional quiet passages.
            let energy = pow(sin(t * 1.6), 2)
            HStack(spacing: 5.0 / 3) {
                ForEach(0..<6, id: \.self) { i in
                    let wave = sin(t * 7 - Double(i) * 0.82) + 0.5 * sin(t * 11 + Double(i))
                    let quiet = [2.0, 2.2, 4, 2.7, 2, 2][i]
                    let height = reduceMotion ? quiet : quiet + energy * (9 + 4.2 * wave)
                    Capsule().frame(width: 2, height: playing ? height : 2)
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.45).delay(Double(5 - i) * 0.035),
                                   value: playing)
                }
            }
        }
        .onChange(of: playing) { _, active in if active { startedAt = .now } }
    }
}

struct NowPlaying: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragging = false
    @State private var previous = 0
    @State private var next = 0
    @State private var pulse = 0
    let scene: Scene

    private var scrubber: some View {
        let player = scene.player
        let elapsed = Int(player.elapsed)
        return HStack(spacing: 0) {
            PlayerLabel(clockText(elapsed), time: true).offset(y: -0.5).frame(width: 40, alignment: .trailing)
            Capsule().fill(Color.primary.opacity(0.14))
                .overlay(alignment: .leading) {
                    Rectangle().fill(dragging ? Color.primary : playerSecondaryInk(scheme))
                            .frame(width: PlayerLayout.railWidth * player.elapsed / player.duration)
                }
                .clipShape(Capsule()).frame(width: PlayerLayout.railWidth, height: dragging && !reduceMotion ? 13 : 7)
                .animation(reduceMotion ? nil : TransportMotion.exit, value: dragging)
                .frame(height: 26).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($dragging) { _, active, _ in active = true }
                    .onChanged { value in
                        player.scrubbing = true
                        player.seek(to: value.location.x / PlayerLayout.railWidth * player.duration)
                    })
                .onChange(of: dragging) { _, active in
                    if !active {
                        player.scrubbing = false
                        player.lastTick = Date()
                    }
                }
                .onDisappear { player.scrubbing = false }
                .accessibilityLabel("Track position")
                .accessibilityValue(clockText(elapsed))
                .accessibilityAdjustableAction { direction in
                    player.seek(to: player.elapsed + (direction == .increment ? 5 : -5))
                }
                .padding(.horizontal, 8)
            PlayerLabel("−" + clockText(player.song.duration - elapsed), time: true).offset(x: 0.5, y: -0.5).frame(width: 48, alignment: .leading)
        }
        .foregroundStyle(playerSecondaryInk(scheme)).frame(width: PlayerLayout.width, height: 26)
    }

    private func transport<Glyph: View>(_ label: String, _ width: Double, _ height: Double,
                                        muted: Bool = false, action: @escaping () -> Void,
                                        @ViewBuilder glyph: () -> Glyph) -> some View {
        Button(action: action) {
            glyph().frame(width: width, height: height)
                .foregroundStyle(muted ? secondaryControl : .primary)
                .frame(width: PlayerLayout.width / 5, height: 52).contentShape(Rectangle())
        }.buttonStyle(TransportPress()).accessibilityLabel(label).help(label)
    }

    private var controls: some View {
        let player = scene.player
        let favorite = player.favorites.contains(player.index)
        return HStack(spacing: 0) {
            transport(favorite ? "Unfavorite" : "Favorite", PlayerLayout.starSize, PlayerLayout.starSize, muted: true) {
                if favorite {
                    player.favorites.remove(player.index)
                } else {
                    player.favorites.insert(player.index)
                    if !reduceMotion { pulse += 1 }
                }
            } glyph: {
                FavoriteGlyph(selected: favorite, pulse: pulse).id(player.index).offset(x: 1, y: 0)
            }
            transport("Previous track", PlayerLayout.arrowWidth * 2, PlayerLayout.arrowHeight) {
                previous += 1
                player.select(player.index - 1)
            } glyph: { SkipGlyph(direction: -1, step: previous) }
            transport(player.playing ? "Pause" : "Play", PlayerLayout.playSize, PlayerLayout.playSize) {
                player.toggle()
            } glyph: { PlayPauseGlyph(playing: player.playing) }
            transport("Next track", PlayerLayout.arrowWidth * 2, PlayerLayout.arrowHeight) {
                next += 1
                player.select(player.index + 1)
            } glyph: { SkipGlyph(direction: 1, step: next) }
            transport("Switch simulated output", 28, 21, muted: true) {
                player.headphones.toggle()
            } glyph: {
                Image(systemName: player.headphones ? "airpodspro" : "speaker.wave.2.fill")
                    .resizable().scaledToFit().scaleEffect(x: 1.014, y: 0.984).offset(x: -0.88, y: 0.15).contentTransition(.symbolEffect(.replace))
                    .animation(reduceMotion ? nil : .default, value: player.headphones)
            }
        }.frame(height: 52)
    }

    var body: some View {
        @Bindable var player = scene.player
        VStack(spacing: 0) {
            Button(action: scene.expand) {
                TrackMetadata(song: player.song)
                    .frame(width: 206, height: 56, alignment: .leading).contentShape(Rectangle())
            }.help("Queue & lyrics").frame(width: PlayerLayout.width, height: 77).offset(x: 9, y: 3.5)
            scrubber.offset(x: 0.5)
            controls.offset(y: 2)
            Color.clear.frame(height: PlayerLayout.compactHeight - 155)
            VStack(spacing: 14) {
                Picker("Details", selection: $player.lyrics) {
                    Text("Queue").tag(false)
                    Text("Lyrics").tag(true)
                }.labelsHidden().pickerStyle(.segmented)
                if player.lyrics && player.song.lines.isEmpty {
                    Text("Lyrics unavailable").foregroundStyle(.secondary).padding(.top, 36)
                } else if player.lyrics {
                    ForEach(Array(player.song.lines.enumerated()), id: \.offset) { i, line in
                        Text(line).font(.system(size: 16, weight: .medium))
                            .foregroundStyle(i == Int(player.elapsed / player.duration * 4) ? Color.primary : .secondary)
                    }
                } else {
                    ForEach(player.songs.indices, id: \.self) { i in
                        Button {
                            player.select(i)
                        } label: {
                            HStack(spacing: 12) {
                                Cover(index: i, size: 40)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(player.songs[i].title).fontWeight(.medium)
                                    Text(player.songs[i].artist).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if i == player.index { Image(systemName: "waveform") }
                                Text(clockText(player.songs[i].duration)).foregroundStyle(.secondary)
                            }.contentShape(Rectangle())
                        }
                    }
                }
            }.padding(.horizontal, 20).opacity(scene.expansion)
        }.fixedSize(horizontal: false, vertical: true)
    }
}
