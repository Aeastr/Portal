import SwiftUI

private struct SpeechMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 31, y: 6))
        path.addLine(to: CGPoint(x: 69, y: 6))
        path.addQuadCurve(to: CGPoint(x: 96, y: 33), control: CGPoint(x: 96, y: 6))
        path.addLine(to: CGPoint(x: 96, y: 52))
        path.addQuadCurve(to: CGPoint(x: 69, y: 79), control: CGPoint(x: 96, y: 79))
        path.addLine(to: CGPoint(x: 49, y: 79))
        path.addLine(to: CGPoint(x: 26, y: 95))
        path.addQuadCurve(to: CGPoint(x: 22, y: 92), control: CGPoint(x: 21, y: 98))
        path.addLine(to: CGPoint(x: 25, y: 78))
        path.addQuadCurve(to: CGPoint(x: 4, y: 52), control: CGPoint(x: 4, y: 74))
        path.addLine(to: CGPoint(x: 4, y: 33))
        path.addQuadCurve(to: CGPoint(x: 31, y: 6), control: CGPoint(x: 4, y: 6))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 100, y: rect.height / 100))
    }
}

struct AssistantIcon: View {
    let size: CGFloat
    let fill: CGFloat
    let scale: CGFloat
    let ink: Color

    var body: some View {
        ZStack {
            SpeechMark().fill(.linearGradient(colors: [.mint, .cyan, .blue],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                .opacity(fill)
            SpeechMark().stroke(ink.opacity(1 - 0.75 * fill),
                                style: StrokeStyle(lineWidth: 1.35 / scale, lineJoin: .round))
            HStack(spacing: size * 0.072) {
                ForEach([0.17, 0.39, 0.26], id: \.self) { height in
                    Capsule().fill(ink).frame(width: size * 0.086, height: size * height)
                }
            }.offset(y: -size * 0.075)
        }.frame(width: size, height: size)
    }
}

@MainActor @Observable final class Scene {
    var example = Example.assistant
    var choose: (Example) -> Void = { _ in }
    let timer = FocusClock()
    let player = Player()
    var glyphNamespace: Namespace.ID?
    var glyph = Handoff()
    var sourceTint = Color.white
    @ObservationIgnored weak var checkedGlyph: NSView?
    var reveal = 0.0
    var expansion = 0.0
    var travel = 514.0
    var history = 0.0
    var historyLimit = 0.0
    var draft = ""
    var messages = [
        "I’ll leave the draft here so you can come back to it.",
        "Can we pick it up tomorrow?",
        "Of course. Everything will stay right here.",
        "What did we decide about the layout?",
        "The compact view keeps the composer close. Pull down to see the conversation.",
        "And how do I get back?",
        "Swipe up to collapse the conversation, then swipe up again to return to the menu bar.",
        "Can I change direction halfway through?",
        "Yes. Try reversing the gesture before lifting your fingers."
    ]
    var cardWidth: CGFloat { example == .playing ? PlayerLayout.width : 340 }
    var compact: Double {
        switch example {
        case .assistant: 126
        case .playing: PlayerLayout.compactHeight
        case .focus: FocusLayout.compactHeight
        }
    }
    var expanded: Double {
        switch example {
        case .assistant: 640
        case .playing: 432
        case .focus: 566
        }
    }
    var height: Double { compact + travel * expansion }
    var expand: () -> Void = {}
}

struct Card: View {
    let scene: Scene
    @FocusState private var focused: Bool
    @State private var historyPosition = ScrollPosition(edge: .bottom)

    private var messages: some View {
        VStack(spacing: 16) {
            ForEach(scene.messages.indices, id: \.self) { index in
                let mine = index >= 9 || !index.isMultiple(of: 2)
                Text(scene.messages[index])
                    .font(.system(size: 15)).lineSpacing(3)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .foregroundStyle(mine ? Color.white : .primary)
                    .background(mine ? AnyShapeStyle(Color(red: 0, green: 0.68, blue: 1)) : AnyShapeStyle(Color.primary.opacity(0.10)),
                                in: RoundedRectangle(cornerRadius: 23))
                    .frame(maxWidth: 272, alignment: mine ? .trailing : .leading)
                    .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .opacity(min(1, scene.expansion * 4))
    }

    private var composer: some View {
        @Bindable var scene = scene
        return HStack(spacing: 12) {
            Image(systemName: "plus").font(.system(size: 16))
            TextField("", text: $scene.draft, prompt: Text("Send a message").foregroundStyle(.secondary))
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                // Let AppKit position the field editor only at the card's final scale.
                .disabled(scene.reveal < 1)
                .focused($focused)
                .onSubmit(send)
            Image(systemName: "mic").opacity(0.85)
            Button(action: send) {
                Image(systemName: "arrow.up").foregroundStyle(.white).frame(width: 26, height: 26)
                    .background(Color(red: 0, green: 0.68, blue: 1), in: Circle())
            }.opacity(scene.draft.isEmpty ? 0.45 : 1)
        }.padding(.leading, 12).padding(.trailing, 6).frame(height: 36)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20))
    }

    private func send() {
        guard !scene.draft.isEmpty else { return }
        scene.messages.append(scene.draft)
        scene.draft = ""
        scene.history = 0
        scene.expand()
    }

    var body: some View {
        let progress = scene.reveal
        ZStack(alignment: .top) {
            switch scene.example {
            case .playing: NowPlaying(scene: scene)
            case .focus: Focus(scene: scene)
            case .assistant:
                assistant
            }
            if scene.example == .playing {
                Switcher(scene: scene).offset(x: 140, y: 21.5)
            } else {
                Switcher(scene: scene)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
        }
        .frame(width: scene.cardWidth, height: scene.height, alignment: .top)
        .clipped()
        .buttonStyle(.plain).foregroundStyle(.primary)
        .background {
            if scene.example == .focus {
                LinearGradient(colors: [Dial.accent.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 30))
            }
        }
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: scene.example == .playing ? 23.5 : 30))
        .scaleEffect(0.06 + 0.94 * progress, anchor: .top)
        .opacity(min(1, progress * 1.35))
        .onChange(of: progress) { _, new in
            if new == 1 && scene.example == .assistant && !CommandLine.arguments.contains("--check") { focused = true }
        }
    }

    private var assistant: some View {
        ScrollView {
            messages
        }
        .scrollIndicators(.hidden)
        .defaultScrollAnchor(.bottom)
        .scrollPosition($historyPosition)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            max(0, geometry.contentSize.height - geometry.containerSize.height)
        } action: { _, limit in
            scene.historyLimit = limit
        }
        // The panel consumes wheel events to continue the same pull from
        // expansion into history. Its distance is measured from the bottom.
        .onChange(of: scene.history) { _, distance in
            if distance == 0 {
                historyPosition.scrollTo(edge: .bottom)
            } else {
                historyPosition.scrollTo(y: max(0, scene.historyLimit - distance))
            }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            composer.padding(.horizontal, 10).padding(.bottom, 10)
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            Button(action: scene.expand) {
                Text(Example.assistant.rawValue).font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 12).frame(height: 26).glassEffect(.regular, in: Capsule())
            }.padding(.top, 44).opacity(max(0, (scene.reveal - 0.75) * 4))
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "phone").font(.system(size: 15, weight: .medium))
                .frame(width: 36, height: 36).glassEffect(.regular, in: Circle())
                .padding(10)
                .opacity(1 - scene.expansion)
        }
    }
}
