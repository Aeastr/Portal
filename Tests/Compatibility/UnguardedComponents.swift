import Portal
import PortalHeaders
import SwiftUI

// Expected compiler errors: these APIs must remain unavailable before iOS 16.
@available(iOS 14, *)
private struct UnguardedScreen: View {
    @Namespace private var elements

    var body: some View {
        VStack {
            Lift(isPresented: .constant(false)) { Text("Live content") }
            Text("Source").sharedElementSource(id: 1, in: elements)
            Text("Destination").sharedElementDestination(id: 1, in: elements)
            PortalHeaderView()
        }
    }
}
