#if canImport(UIKit)
import Portal
import SwiftUI

/* Comparison demo modes
enum LiftExamplePresentation: String, CaseIterable, Identifiable {
    case inline = "SwiftUI inline"
    case overlay = "SwiftUI overlay"
    case lift = "Portal Lift"

    var id: Self { self }

    var systemImage: String {
        switch self {
        case .inline: "rectangle.split.2x1"
        case .overlay: "square.on.square"
        case .lift: "square.3.layers.3d.top.filled"
        }
    }
}

*/

@available(iOS 16.0, *)
struct LiftExerciseCard: View {
    // let presentation: LiftExamplePresentation
    @State private var sets = [
        ExerciseSet(id: 1, target: 12, reps: 12, weight: 16, completed: true),
        ExerciseSet(id: 2, target: 10, reps: 10, weight: 20),
        ExerciseSet(id: 3, target: 10, reps: 8, weight: 22)
    ]
    @State private var openCell: Cell?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(systemName: "dumbbell.fill")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 14))
                Text("Dumbbell press").font(.headline)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { openCell = nil }

            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Text("Set").frame(width: 24)
                    Text("Target").frame(maxWidth: .infinity)
                    Text("Result").frame(maxWidth: .infinity)
                    Text("kg").frame(maxWidth: .infinity)
                    Color.clear.frame(width: 44, height: 1)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .accessibilityHidden(true)

                ForEach($sets) { $set in
                    ExerciseSetLayout {
                        Text(set.id, format: .number)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 24)
                        wheel("Target", value: $set.target, cell: Cell(set: set.id, field: .target))
                            .zIndex(openCell == Cell(set: set.id, field: .target) ? 1 : 0)
                        wheel("Result", value: $set.reps, cell: Cell(set: set.id, field: .result))
                            .zIndex(openCell == Cell(set: set.id, field: .result) ? 1 : 0)
                        wheel("kg", value: $set.weight, cell: Cell(set: set.id, field: .weight))
                            .zIndex(openCell == Cell(set: set.id, field: .weight) ? 1 : 0)
                        Button {
                            openCell = nil
                            set.completed.toggle()
                        } label: {
                            Image(systemName: set.completed ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(set.completed ? Color.green : Color.secondary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(set.completed ? "Mark set \(set.id) incomplete" : "Complete set \(set.id)")
                    }
                    .padding(6)
                    .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 20))
                    .zIndex(openCell?.set == set.id ? 1 : 0)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Set \(set.id)")
                }
            }
            .monospacedDigit()
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                .onTapGesture { openCell = nil }
        }
        .liftDismissal(.outsideInteraction)
        // .onChange(of: presentation) { _ in openCell = nil }
        .accessibilityAction(.escape) { openCell = nil }
    }

    @ViewBuilder
    private func wheel(_ title: String, value: Binding<Int>, cell: Cell) -> some View {
        let expanded = Binding(get: { openCell == cell }, set: { isOpen in
            if isOpen { openCell = cell }
            else if openCell == cell { openCell = nil }
        })
        let content = ExampleWheel(title, value: value, isExpanded: expanded,
                                   vertical: cell.vertical, compact: true)
        Group {
            // Comparison demo: restore this switch in place of the Lift below.
            /*
            switch presentation {
            case .inline:
                content
            case .overlay:
                let size = ExampleWheelGeometry(title: title, vertical: cell.vertical, progress: 0, compact: true).size
                Color.clear
                    .frame(width: size.width, height: size.height)
                    .overlay { content }
            case .lift:
                Lift(isPresented: expanded) { content }
                    .liftPlacement(.source(anchor: .center))
            }
            */
            Lift(isPresented: expanded) { content }
                .liftPlacement(.source(anchor: .center))
        }
        .animation(reduceMotion ? nil : .interpolatingSpring(
            mass: 1, stiffness: 472.5, damping: expanded.wrappedValue ? 34.5 : 41),
                   value: expanded.wrappedValue)
    }

    private struct Cell: Equatable {
        let set: Int
        let field: Field
        var vertical: Bool { field == .weight }

        enum Field { case target, result, weight }
    }

    private struct ExerciseSet: Identifiable {
        let id: Int
        var target: Int
        var reps: Int
        var weight: Int
        var completed = false
    }
}

/// Aligns the table columns, stacking controls when inline expansion needs more room.
@available(iOS 16.0, *)
private struct ExerciseSetLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = proposal.width ?? sizes.reduce(16) { $0 + $1.width }
        let stacked = sizes.reduce(16) { $0 + $1.width } > width
        return CGSize(width: width, height: stacked
                      ? sizes.reduce(16) { $0 + $1.height }
                      : sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        if sizes.reduce(16, { $0 + $1.width }) > bounds.width {
            var y = bounds.minY
            for (index, subview) in subviews.enumerated() {
                subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                              proposal: ProposedViewSize(sizes[index]))
                y += sizes[index].height + 4
            }
        } else {
            let cellWidth = (bounds.width - 24 - 44 - 16) / 3
            let centers = [bounds.minX + 12,
                           bounds.minX + 28 + cellWidth / 2,
                           bounds.minX + 32 + cellWidth * 1.5,
                           bounds.minX + 36 + cellWidth * 2.5,
                           bounds.maxX - 22]
            for (index, subview) in subviews.enumerated() {
                subview.place(at: CGPoint(x: centers[index], y: bounds.midY), anchor: .center,
                              proposal: ProposedViewSize(sizes[index]))
            }
        }
    }
}
#endif
