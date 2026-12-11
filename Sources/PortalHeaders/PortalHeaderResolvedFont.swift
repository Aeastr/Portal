import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@available(iOS 13.0, *)
internal struct PortalHeaderResolvedFont: Equatable, Sendable {
    let font: Font
    let pointSize: CGFloat
    let weight: Font.Weight

    static func interpolate(_ source: Self, _ destination: Self, progress: Double) -> Font {
        if progress <= 0 { return source.font }
        if progress >= 1 { return destination.font }
        let size = source.pointSize + (destination.pointSize - source.pointSize) * progress
        if #available(iOS 26.0, macOS 26.0, tvOS 26.0, watchOS 26.0, visionOS 26.0, *) {
            return destination.font.pointSize(size)
        }
        return .system(size: size, weight: destination.weight)
    }
}

@available(iOS 13.0, *)
internal struct PortalHeaderFontKey: PreferenceKey {
    static let defaultValue: [AnchorKeyID: PortalHeaderResolvedFont] = [:]
    static func reduce(value: inout [AnchorKeyID: PortalHeaderResolvedFont],
                       nextValue: () -> [AnchorKeyID: PortalHeaderResolvedFont]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// Explicit title fonts override inherited width and design on systems that
/// expose those environment modifiers.
@available(iOS 16.0, macOS 15.0, *)
internal struct PortalHeaderTitleTypography: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.1, *) {
            content.fontWidth(nil).fontDesign(nil)
        } else {
            content
        }
    }
}

/// Resolve in the actual endpoint environment, not the overlay's environment.
@available(iOS 16.0, macOS 15.0, *)
internal struct PortalHeaderFontMeasurement: ViewModifier {
    @Environment(\.fontResolutionContext) private var context
    @Environment(\.sizeCategory) private var sizeCategory
    let font: Font
    let key: AnchorKeyID

    func body(content: Content) -> some View {
        content.preference(key: PortalHeaderFontKey.self, value: [key: resolved])
    }

    private var resolved: PortalHeaderResolvedFont {
        if #available(iOS 26.0, macOS 26.0, tvOS 26.0, watchOS 26.0, visionOS 26.0, *) {
            let value = font.resolve(in: context)
            return PortalHeaderResolvedFont(font: Font(value.ctFont), pointSize: value.pointSize, weight: value.weight)
        }
        #if canImport(UIKit)
        // Older SwiftUI has no public opaque-Font resolution API. Resolve the
        // standard semantic presets through UIKit's Dynamic Type metrics.
        let styles: [(Font, UIFont.TextStyle, Font.Weight)] = [
            (.largeTitle, .largeTitle, .regular), (.title, .title1, .regular),
            (.title2, .title2, .regular), (.title3, .title3, .regular),
            (.headline, .headline, .semibold), (.subheadline, .subheadline, .regular),
            (.body, .body, .regular), (.callout, .callout, .regular),
            (.footnote, .footnote, .regular), (.caption, .caption1, .regular),
            (.caption2, .caption2, .regular)
        ]
        let categories: [ContentSizeCategory: UIContentSizeCategory] = [
            .extraSmall: .extraSmall, .small: .small, .medium: .medium, .large: .large,
            .extraLarge: .extraLarge, .extraExtraLarge: .extraExtraLarge,
            .extraExtraExtraLarge: .extraExtraExtraLarge,
            .accessibilityMedium: .accessibilityMedium, .accessibilityLarge: .accessibilityLarge,
            .accessibilityExtraLarge: .accessibilityExtraLarge,
            .accessibilityExtraExtraLarge: .accessibilityExtraExtraLarge,
            .accessibilityExtraExtraExtraLarge: .accessibilityExtraExtraExtraLarge
        ]
        let match = styles.first { font == $0.0 || font == $0.0.weight(.semibold) }
        let style = match?.1 ?? .body
        let weight: Font.Weight = match.map { font == $0.0.weight(.semibold) ? .semibold : $0.2 } ?? .regular
        let size = UIFont.preferredFont(forTextStyle: style,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: categories[sizeCategory] ?? .large)).pointSize
        return PortalHeaderResolvedFont(font: font, pointSize: size, weight: weight)
        #else
        return PortalHeaderResolvedFont(font: font, pointSize: 17, weight: .regular)
        #endif
    }
}
