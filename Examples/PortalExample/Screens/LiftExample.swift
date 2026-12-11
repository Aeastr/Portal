#if canImport(UIKit)
import SwiftUI

@available(iOS 16.0, *)
public struct LiftExample: View {
    // Comparison demo: restore this state, the menu, and the card switching code together.
    // @State private var presentation = LiftExamplePresentation.lift
    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // LiftExerciseCard(presentation: presentation) // Comparison demo
                LiftExerciseCard()
                    .zIndex(1)
            }
            .frame(maxWidth: ExampleLayout.cardWidth)
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .exampleHint("Adjust a set", "Swipe Target or Result sideways, or kg vertically. Tap to expand. \(presentationNote)")
        .exampleTitleStyle()
        /* Comparison demo menu
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Picker("Presentation", selection: $presentation) {
                        ForEach(LiftExamplePresentation.allCases) { option in
                            Label(option.rawValue, systemImage: option.systemImage)
                                .tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(presentation.rawValue, systemImage: presentation.systemImage)
                        .labelStyle(.titleAndIcon)
                }
            }
        }
        */
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private let presentationNote = "Lift expands above the toolbar. Tap outside to close."

    /* Comparison demo notes
    private var presentationNote: String {
        switch presentation {
        case .inline: "Inline moves the surrounding content."
        case .overlay: "Overlay expands over the card, below the toolbar."
        case .lift: "Lift expands above the toolbar. Tap outside to close."
        }
    }
    */
}

#Preview("Lift: exercise card") {
    if #available(iOS 16.0, *) {
        NavigationStack { LiftExample().navigationTitle("Wheels") }
    }
}
#endif
