import SwiftUI

/// One title, laid out at its intrinsic size and centered independently of its
/// changing glyph width. Position, font size and visibility share one clock.
@available(iOS 16.0, macOS 15.0, *)
internal struct PortalHeaderTitleTransition: View, Animatable {
    let title: String
    let sourceFont: PortalHeaderResolvedFont
    let destinationFont: PortalHeaderResolvedFont
    let sourceRect: CGRect
    let destinationRect: CGRect
    nonisolated var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let t = min(max(progress, 0), 1)
        let x = sourceRect.midX + (destinationRect.midX - sourceRect.midX) * t
        let y = sourceRect.midY + (destinationRect.midY - sourceRect.midY) * t
        Text(title)
            .font(PortalHeaderResolvedFont.interpolate(sourceFont, destinationFont, progress: t))
            // Explicit endpoint fonts own title typography, independently of body text.
            .modifier(PortalHeaderTitleTypography())
            .foregroundStyle(.primary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: true)
            .position(x: x, y: y)
            .opacity(t > 0 && t < 1 ? 1 : 0)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            // The animatable value already represents this frame. Descendant
            // font/position/opacity animations would lag behind that value.
            .transaction { $0.animation = nil }
    }
}
