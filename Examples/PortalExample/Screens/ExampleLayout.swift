#if canImport(UIKit)
import SwiftUI

enum ExampleLayout {
    static let cardWidth: CGFloat = 440
}
@available(iOS 16.0, *)
extension View {
    @ViewBuilder
    func exampleTitleStyle() -> some View {
        if #available(iOS 17.0, *) {
            toolbarTitleDisplayMode(.inlineLarge)
        } else {
            navigationBarTitleDisplayMode(.large)
        }
    }
}
#endif
