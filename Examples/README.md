# Portal examples

[PortalExample](PortalExample/README.md) contains the iOS demos and the visionOS record shelf.

## macOS

Both Mac examples use the root Portal target. Portal includes the optional `StatusItemSelection` helper. Both apps live outside the library.

- [Mac Lift](MacLift/README.md) exercises one live control within a window or across its edge.
- [Menu bar](MenuBar/README.md) includes Now Playing, Assistant and Focus Timer. The [guide](../Sources/Portal/Documentation.docc/MenuBar.md) shows how to connect two SwiftUI hosts and optionally add a fading highlight.

## Lift a control

```swift
import Portal
import SwiftUI

struct AdjustableControl: View {
    @State private var expanded = false
    @State private var value = 0.5

    var body: some View {
        Lift(isPresented: $expanded, boundary: .screen) {
            VStack {
                Button(expanded ? "Done" : "Adjust") { expanded.toggle() }
                Slider(value: $value)
            }
            .padding()
            .frame(width: expanded ? 280 : 140)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
        .animation(.spring, value: expanded)
    }
}
```

The default boundary is `.window`. It uses a transparent view above the window content. With `.screen`, the same live control can move outside its window in a child panel. Both preserve the inline size and hosting controller through the transition. The SwiftUI transaction drives the animation.

Run these from this directory with Xcode selected.

```sh
swift test --package-path ..
./MacLift/run.sh --check
./MacLift/run.sh --check-examples
./MacLift/run.sh --check-examples --screen
./MenuBar/run.sh --check
```

The Mac control demo uses package-level hooks for its custom wheel input and backdrop. Its checks also use testable access. The menu bar app requires macOS 27 for glass.
