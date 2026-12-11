import Portal
import PortalHeaders
import PortalTransitions
import SwiftUI
import UIKit

// This client deliberately targets iOS 12. Importing every product is valid;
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
                PortalHeaderView()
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
            .portalHeaderDestination()
        }
        .portalHeader(title: "Compatibility", subtitle: "Available on iOS 16")
    }
}
