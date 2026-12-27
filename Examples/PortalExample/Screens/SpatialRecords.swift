#if os(visionOS)
import Portal
import RealityKit
import SwiftUI

@main
struct SpatialRecordsApp: App {
    @StateObject private var records = LiftVolume<Album>(id: "record")

    var body: some SwiftUI.Scene {
        WindowGroup {
            RecordLibrary(records: records)
        }
        .defaultSize(width: 900, height: 620)

        records.scene { album in
            Vinyl(album: album)
        }
        .defaultSize(width: 0.46, height: 0.46, depth: 0.42, in: .meters)
    }
}

private enum Album: String, CaseIterable, Codable {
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

    var color: UIColor {
        switch self {
        case .blue: .systemCyan
        case .focus: .systemPink
        case .afterimage: .systemOrange
        case .still: .systemMint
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
    @ObservedObject var records: LiftVolume<Album>
    @Namespace private var artwork
    @State private var selected = Album.blue
    @State private var progress: CGFloat = 0
    @State private var lifted = false
    @State private var pinned = false
    @State private var level = 65.0
    @State private var playing = false
    @State private var elapsed = 0

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text("Record shelf").font(.largeTitle.bold())
                Spacer()
                gain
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
                        if records.isPresented(selected) {
                            Label("Vinyl open", systemImage: "cube")
                        } else if progress == 0 {
                            Image(systemName: "opticaldisc")
                                .font(.system(size: 110)).foregroundStyle(.tertiary)
                        }
                        records.source(for: selected) {
                            selected.cover(260)
                                .sharedElementDestination(id: selected, in: artwork)
                        }
                    }
                    HStack {
                        Button(progress == 0 ? "Show cover" : "Return") {
                            withAnimation(.easeInOut(duration: 0.65)) { progress = progress == 0 ? 1 : 0 }
                        }
                        .disabled(records.isPresented(selected))
                        records.button(for: selected) { open in
                            Label(open ? "Close vinyl" : "Inspect vinyl", systemImage: "cube")
                        }
                        .disabled(progress > 0 && progress < 1)
                    }
                    Slider(value: $progress)
                        .accessibilityLabel("Artwork transition")
                        .disabled(records.isPresented(selected))
                }
                .frame(maxWidth: .infinity)
            }
            .sharedElementTransition(progress: progress, in: artwork)
            .sharedElementDepth(.arc(32))

            transport
                .liftOrnament(isPresented: $pinned) {
                    transport.padding(14).glassBackgroundEffect(in: .capsule)
                }
        }
        .padding(36)
        .frame(minWidth: 840, minHeight: 600)
        .task(id: playing) {
            while playing && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                elapsed = (elapsed + 1) % 240
            }
        }
    }

    private var gain: some View {
        Lift(isPresented: $lifted) {
            VStack {
                Button { lifted.toggle() } label: {
                    Label(lifted ? "Done" : "Level \(Int(level))", systemImage: "slider.horizontal.3")
                }
                if lifted {
                    Slider(value: $level, in: 0...100).accessibilityLabel("Level")
                }
            }
            .padding(lifted ? 20 : 0)
            .frame(width: lifted ? 320 : 162)
            .glassBackgroundEffect(in: .rect(cornerRadius: 30), displayMode: lifted ? .always : .never)
        }
        .liftDepth(24)
        .liftDismissal(.outsideInteraction)
        .animation(.smooth, value: lifted)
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
            Button(pinned ? "Dock" : "Pin below") { pinned.toggle() }
        }
    }
}

private struct Vinyl: View {
    let album: Album
    @State private var angle = 0.0
    @GestureState private var drag = CGSize.zero

    var body: some View {
        RealityView { content in
            let record = Entity()
            @MainActor func disc(radius: Float, height: Float, color: UIColor, position: SIMD3<Float> = .zero) {
                let material = SimpleMaterial(color: color, roughness: 0.32, isMetallic: false)
                let part = ModelEntity(mesh: .generateCylinder(height: height, radius: radius), materials: [material])
                part.position = position
                record.addChild(part)
            }
            disc(radius: 0.15, height: 0.004, color: .init(white: 0.09, alpha: 1))
            disc(radius: 0.051, height: 0.005, color: album.color)
            disc(radius: 0.005, height: 0.006, color: .black)
            disc(radius: 0.009, height: 0.006, color: .white, position: [0, 0, -0.03])
            record.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            record.generateCollisionShapes(recursive: true)
            record.components.set(InputTargetComponent())
            record.components.set(HoverEffectComponent())
            content.add(record)
        }
        .rotation3DEffect(.degrees(angle + drag.width * 0.4), axis: (0, 1, 0))
        .rotation3DEffect(.degrees(-drag.height * 0.3), axis: (1, 0, 0))
        .gesture(DragGesture().targetedToAnyEntity()
            .updating($drag) { value, state, _ in state = value.translation }
            .onEnded { value in angle += value.translation.width * 0.4 })
        .accessibilityLabel("\(album.rawValue) vinyl")
        .accessibilityAdjustableAction { direction in angle += direction == .increment ? 30 : -30 }
    }
}
#endif
