import SwiftUI

@main
struct PortalExampleApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    LiftExample()
                        .navigationTitle("Wheels")
                }
                .tabItem { Label("Wheels", systemImage: "slider.horizontal.3") }

                NavigationStack {
                    LiftToolbarDateExample()
                }
                .tabItem { Label("Date", systemImage: "calendar") }

                SharedElementExample()
                    .tabItem { Label("Navigation", systemImage: "rectangle.on.rectangle") }

                SharedElementFadeExample()
                    .tabItem { Label("Fade", systemImage: "circle.lefthalf.filled") }

                ToolbarProfileExample()
                    .tabItem { Label("Profile", systemImage: "person.crop.circle") }

                if #available(iOS 18.0, *) {
                    CollapsingHeaderExample()
                        .tabItem { Label("Headers", systemImage: "textformat.size") }
                }
            }
        }
    }
}
