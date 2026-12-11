import Portal
import SwiftUI
import UIKit

// This client deliberately targets iOS 12. Importing Portal is valid;
// component construction is confined to the supported availability branch.
@MainActor
func makeCompatibilityScreen() -> UIViewController {
    if #available(iOS 16, *) {
        return UIHostingController(rootView: CompatibilityScreen())
    }
    return UIViewController()
}

@available(iOS 16, *)
private struct CompatibilityScreen: View {
    @State private var expanded = false
    @Namespace private var elements

    var body: some View {
        NavigationStack {
            ScrollView {
                if #available(iOS 18, *) {
                    CollapsingHeader("Compatibility", subtitle: "Header available on iOS 18")
                }
                Lift(isPresented: $expanded) {
                    Text("Live content")
                        .frame(width: expanded ? 240 : 120)
                }
                .animation(.easeInOut, value: expanded)
                .liftPlacement(.source())
                .liftDismissal(.outsideInteraction)
                Text("Source").sharedElementSource(id: 1, in: elements)
                Text("Destination").sharedElementDestination(id: 1, in: elements)
            }
        }
    }
}
