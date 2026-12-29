import Portal
import SwiftUI

struct ToolbarProfileExample: View {
    @State private var present = false
    @Namespace private var namespace

    var body: some View {
        NavigationStack {
            ScrollView {
                Text("Tap the avatar in the toolbar to see it expand into a sheet.")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .navigationTitle("Toolbar profile")
            .exampleHint("Return to the toolbar",
                         "Tap above the sheet, tap the large avatar, or drag down. Try reversing a drag halfway.")
            .toolbar {
                if #available(iOS 26, *) {
                    ToolbarItem(placement: .topBarTrailing) { avatarButton }
                        .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .navigationBarTrailing) { avatarButton }
                }
            }
            .sheet(isPresented: $present) {
                GeometryReader { proxy in
                    VStack(alignment: .leading) {
                        Avatar(expansion: 1)
                            .sharedElementDestination(id: "me", in: namespace)
                            .frame(width: max(0, proxy.size.width - 32),
                                   height: max(0, proxy.size.width - 32))
                            .padding(16)
                            .onTapGesture { present = false }
                            .accessibilityLabel("Close profile")
                            .accessibilityAddTraits(.isButton)
                        Text("@portal").padding(.horizontal)
                        Spacer()
                    }
                }
                .ignoresSafeArea()
                .presentationDetents([.fraction(0.8)])
            }
        }
    }

    private var avatarButton: some View {
        Button { present = true } label: {
            Avatar(expansion: 0)
                .sharedElementSource(id: "me", in: namespace)
                .frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open profile")
    }
}

// The same content type at both endpoints lets Portal interpolate the shape.
// A bundled system symbol keeps this project independent of image assets.
private struct Avatar: View, Animatable {
    nonisolated var expansion: Double

    nonisolated var animatableData: Double {
        get { expansion }
        set { expansion = newValue }
    }

    // Render the symbol and gradient together so they scale as one image.
    private static let artwork: Image = { @MainActor in
        let renderer = ImageRenderer(content:
            LinearGradient(colors: [.indigo, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay {
                    Image(systemName: "person.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.white)
                        .padding(80)
                }
                .frame(width: 400, height: 400)
        )
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "person.fill")
    }()

    var body: some View {
        Self.artwork
            .resizable()
            .scaledToFill()
            .clipShape(RoundedRectangle(cornerRadius: 20 + expansion * 10))
    }
}
