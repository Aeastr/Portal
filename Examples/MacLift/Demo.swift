import Portal
import AppKit
import SwiftUI

@main
enum MacLift {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--check") {
            runChecks()
        } else {
            let testing = CommandLine.arguments.contains("--check-examples")
            NSApplication.shared.setActivationPolicy(testing ? .accessory : .regular)
            LiftDemo.main()
        }
    }
}

struct LiftDemo: App {
    var body: some Scene {
        Window("Lift", id: "wheel-comparison") {
            Examples()
        }
        .defaultSize(width: 472, height: 400)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified(showsTitle: false))
    }
}

struct Examples: View {
    @State private var dates = CommandLine.arguments.contains("--date")
    @State private var boundary = LiftBoundary.screen
    @State private var list = WheelList()
    @State private var day = 0
    @State private var picking = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            MaskableList(list: list) {
                ScrollView {
                    ZStack(alignment: .top) {
                        LiftExerciseCard(active: !dates, boundary: boundary, list: list)
                            .opacity(dates ? 0 : 1).allowsHitTesting(!dates).accessibilityHidden(dates)
                        if dates { Timetable() }
                    }
                    .frame(maxWidth: 384)
                    .padding(18)
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    if dates { Text(WheelKind.dateAt(day), format: .dateTime.weekday(.wide).month(.wide).day()) }
                    else { Text("Adjust a set") }
                    Spacer()
                    Picker("Lift bounds", selection: $boundary) {
                        ForEach(LiftBoundary.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented).labelsHidden().controlSize(.small).frame(width: 132)
                    .help("Screen lets the wheel extend past the window edge.")
                }.font(.headline)
                Text(dates
                     ? "Click the toolbar date or drag it sideways. Click a day to select it."
                     : "Drag Target or Result sideways and kg vertically. Click a value twice to type.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 384, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
        .frame(minWidth: 426, minHeight: 342)
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Example", selection: $dates) {
                    Text("Wheels").tag(false)
                    Text("Date").tag(true)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 132)
            }
            if dates {
                if #available(macOS 26, *) { ToolbarSpacer(.flexible, placement: .primaryAction) }
                ToolbarItem(placement: .primaryAction) {
                    Button("Today") { picking = false; day = 0 }
                }
                if #available(macOS 26, *) {
                    ToolbarItem(placement: .primaryAction) { dateWheel }.sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .primaryAction) { dateWheel }
                }
            }
        }
        .task {
            if CommandLine.arguments.contains("--check-examples") { await checkExamples(dates: $dates, boundary: $boundary) }
        }
        .onChange(of: dates) { picking = false }
        .onChange(of: phase) { if phase != .active { picking = false } }
    }

    private var dateWheel: some View {
        Lift(isPresented: $picking, boundary: boundary) {
            let wheel = ExampleWheel(list: list, kind: .date, value: $day, expanded: $picking)
            if #available(macOS 26, *) {
                wheel.glassEffect(.regular, in: Capsule())
            } else {
                wheel
            }
        }
        .fixedSize()
        .animation(wheelAnimation(picking), value: picking)
    }
}

private func wheelAnimation(_ opening: Bool) -> Animation {
    .interpolatingSpring(mass: 1, stiffness: 310, damping: opening ? 28 : 34)
}

private struct LiftExerciseCard: View {
    struct ExerciseSet: Identifiable {
        let id: Int
        var target: Int
        var reps: Int
        var weight: Int
        var completed = false
    }

    struct Cell: Equatable {
        let row: Int
        let kind: WheelKind
    }

    let active: Bool
    let boundary: LiftBoundary
    let list: WheelList
    @State private var sets = [
        ExerciseSet(id: 1, target: 12, reps: 12, weight: 16, completed: true),
        ExerciseSet(id: 2, target: 10, reps: 10, weight: 20),
        ExerciseSet(id: 3, target: 10, reps: 8, weight: 22)
    ]
    @State private var open: Cell?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "dumbbell.fill").font(.title3)
                    .frame(width: 32, height: 32)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                Text("Dumbbell press").font(.headline)
            }
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text("Set").frame(width: 24)
                    Text("Target").frame(maxWidth: .infinity)
                    Text("Result").frame(maxWidth: .infinity)
                    Text("kg").frame(maxWidth: .infinity)
                    Color.clear.frame(width: 32, height: 1)
                }
                .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                .padding(.horizontal, 6)

                ForEach($sets) { $set in
                    HStack(spacing: 4) {
                        Text("\(set.id)").foregroundStyle(.secondary).frame(width: 24)
                        wheel(.target, $set.target, row: set.id)
                        wheel(.result, $set.reps, row: set.id)
                        wheel(.weight, $set.weight, row: set.id)
                        Button { open = nil; set.completed.toggle() } label: {
                            Image(systemName: set.completed ? "checkmark.circle.fill" : "circle")
                                .font(.title2)
                                .foregroundStyle(set.completed ? Color.green : Color.secondary)
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(set.completed ? "Mark set \(set.id) incomplete" : "Complete set \(set.id)")
                    }
                    .padding(5)
                    .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 15))
                }
            }
        }
        .padding(13)
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
        .onChange(of: active) { open = nil }
    }

    private func wheel(_ kind: WheelKind, _ value: Binding<Int>, row: Int) -> some View {
        let cell = Cell(row: row, kind: kind)
        let expanded = Binding(get: { open == cell }, set: { show in
            if show { open = cell }
            else if open == cell { open = nil }
        })
        return Lift(isPresented: expanded, boundary: boundary) {
            ExampleWheel(list: list, kind: kind, value: value, expanded: expanded)
                .background {
                    GeometryReader { proxy in
                        let rect = kind.capsule(in: CGRect(origin: .zero, size: proxy.size))
                        Capsule().fill(.thinMaterial)
                            .frame(width: rect.width, height: rect.height)
                            .position(x: rect.midX, y: rect.midY)
                    }
                }
        }
        .animation(ExampleWheelGeometry.spring(opening: expanded.wrappedValue), value: expanded.wrappedValue)
        .frame(maxWidth: .infinity)
    }
}

private struct Timetable: View {
    var body: some View {
        VStack(spacing: 0) {
            lesson("09:00", "Mathematics", "Room 204", .indigo)
            Divider().padding(.leading, 76)
            lesson("10:15", "English", "Room 108", .orange)
            Divider().padding(.leading, 76)
            lesson("11:30", "Chemistry", "Lab 2", .teal)
        }
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
    }

    private func lesson(_ time: String, _ title: String, _ room: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(time).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3, height: 42)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(room).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(13)
    }
}
