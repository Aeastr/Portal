#if os(visionOS)
import Portal
import SwiftUI

@main
struct SpatialRecordsApp: App {
    var body: some Scene {
        WindowGroup {
            RecordLibrary()
        }
        .defaultSize(width: 900, height: 540)
    }
}

private enum Album: String, CaseIterable {
    case blue = "Blue Hour"
    case focus = "Soft Focus"
    case afterimage = "Afterimage"
    case still = "Still Life"

    var artist: String {
        switch self {
        case .blue: "Low Tide"
        case .focus: "Sunday Light"
        case .afterimage: "Quiet Forms"
        case .still: "Paper Gardens"
        }
    }

    func cover(_ side: CGFloat) -> some View {
        Image("Album" + rawValue.replacingOccurrences(of: " ", with: ""))
            .resizable()
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: side * 0.055))
            .accessibilityHidden(true)
    }
}

private struct RecordLibrary: View {
    @Namespace private var artwork
    @State private var selected = Album.blue
    @State private var progress: CGFloat = 0
    @State private var lifted = false
    @State private var level = 65
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = false
    @State private var elapsed = 0

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 36) {
                Text("Record shelf").font(.largeTitle.bold())
                    .frame(width: 320, alignment: .leading)
                gain.frame(maxWidth: .infinity)
            }
            HStack(spacing: 36) {
                VStack(spacing: 10) {
                    ForEach(Album.allCases, id: \.self) { album in
                        Button {
                            selected = album
                            elapsed = 0
                            playing = false
                        } label: {
                            HStack(spacing: 14) {
                                album.cover(64)
                                    .sharedElementSource(id: album, in: artwork)
                                VStack(alignment: .leading) {
                                    Text(album.rawValue).font(.headline)
                                    Text(album.artist).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selected == album { Image(systemName: "checkmark") }
                            }
                            .padding(10)
                            .background(.white.opacity(album == selected ? 0.13 : 0), in: .rect(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                        .disabled(progress != 0)
                    }
                }
                .frame(width: 320)
                VStack(spacing: 16) {
                    ZStack {
                        if progress == 0 {
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 110)).foregroundStyle(.tertiary)
                        }
                        selected.cover(260)
                            .sharedElementDestination(id: selected, in: artwork)
                    }
                    Button(progress == 0 ? "Show cover" : "Return") {
                        withAnimation(.easeInOut(duration: 0.65)) { progress = progress == 0 ? 1 : 0 }
                    }
                    Slider(value: $progress)
                        .accessibilityLabel("Artwork transition")
                }
                .frame(maxWidth: .infinity)
            }
            .sharedElementTransition(progress: progress, in: artwork)
            .sharedElementDepth(.arc(32))
        }
        .padding(36)
        .frame(minWidth: 840, minHeight: 540)
        .ornament(attachmentAnchor: .scene(.bottom), contentAlignment: .top) {
            transport.padding(14).glassBackgroundEffect(in: .capsule)
                .padding(.top, 14)
        }
        .task(id: playing) {
            while playing && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                elapsed = (elapsed + 1) % 240
            }
        }
    }

    private var gain: some View {
        Lift(isPresented: $lifted) {
            ExampleWheel("Level", value: $level, isExpanded: $lifted, vertical: false)
                // Keep the translucent wheel off the window plane even at rest.
                // At zero depth visionOS blends its fills differently after reparenting.
                .offset(z: 1)
        }
        .liftPlacement(.source(anchor: .center))
        .fixedSize()
        .frame(height: ExampleWheelGeometry(title: "Level", vertical: false, progress: 0).size.height)
        .liftFade(.never)
        .liftDepth(24)
        .liftDismissal(.outsideInteraction)
        .animation(reduceMotion ? nil : ExampleWheelGeometry.spring(opening: lifted), value: lifted)
    }

    private var transport: some View {
        HStack(spacing: 18) {
            selected.cover(46)
            Text(selected.rawValue).font(.headline)
            Button { playing.toggle() } label: {
                Label(playing ? "Pause preview" : "Play preview", systemImage: playing ? "pause.fill" : "play.fill")
            }
            .labelStyle(.iconOnly)
            ProgressView(value: Double(elapsed), total: 240).frame(width: 140)
            Text(String(format: "%d:%02d", elapsed / 60, elapsed % 60)).monospacedDigit()
        }
    }
}
#endif
