import SwiftUI
import Portal

@available(iOS 18.0, *)
struct CollapsingHeaderExample: View {
    var showsDismissButton = false
    @State private var showsSheet = false

    var body: some View {
        CollapsingHeaderDemo(showsDismissButton: showsDismissButton,
                             openSheet: { showsSheet = true })
            .sheet(isPresented: $showsSheet) {
                CollapsingHeaderDemo(showsDismissButton: true, openSheet: nil)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
    }
}

@available(iOS 18.0, *)
private struct CollapsingHeaderDemo: View {
    let showsDismissButton: Bool
    let openSheet: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var compact: CollapsingHeaderCompact = .titleAndAccessory
    @State private var accessoryLayout: CollapsingHeaderAccessoryLayout = .vertical
    @State private var largeImage = false
    @State private var longTitle = false
    @State private var showsSubtitle = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 24) {
                        CollapsingHeader(longTitle ? "Photos from all our favourite places" : "Photos",
                                         subtitle: "My Collection", navigationSubtitle: showsSubtitle ? "20 collections" : nil,
                                         compact: compact, layout: accessoryLayout) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: largeImage ? 128 : 64))
                                .foregroundStyle(.blue)
                        }
                        .titleFonts(expanded: UIFont.preferredFont(forTextStyle: .title1),
                                    compact: UIFont.preferredFont(forTextStyle: .headline), minimumScaleFactor: 1)
                        .padding(.top, 24)
                        .id("header")

                        VStack(alignment: .leading, spacing: 16) {
                            if let openSheet {
                                Button("Open in Sheet", systemImage: "rectangle.portrait.on.rectangle.portrait",
                                       action: openSheet)
                                    .buttonStyle(.bordered)
                            }
                            Picker("Navigation content", selection: $compact) {
                                Text("Title").tag(CollapsingHeaderCompact.title)
                                Text("Both").tag(CollapsingHeaderCompact.titleAndAccessory)
                                Text("Image").tag(CollapsingHeaderCompact.accessory)
                            }
                            .pickerStyle(.segmented)
                            if compact == .titleAndAccessory {
                                Picker("Compact layout", selection: $accessoryLayout) {
                                    Text("Side by side").tag(CollapsingHeaderAccessoryLayout.horizontal)
                                    Text("Stacked").tag(CollapsingHeaderAccessoryLayout.vertical)
                                }
                                .pickerStyle(.segmented)
                            }
                            Toggle("Long title", isOn: $longTitle)
                            Toggle("Navigation subtitle", isOn: $showsSubtitle)
                                .disabled(compact == .accessory)
                            Toggle("Larger image", isOn: $largeImage)
                            Text("Scroll partway, open a collection, then swipe back and cancel to check the header follows its page.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal)

                        ForEach(0..<20) { index in
                            NavigationLink {
                                CollapsingHeaderCollection(index: index)
                            } label: {
                                HStack {
                                    Image(systemName: "photo.fill").font(.largeTitle)
                                    Text("Collection \(index + 1)")
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption)
                                }
                                .padding(24)
                                .background(.blue.opacity(0.08), in: .rect(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal)
                            .id("collection-\(index)")
                        }
                    }
                    .padding(.bottom, 24)
                }
                .toolbar {
                    if showsDismissButton {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu("Scroll", systemImage: "arrow.up.arrow.down") {
                            Button("Back to header") { withAnimation { reader.scrollTo("header", anchor: .top) } }
                            Button("Scroll to collection 10") { withAnimation { reader.scrollTo("collection-9", anchor: .top) } }
                        }
                    }
                }
                .modifier(HeaderDemoToolbarBehavior())
            }
        }
    }
}

@available(iOS 18.0, *)
private struct CollapsingHeaderCollection: View {
    let index: Int

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                CollapsingHeader("Collection \(index + 1)", subtitle: "A header owned by this page", compact: .titleAndAccessory) {
                    Image(systemName: "photo.stack.fill")
                        .font(.system(size: 80))
                        .foregroundStyle(.orange)
                }
                .titleView {
                    Text("Collection \(index + 1)")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(.orange)
                }
                .padding(.top, 24)
                ForEach(0..<24) { photo in
                    RoundedRectangle(cornerRadius: 20)
                        .fill(.orange.opacity(0.08 + Double(photo % 4) * 0.04))
                        .frame(height: 180)
                        .overlay { Image(systemName: "photo").font(.largeTitle).foregroundStyle(.orange) }
                }
            }
            .padding(.horizontal)
        }
        .modifier(HeaderDemoToolbarBehavior())
    }
}

private struct HeaderDemoToolbarBehavior: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content.toolbarMinimizationBehavior(.never, for: .navigationBar)
        } else {
            content
        }
    }
}
