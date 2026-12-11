#if canImport(UIKit)
import SwiftUI

/// Shared, persistent guidance outside the example's scrolling content.
@available(iOS 16.0, *)
extension View {
    @ViewBuilder
    func exampleHint(_ title: String, _ message: String) -> some View {
        if #available(iOS 26.0, *) {
            safeAreaBar(edge: .bottom) { ExampleHint(title: title, message: message) }
        } else {
            safeAreaInset(edge: .bottom, spacing: 0) {
                ExampleHint(title: title, message: message)
                    .background(.regularMaterial)
            }
        }
    }
}

@available(iOS 16.0, *)
private struct ExampleHint: View {
    let title: String
    let message: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.footnote.weight(.semibold))
            Text(message).font(.footnote).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 560, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
#endif
