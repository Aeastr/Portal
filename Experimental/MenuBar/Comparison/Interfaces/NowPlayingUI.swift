// Compile-time declarations only. No code from this file is linked or run.
import MediaCoreUI
import SwiftUI
public enum MediaArtworkSeed { case bundleImage(name: String), artworkToken(String) }
public enum FlipDirection { case forward, backward }
public struct MediaSessionModel {
    public struct ArtworkModel {
        public init(seed: MediaArtworkSeed?) { fatalError() }
    }
    public struct Waveform {
        public init(pid: Int32?, artworkSeed: MediaArtworkSeed?) { fatalError() }
    }
}
public final class ArtworkViewModel {
    public init(model: MediaSessionModel.ArtworkModel, placeholder: String?) { fatalError() }
    public var pendingFlipDirection: FlipDirection { get { fatalError() } set { fatalError() } }
    public func update(with model: MediaSessionModel.ArtworkModel) { fatalError() }
}
public final class WaveformViewModel {
    public init(model: MediaSessionModel.Waveform, state: WaveformState, useArtwork: Bool) { fatalError() }
    public func updateState(to active: WaveformState) { fatalError() }
}
public struct FlippingArtworkView: View {
    public init(viewModel: ArtworkViewModel) { fatalError() }
    public var body: some View { EmptyView() }
}
public struct MetadataView: View {
    public init(primaryText: String?, secondaryText: String?, showsExplicitBadge: Bool, shouldMarquee: Bool) { fatalError() }
    public var body: some View { EmptyView() }
}
public struct Waveform: View {
    public enum Size { case compact, regular }
    public init(viewModel: WaveformViewModel, size: Size) { fatalError() }
    public var body: some View { EmptyView() }
}
