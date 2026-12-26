import SwiftUI

enum Example: String, CaseIterable {
    case assistant = "Assistant", playing = "Now Playing", focus = "Focus Timer"

    var symbol: String {
        switch self {
        case .assistant: "bubble.left"
        case .playing: "music.note"
        case .focus: "timer"
        }
    }

    var destination: Double {
        switch self {
        case .assistant: 26
        case .playing: PlayerLayout.coverOffset.y
        case .focus: FocusLayout.centerY
        }
    }

    var expandedIconSize: CGFloat {
        switch self {
        case .assistant: 37
        case .playing: PlayerLayout.coverSize
        case .focus: FocusLayout.diameter
        }
    }
}

struct Switcher: View {
    let scene: Scene

    var body: some View {
        Menu {
            ForEach(Array(Example.allCases.enumerated()), id: \.offset) { index, example in
                Button {
                    scene.choose(example)
                } label: {
                    Label(example.rawValue, systemImage: scene.example == example ? "checkmark" : example.symbol)
                }.keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
            }
            Divider()
            Button("Quit Portal Mac") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            if scene.example == .playing {
                PlaybackBars(playing: scene.player.playing && scene.reveal > 0)
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .frame(width: 34, height: 34).contentShape(Rectangle())
            } else {
                Image(systemName: "square.grid.2x2").font(.system(size: 14, weight: .medium))
                    .frame(width: 34, height: 34).contentShape(Circle())
            }
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .frame(width: 36, height: 36)
        .glassEffect(scene.example == .playing ? .identity : .regular, in: Circle())
        .help("Switch example").accessibilityLabel("Switch example")
    }
}

struct SharedGlyph: View {
    let scene: Scene
    let handoff: Handoff
    var sourceTint = Color.white
    var inline = false

    var body: some View {
        let lift = handoff.lift
        let side = scene.example.expandedIconSize
        let visible = scene.example == .assistant ? handoff.size : 17 + (side - 17) * lift
        let scale = visible / side
        // Portal scales the destination from 17 points to its actual size.
        // Only the Assistant has an extra shrink curve during dismissal.
        let travelSize = 17 + (side - 17) * lift
        Group {
            switch scene.example {
            case .assistant:
                AssistantIcon(size: side, fill: handoff.fill, scale: scale,
                              ink: sourceTint.mix(with: .white, by: min(1, lift * 4)))
            case .playing:
                TrackCover(player: scene.player, size: side, animate: lift == 1)
            case .focus:
                Dial(timer: scene.timer, size: side, reveal: lift, scale: scale, sourceTint: sourceTint)
            }
        }
        .frame(width: side, height: side)
        .scaleEffect(inline ? scale : visible / travelSize)
    }
}

func clockText(_ seconds: Int) -> String {
    String(format: "%d:%02d", seconds / 60, seconds % 60)
}
