#if canImport(UIKit)
import Portal
import SwiftUI
import UIKit

@available(iOS 16.0, *)
struct LiftToolbarDateExample: View {
    @State private var selectedDate = Calendar.current.startOfDay(for: .now)
    @State private var isExpanded = false
    @State private var usesVerticalToolbar = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 0) {
                    ForEach(Array(lessons.enumerated()), id: \.offset) { index, lesson in
                        if index > 0 { Divider().padding(.leading, 76) }
                        HStack(alignment: .top, spacing: 16) {
                            Text(lesson.time)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .leading)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(lesson.color)
                                .frame(width: 3, height: 42)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(lesson.title).font(.headline)
                                Text(lesson.room).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                    }
                }
                .background(.background, in: RoundedRectangle(cornerRadius: 24))
            }
            .frame(maxWidth: ExampleLayout.cardWidth)
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .exampleHint("Browse dates", usesVerticalToolbar
                     ? "Swipe the toolbar date up or down, or tap to expand. Tap outside to close."
                     : "Swipe the toolbar date left or right, or tap to expand. Tap outside to close.")
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Date")
        .exampleTitleStyle()
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Today") {
                    isExpanded = false
                    selectedDate = Calendar.current.startOfDay(for: .now)
                }
            }
            if #available(iOS 27.1, *) {
                ToolbarItem(placement: .topBarTrailing) { datePicker }
                    // Opt in before the bar is placed; its resulting traits drive the wheel axis.
                    .axisBehavior(.verticalPreferred)
                    .sharedBackgroundVisibility(.hidden)
            } else if #available(iOS 26.0, *) {
                ToolbarItem(placement: .navigationBarTrailing) { datePicker }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .navigationBarTrailing) { datePicker }
            }
        }
        .onDisappear { isExpanded = false }
        .onChange(of: scenePhase) { phase in
            if phase != .active { isExpanded = false }
        }
    }

    private var datePicker: some View {
        ToolbarDateLift(selection: $selectedDate, isExpanded: $isExpanded, vertical: usesVerticalToolbar)
            .background {
                if #available(iOS 27.1, *) {
                    DateToolbarAxisReader(isVertical: $usesVerticalToolbar)
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    private struct Lesson {
        let time: String
        let title: String
        let room: String
        let color: Color
    }

    private var lessons: [Lesson] {
        [
            Lesson(time: "09:00", title: "Mathematics", room: "Room 204", color: .indigo),
            Lesson(time: "10:15", title: "English", room: "Room 108", color: .orange),
            Lesson(time: "11:30", title: "Chemistry", room: "Lab 2", color: .teal)
        ]
    }
}

@available(iOS 16.0, *)
private struct ToolbarDateLift: View {
    @Binding var selection: Date
    @Binding var isExpanded: Bool
    let vertical: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Lift(isPresented: $isExpanded) {
            ExampleDateWheel(selection: $selection, isExpanded: $isExpanded, vertical: vertical)
        }
        .liftDismissal(.outsideInteraction)
        .liftAvoidance(.automatic, .tabBar)
        .animation(reduceMotion ? nil : .interpolatingSpring(
            mass: 1, stiffness: 472.5, damping: isExpanded ? 34.5 : 44), value: isExpanded)
        .fixedSize()
    }
}

@available(iOS 27.1, *)
private struct DateToolbarAxisReader: UIViewRepresentable {
    @Binding var isVertical: Bool

    func makeUIView(context: Context) -> AxisView {
        AxisView(isVertical: $isVertical)
    }

    func updateUIView(_ view: AxisView, context: Context) {
        view.isVertical = $isVertical
        view.updateAxis()
    }

    final class AxisView: UIView {
        var isVertical: Binding<Bool>
        private var updatePending = false

        init(isVertical: Binding<Bool>) {
            self.isVertical = isVertical
            super.init(frame: .zero)
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
                (view: AxisView, _) in view.updateAxis()
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            updateAxis()
        }

        func updateAxis() {
            guard window != nil, !updatePending else { return }
            updatePending = true
            // Publish after UIKit/SwiftUI finishes its current layout update,
            // reading the latest traits if rotation and folding arrive together.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.updatePending = false
                guard self.window != nil else { return }
                let vertical = self.traitCollection.verticalBarEdge != .unspecified
                if self.isVertical.wrappedValue != vertical { self.isVertical.wrappedValue = vertical }
            }
        }
    }
}

#Preview("Lift: toolbar date") {
    if #available(iOS 16.0, *) {
        NavigationStack { LiftToolbarDateExample() }
    }
}
#endif
