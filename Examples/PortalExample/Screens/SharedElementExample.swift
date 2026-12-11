#if canImport(UIKit)
#if DEBUG
@_spi(PortalExample) import Portal
#else
import Portal
#endif
import SwiftUI

@available(iOS 16.0, *)
public struct SharedElementExample: View {
    @Namespace private var elements
    @State private var sheetItem: Item?
    @State private var showsGrid = true
    #if DEBUG
    @State private var recording = false
    @State private var report: URL?
    @State private var exportFailed = false
    #endif
    
    public init() {}
    
    public var body: some View {
        NavigationStack {
            Group {
                if showsGrid {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 20)],
                                  alignment: .leading, spacing: 24) {
                            Section {
                                albumLinks(Item.navigationAlbums)
                                    .buttonStyle(.plain)
                            } header: {
                                Text("Navigation").font(.title2.bold())
                            }
                            Section {
                                albumLinks(Item.sheetAlbums)
                                    .buttonStyle(.plain)
                            } header: {
                                Text("Sheet").font(.title2.bold())
                            }
                        }
                                  .padding(20)
                                  .frame(maxWidth: .infinity)
                    }
                } else {
                    List {
                        Section("Navigation") { albumLinks(Item.navigationAlbums) }
                        Section("Sheet") { albumLinks(Item.sheetAlbums) }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .exampleHint("Open an album",
                         "Navigation opens a page; swipe back to return. Sheet opens a sheet; drag down to return.")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    #if DEBUG
                    Menu {
                        layoutPicker
                        Divider()
                        if recording {
                            Button("Stop and Save Diagnostics") {
                                recording = false
                                Task {
                                    do { report = try await PortalTransitionDiagnostics.finish() }
                                    catch { exportFailed = true }
                                }
                            }
                        } else {
                            if let report { ShareLink("Share Diagnostics", item: report) }
                            Button("Record Transitions") {
                                report = nil
                                PortalTransitionDiagnostics.start()
                                recording = true
                            }
                        }
                    } label: {
                        Label("Layout and Diagnostics", systemImage: recording ? "record.circle" :
                              (showsGrid ? "square.grid.2x2" : "list.bullet"))
                    }
                    .alert("Couldn’t save diagnostics. Record the transition again.", isPresented: $exportFailed) {
                        Button("OK", role: .cancel) {}
                    }
                    #else
                    layoutPicker
                    #endif
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Albums")
            .exampleTitleStyle()
            .navigationDestination(for: Item.self) { item in detail(item) }
            .sheet(item: $sheetItem) { item in
                NavigationStack {
                    detail(item)
                        .toolbar { Button("Done", systemImage: "checkmark") { sheetItem = nil } }
                }
            }
        }
    }
    
    private var layoutPicker: some View {
        Picker("Layout", selection: $showsGrid) {
            Label("Grid", systemImage: "square.grid.2x2").tag(true)
            Label("List", systemImage: "list.bullet").tag(false)
        }
        .pickerStyle(.menu)
    }

    private func albumLinks(_ items: [Item]) -> some View {
        ForEach(items) { item in
            if item.opensSheet {
                Button { sheetItem = item } label: { albumLabel(item)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(value: item) { albumLabel(item) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
        }
    }
    
    private func albumLabel(_ item: Item) -> some View {
        let layout = showsGrid
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            // Keep layout outside the marker so both endpoints host AlbumCover.
            tile(item, expanded: false)
                .sharedElementSource(id: item.id, in: elements,
                                     hidesWhilePresented: item.opensSheet)
                .aspectRatio(1, contentMode: .fit)
                .frame(width: showsGrid ? nil : 72, height: showsGrid ? nil : 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline).foregroundStyle(.primary)
                Text(item.artist).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
    
    private func detail(_ item: Item) -> some View {
        GeometryReader { geometry in
            let usesColumns = geometry.size.width > 500 && geometry.size.width > geometry.size.height
            let coverSize = min(320, max(0, geometry.size.width - 48),
                                max(0, geometry.size.height - 48) * (usesColumns ? 1 : 0.5))
            let layout = usesColumns
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 24))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 24))

            ScrollView {
                layout {
                    tile(item, expanded: true)
                        .sharedElementDestination(id: item.id, in: elements)
                        .frame(width: coverSize, height: coverSize)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).font(.largeTitle.bold())
                        Text(item.artist).font(.title3).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: usesColumns ? 320 : coverSize, alignment: .leading)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
        }
        .exampleHint("Return to the collection", item.opensSheet
                     ? "Drag the sheet down or tap Done to return the cover."
                     : "Swipe back or use the back button to return the cover.")
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    private func tile(_ item: Item, expanded: Bool) -> AlbumCover {
        AlbumCover(cover: item.cover, title: item.title, expansion: expanded ? 1 : 0)
    }
    
    private struct AlbumCover: View, Animatable {
        let cover: String
        let title: String
        nonisolated var expansion: Double
        
        nonisolated var animatableData: Double {
            get { expansion }
            set { expansion = newValue }
        }
        
        var body: some View {
            Image(cover)
                .resizable()
                .scaledToFill()
                .clipShape(RoundedRectangle(cornerRadius: 12 + expansion * 8))
                .accessibilityLabel("\(title) album cover")
        }
    }
    
    private struct Item: Identifiable, Hashable {
        let id: Int
        let title: String
        let cover: String
        let artist: String
        var opensSheet = false
        
        static let navigationAlbums = [
            Item(id: 10, title: "Blue Hour", cover: "AlbumBlueHour", artist: "Low Tide"),
            Item(id: 11, title: "Soft Focus", cover: "AlbumSoftFocus", artist: "Sunday Light")
        ]
        static let sheetAlbums = [
            Item(id: 12, title: "Afterimage", cover: "AlbumAfterimage", artist: "Quiet Forms", opensSheet: true),
            Item(id: 13, title: "Still Life", cover: "AlbumStillLife", artist: "Paper Gardens", opensSheet: true)
        ]
    }
}

#Preview("Navigation and sheet transitions") {
    if #available(iOS 16.0, *) {
        SharedElementExample()
    } else {
        
        Text("Shared Elements are not Available for Platform versions below 16.0")
    }
}
#endif
