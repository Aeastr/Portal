import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// One geometry describes both the caption/capsule drawing and the measured control.
struct ExampleWheelGeometry {
    let capsuleSize: CGSize
    let capsuleScale: CGFloat
    let captionSize: CGSize
    let captionCenter: CGPoint
    let captionScale: CGFloat
    let bounds: CGRect
    var size: CGSize { CGSize(width: ceil(bounds.width), height: ceil(bounds.height)) }

    #if canImport(UIKit)
    @MainActor init(title: String, vertical: Bool, progress: CGFloat, compact: Bool = false, traits: UITraitCollection = .current) {
        let metrics = UIFontMetrics(forTextStyle: .subheadline)
        let resting = metrics.scaledFont(for: .systemFont(ofSize: 15, weight: .medium), compatibleWith: traits)
        let expanded = metrics.scaledFont(for: .systemFont(ofSize: 15, weight: .semibold), compatibleWith: traits)
        let text = title as NSString
        let startWidth = ceil(text.size(withAttributes: [.font: resting]).width)
        let endWidth = ceil(text.size(withAttributes: [.font: expanded]).width)
        let height = title.isEmpty ? 0 : ceil(resting.lineHeight)
        self.init(vertical: vertical, progress: progress, compact: compact, startWidth: startWidth,
                  endWidth: endWidth, height: height)
    }
    #endif

    init(vertical: Bool, progress: CGFloat, compact: Bool, startWidth: CGFloat, endWidth: CGFloat, height: CGFloat) {
        let restingSize = CGSize(width: compact ? 60 : (vertical ? 70 : 140), height: vertical ? 50 : 52)
        let expandedSize = CGSize(width: vertical ? 70 : 318, height: vertical ? 318 : 70)
        capsuleSize = CGSize(width: restingSize.width + (expandedSize.width - restingSize.width) * progress,
                             height: restingSize.height + (expandedSize.height - restingSize.height) * progress)
        capsuleScale = 1 + 0.05 * progress
        captionSize = CGSize(width: startWidth + (endWidth - startWidth) * progress, height: compact ? height * progress : height)
        captionScale = 1 + 0.1 * progress
        let startX = -restingSize.width / 2 + 6 + startWidth / 2
        let startY = compact ? -restingSize.height / 2 : -restingSize.height / 2 - 6 - height / 2
        let endY = -expandedSize.height * 1.05 / 2 - 13 - height * 1.1 / 2
        captionCenter = CGPoint(x: startX * (1 - progress), y: startY + (endY - startY) * progress)
        let capsule = CGRect(x: -capsuleSize.width * capsuleScale / 2,
                             y: -capsuleSize.height * capsuleScale / 2,
                             width: capsuleSize.width * capsuleScale, height: capsuleSize.height * capsuleScale)
        let caption = CGRect(x: captionCenter.x - captionSize.width * captionScale / 2,
                             y: captionCenter.y - captionSize.height * captionScale / 2,
                             width: captionSize.width * captionScale, height: captionSize.height * captionScale)
        bounds = height == 0 ? capsule : capsule.union(caption)
    }

    static func spring(opening: Bool) -> Animation {
        .interpolatingSpring(mass: 1, stiffness: 472.5, damping: opening ? 34.5 : 41)
    }

    static func selection(in bounds: CGRect, numberWidth: CGFloat, vertical: Bool, progress: CGFloat) -> CGRect {
        let width = min(bounds.width - 12, numberWidth + 22)
        let height = vertical ? 38 * (1 + 0.25 * min(1, max(0, progress))) : max(1, bounds.height - 10)
        return CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
    }
}
