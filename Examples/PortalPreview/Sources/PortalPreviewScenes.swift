import Portal
import SwiftUI

enum PortalPreviewScene: String, CaseIterable, Identifiable {
    case verticalWheel = "vertical-wheel"
    case horizontalWheel = "horizontal-wheel"
    case datePhone = "date-iphone"
    case dateDuo = "date-duo"
    case albumNavigation = "album-navigation"
    case albumSheet = "album-sheet"

    var id: Self { self }
    var title: String {
        switch self {
        case .verticalWheel: "Vertical wheel"
        case .horizontalWheel: "Horizontal wheel"
        case .datePhone: "Date · iPhone"
        case .dateDuo: "Date · iPhone Duo closed"
        case .albumNavigation: "Album · navigation"
        case .albumSheet: "Album · sheet"
        }
    }

    static var launchSelection: Self? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--preview-scene"), arguments.indices.contains(index + 1) else { return nil }
        return Self(rawValue: arguments[index + 1])
    }
}

struct PortalPreviewRoot: View {
    @State private var selection = PortalPreviewScene.launchSelection

    var body: some View {
        Group {
            if let selection {
                scene(selection)
                    .id(selection)
                    .overlay(alignment: .bottomLeading) {
                        // An unobtrusive way back to the chooser, outside the components.
                        Color.clear
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                            .onLongPressGesture(minimumDuration: 1.2) { self.selection = nil }
                            .accessibilityLabel("Choose a preview")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityAction { self.selection = nil }
                    }
                    .statusBarHidden()
                    .persistentSystemOverlays(.hidden)
            } else {
                NavigationStack {
                    List {
                        Section("Wheels") { choices([.verticalWheel, .horizontalWheel]) }
                        Section("Date") { choices([.datePhone, .dateDuo]) }
                        Section("Albums") { choices([.albumNavigation, .albumSheet]) }
                        Section {
                            Text("Choose a scene, then start recording. Press and hold the bottom-left corner to return here.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .navigationTitle("Portal Previews")
                }
            }
        }
    }

    private func choices(_ scenes: [PortalPreviewScene]) -> some View {
        ForEach(scenes) { scene in
            Button(scene.title) { selection = scene }
        }
    }

    @ViewBuilder
    private func scene(_ scene: PortalPreviewScene) -> some View {
        switch scene {
        case .verticalWheel: PortalWheelPreview(vertical: true)
        case .horizontalWheel: PortalWheelPreview(vertical: false)
        case .datePhone, .dateDuo: PortalDatePreview()
        case .albumNavigation: PortalAlbumPreview(presentsSheet: false)
        case .albumSheet: PortalAlbumPreview(presentsSheet: true)
        }
    }
}

private struct PortalWheelPreview: View {
    let vertical: Bool
    @State private var value = 12
    @State private var expanded = false

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            Lift(isPresented: $expanded) {
                ExampleWheel(vertical ? "kg" : "Reps", value: $value, isExpanded: $expanded,
                             vertical: vertical, compact: true)
            }
            .liftDismissal(.outsideInteraction)
            .animation(.interpolatingSpring(mass: 1, stiffness: 472.5, damping: expanded ? 34.5 : 41), value: expanded)
            .fixedSize()
        }
    }
}

private struct PortalDatePreview: View {
    @State private var selectedDate = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 11))!
    @State private var expanded = false
    @State private var verticalToolbar = false

    var body: some View {
        NavigationStack {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar {
                    if #available(iOS 27.1, *) {
                        ToolbarItem(placement: .topBarTrailing) { dateControl }
                            .axisBehavior(.verticalPreferred)
                            .sharedBackgroundVisibility(.hidden)
                    } else if #available(iOS 26.0, *) {
                        ToolbarItem(placement: .topBarTrailing) { dateControl }
                            .sharedBackgroundVisibility(.hidden)
                    } else {
                        ToolbarItem(placement: .topBarTrailing) { dateControl }
                    }
                }
        }
    }

    private var dateControl: some View {
        ToolbarDateLift(selection: $selectedDate, isExpanded: $expanded, vertical: verticalToolbar)
            .background {
                if #available(iOS 27.1, *) {
                    DateToolbarAxisReader(isVertical: $verticalToolbar)
                        .frame(width: 0, height: 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

private struct PortalAlbumPreview: View {
    let presentsSheet: Bool
    @Namespace private var elements
    @State private var presented = false

    private var title: String { presentsSheet ? "Afterimage" : "Blue Hour" }
    private var artist: String { presentsSheet ? "Quiet Forms" : "Low Tide" }
    private var artwork: String { presentsSheet ? "AlbumAfterimage" : "AlbumBlueHour" }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
                Button { presented = true } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        PortalPreviewArtwork(asset: artwork, expansion: 0)
                            .sharedElementSource(id: artwork, in: elements)
                            .frame(width: 168, height: 168)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).font(.headline).foregroundStyle(.primary)
                            Text(artist).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: navigationPresented) {
                detail
                    .navigationBarBackButtonHidden()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { presented = false } label: { Image(systemName: "chevron.left") }
                                .accessibilityLabel("Back")
                        }
                    }
            }
            .sheet(isPresented: sheetPresented) {
                NavigationStack {
                    detail
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button { presented = false } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel("Close")
                            }
                        }
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.light)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
            }
        }
    }

    private var navigationPresented: Binding<Bool> {
        Binding(get: { !presentsSheet && presented }, set: { if !presentsSheet { presented = $0 } })
    }

    private var sheetPresented: Binding<Bool> {
        Binding(get: { presentsSheet && presented }, set: { if presentsSheet { presented = $0 } })
    }

    private var detail: some View {
        GeometryReader { geometry in
            let size = min(320, max(1, geometry.size.width - 48))
            VStack(alignment: .leading, spacing: 24) {
                PortalPreviewArtwork(asset: artwork, expansion: 1)
                    .sharedElementDestination(id: artwork, in: elements)
                    .frame(width: size, height: size)
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.largeTitle.bold())
                    Text(artist).font(.title3).foregroundStyle(.secondary)
                }
                .frame(width: size, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

private struct PortalPreviewArtwork: View, Animatable {
    let asset: String
    nonisolated var expansion: Double
    nonisolated var animatableData: Double {
        get { expansion }
        set { expansion = newValue }
    }

    var body: some View {
        Image(asset)
            .resizable()
            .scaledToFill()
            .clipShape(RoundedRectangle(cornerRadius: 12 + 8 * expansion))
    }
}
