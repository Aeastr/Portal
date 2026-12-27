#if os(visionOS)
import SwiftUI

/// Share one instance between the source window and the volumetric scene.
/// Values identify windows. Keep editable data in a shared model keyed by the value.
@MainActor
public final class LiftVolume<Value: Hashable & Codable>: ObservableObject {
    private let id: String
    @Published private var presentations: [UUID: Value] = [:]

    /// Use a unique scene ID within the app.
    public init(id: String) {
        self.id = id
    }

    /// True after a destination appears, including one restored by the system.
    public func isPresented(_ value: Value) -> Bool {
        presentations.values.contains(value)
    }

    /// Registers a volumetric window group. Declare this alongside the main WindowGroup.
    public func scene<Content: View>(@ViewBuilder content: @escaping (Value) -> Content) -> some Scene {
        WindowGroup(id: id, for: Value.self) { $value in
            if let value {
                VolumeDestination(volume: self, value: value, content: content(value))
                    .id(value)
            }
        }
        .windowStyle(.volumetric)
    }

    /// Presents the value or dismisses its open volume. The label receives the actual presentation state.
    public func button<Label: View>(for value: Value, @ViewBuilder label: @escaping (Bool) -> Label) -> some View {
        VolumeButton(volume: self, value: value, label: label)
    }

    /// Leaves a layout slot in the source window while the matching volume is visible.
    /// Put any dismissal control outside this view so it stays accessible.
    public func source<Content: View>(for value: Value, @ViewBuilder content: () -> Content) -> some View {
        VolumeSource(volume: self, value: value, content: content())
    }

    private struct VolumeSource<Content: View>: View {
        @ObservedObject var volume: LiftVolume
        let value: Value
        let content: Content
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            let presented = volume.isPresented(value)
            content
                .offset(z: SpatialMotion.elevation(24, presented: presented, reduceMotion: reduceMotion))
                .opacity(presented ? 0 : 1)
                .allowsHitTesting(!presented)
                .accessibilityHidden(presented)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: presented)
        }
    }

    func register(_ value: Value, token: UUID) {
        presentations[token] = value
    }

    func unregister(_ token: UUID) {
        presentations[token] = nil
    }

    private struct VolumeDestination<Content: View>: View {
        let volume: LiftVolume
        let value: Value
        let content: Content
        @State private var token = UUID()

        var body: some View {
            content
                .onAppear { volume.register(value, token: token) }
                .onDisappear { volume.unregister(token) }
        }
    }

    private struct VolumeButton<Label: View>: View {
        @ObservedObject var volume: LiftVolume
        let value: Value
        let label: (Bool) -> Label
        @Environment(\.openWindow) private var openWindow
        @Environment(\.dismissWindow) private var dismissWindow
        @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows

        var body: some View {
            let presented = volume.isPresented(value)
            Button {
                if presented {
                    dismissWindow(id: volume.id, value: value)
                } else {
                    openWindow(id: volume.id, value: value)
                }
            } label: {
                label(presented)
            }
            .disabled(!supportsMultipleWindows && !presented)
        }
    }
}
#endif
