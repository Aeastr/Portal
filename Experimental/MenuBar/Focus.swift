import SwiftUI

@MainActor @Observable final class FocusClock {
    struct Session: Identifiable {
        let id = UUID()
        let date: Date
        let duration: Int
    }
    var duration = 1500
    var remaining = 1500.0
    var deadline: Date?
    var completed: [Session] = []
    var running: Bool { deadline != nil }
    var fraction: Double { remaining / Double(duration) }

    func reset(minutes: Int) {
        deadline = nil
        duration = minutes * 60
        remaining = Double(duration)
    }

    func toggle() {
        if running {
            tick(Date())
            deadline = nil
        } else {
            if remaining == 0 { remaining = Double(duration) }
            deadline = Date().addingTimeInterval(remaining)
        }
    }

    func tick(_ now: Date) {
        guard let end = deadline else { return }
        remaining = max(0, min(Double(duration), end.timeIntervalSince(now)))
        if remaining == 0 {
            completed.insert(Session(date: end, duration: duration), at: 0)
            deadline = nil
        }
    }
}

struct Dial: View {
    let timer: FocusClock
    let size: Double
    let reveal: Double
    let scale: Double
    let sourceTint: Color
    static let accent = Color(red: 1, green: 0.65, blue: 0.29)

    static func labelColor(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? accent : Color(red: 0.60, green: 0.25, blue: 0.02)
    }

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let stroke = (2 + 5 * reveal) / scale
        let detail = min(1, max(0, (reveal - 0.25) / 0.35))
        ZStack {
            Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: stroke)
            Circle().inset(by: stroke / 2).trim(from: 0, to: timer.fraction)
                .stroke(AngularGradient(colors: [.yellow, Self.accent, .orange, Self.accent], center: .center),
                        style: StrokeStyle(lineWidth: stroke, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Canvas { context, _ in
                context.translateBy(x: size / 2, y: size / 2)
                for i in 0..<60 {
                    let tick = CGRect(x: -0.6, y: -size * 0.426, width: 1.2, height: i % 5 == 0 ? 7 : 3)
                    context.fill(Path(tick), with: .color(Color.primary.opacity(i % 5 == 0 ? 0.75 : 0.28)))
                    context.rotate(by: .degrees(6))
                }
            }.opacity(reveal)
            VStack(spacing: size * 0.026) {
                Text(clockText(Int(ceil(timer.remaining))))
                    .font(.system(size: size * 0.216, weight: .medium, design: .rounded).monospacedDigit())
                Text(timer.running ? "FOCUSING" : timer.remaining == 0 ? "COMPLETE" :
                        timer.remaining < Double(timer.duration) ? "PAUSED" : "FOCUS")
                    .font(.system(size: size * 0.054, weight: .semibold)).tracking(size * 0.009)
                    .foregroundStyle(Self.labelColor(scheme))
            }.opacity(detail)
            Image(systemName: timer.running ? "pause.fill" : timer.remaining == 0 ? "checkmark" : "timer")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(sourceTint)
                .scaleEffect((8 + 26 * reveal) / (34 * scale)).opacity(1 - detail)
        }.foregroundStyle(.primary).frame(width: size, height: size)
    }
}

enum FocusLayout {
    static let padding = 37.0
    static let diameter = 182.0
    static let centerY = padding + diameter / 2
    static let presetTop = padding + diameter + 24
    static let controlsWidth = 264.0
    static let rowSpacing = 16.0
    static let presetHeight = 28.0
    static let actionHeight = 42.0
    static let historyHeight = 16.0
    static let compactHeight = presetTop + presetHeight + actionHeight + historyHeight + 2 * rowSpacing + padding
}

struct Focus: View {
    @Environment(\.colorScheme) private var scheme
    let scene: Scene
    var body: some View {
        let timer = scene.timer
        VStack(spacing: FocusLayout.rowSpacing) {
            Color.clear.frame(height: FocusLayout.presetTop - FocusLayout.rowSpacing)
            HStack(spacing: 8) {
                ForEach([1, 15, 25, 50], id: \.self) { minutes in
                    Button {
                        timer.reset(minutes: minutes)
                    } label: {
                        Text("\(minutes) min").font(.system(size: 12, weight: .medium))
                            .frame(maxWidth: .infinity).frame(height: FocusLayout.presetHeight)
                            .background(timer.duration == minutes * 60 ? Dial.accent.opacity(0.25) : Color.primary.opacity(0.07),
                                        in: Capsule())
                            .foregroundStyle(timer.duration == minutes * 60 ? Dial.labelColor(scheme) : .primary)
                    }.disabled(timer.running)
                }
            }.frame(width: FocusLayout.controlsWidth)
            HStack(spacing: 10) {
                Button(action: timer.toggle) {
                    Label(timer.running ? "Pause" : timer.remaining == 0 ? "Start again" :
                            timer.remaining < Double(timer.duration) ? "Resume" : "Start focus",
                          systemImage: timer.running ? "pause.fill" : "play.fill")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity).frame(height: FocusLayout.actionHeight).background(Dial.accent, in: Capsule())
                }
                Button { timer.reset(minutes: timer.duration / 60) } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: FocusLayout.actionHeight, height: FocusLayout.actionHeight)
                        .glassEffect(.regular, in: Circle())
                }.accessibilityLabel("Reset timer")
            }.frame(width: FocusLayout.controlsWidth)
            Button(action: scene.expand) {
                Label("Session history", systemImage: scene.expansion > 0.5 ? "chevron.up" : "clock")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(height: FocusLayout.historyHeight)
            }
            VStack(spacing: 14) {
                Divider()
                if timer.completed.isEmpty {
                    Image(systemName: "checkmark.circle.dotted").font(.system(size: 32)).foregroundStyle(Dial.labelColor(scheme))
                    Text("No completed sessions").font(.headline)
                    Text("Finish a timer to log your first session.").foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text("Recent sessions").font(.headline)
                        Spacer()
                        Text("\(timer.completed.reduce(0) { $0 + $1.duration } / 60) min total").foregroundStyle(Dial.labelColor(scheme))
                    }
                    ForEach(timer.completed.prefix(4)) { session in
                        HStack {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Dial.labelColor(scheme))
                            Text("\(session.duration / 60) min")
                            Spacer()
                            Text(session.date, style: .time).foregroundStyle(.secondary)
                        }
                    }
                }
            }.padding(.horizontal, 26).padding(.top, 8).opacity(scene.expansion)
        }.fixedSize(horizontal: false, vertical: true)
    }
}
