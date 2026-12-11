import Foundation
import CoreGraphics

/// Measured geometry in one navigation container, at normalized scroll offset zero.
/// The interpolation starts from a fixed reference, not a source that keeps moving
/// underneath it. Scroll displacement is applied exactly once.
struct CollapsingHeaderLayout {
    struct Frames: Equatable {
        var title: CGRect
        var accessory: CGRect
    }

    let expanded: Frames
    let compact: Frames
    let movesTitle: Bool
    let movesAccessory: Bool
    let start: CGFloat
    let end: CGFloat
    let gap: CGFloat

    init(expanded: Frames, compact: Frames, movesTitle: Bool, movesAccessory: Bool,
         toolbarBottom: CGFloat, gap: CGFloat = 8) {
        self.expanded = expanded
        self.compact = compact
        self.movesTitle = movesTitle
        self.movesAccessory = movesAccessory
        self.gap = gap
        let accessoryExists = PresentationGeometry.isUsable(expanded.accessory)
        if accessoryExists && !movesAccessory {
            // The title cannot overtake an image which remains in the scroll view.
            start = max(0, expanded.accessory.maxY - toolbarBottom)
        } else {
            let leading = accessoryExists ? expanded.accessory : expanded.title
            start = max(0, leading.minY - toolbarBottom)
        }
        let lastSource = movesTitle ? expanded.title : expanded.accessory
        let lastDestination = movesTitle ? compact.title : compact.accessory
        end = max(start + max(1, lastSource.height), lastSource.midY - lastDestination.midY)
    }

    func progress(at offset: CGFloat) -> CGFloat {
        guard offset.isFinite, start.isFinite, end.isFinite, end > start else { return 0 }
        return min(1, max(0, (offset - start) / (end - start)))
    }

    func frames(at offset: CGFloat) -> Frames {
        let progress = progress(at: offset)
        let inline = Frames(title: expanded.title.offsetBy(dx: 0, dy: -offset),
                            accessory: expanded.accessory.offsetBy(dx: 0, dy: -offset))
        guard progress > 0 else { return inline }
        var result = Frames(
            title: movesTitle ? PresentationGeometry.interpolate(
                from: expanded.title.offsetBy(dx: 0, dy: -start), to: compact.title, progress: progress) : inline.title,
            accessory: movesAccessory ? PresentationGeometry.interpolate(
                from: expanded.accessory.offsetBy(dx: 0, dy: -start), to: compact.accessory, progress: progress) : inline.accessory
        )
        if movesTitle && movesAccessory && progress < 1 {
            result = Self.separated(result, source: expanded, destination: compact, progress: progress, gap: gap)
        }
        return result
    }

    /// Rotate the pair's separation from stacked to side-by-side continuously.
    /// Independent center interpolation can send the title through the accessory.
    private static func separated(_ frames: Frames, source: Frames, destination: Frames,
                                  progress: CGFloat, gap: CGFloat) -> Frames {
        let sourceVector = CGPoint(x: source.accessory.midX - source.title.midX,
                                   y: source.accessory.midY - source.title.midY)
        let targetVector = CGPoint(x: destination.accessory.midX - destination.title.midX,
                                   y: destination.accessory.midY - destination.title.midY)
        let firstAngle = atan2(sourceVector.y, sourceVector.x)
        var delta = atan2(targetVector.y, targetVector.x) - firstAngle
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        let angle = firstAngle + delta * progress
        let dx = cos(angle), dy = sin(angle)
        let horizontal = (frames.title.width + frames.accessory.width) / 2 + gap
        let vertical = (frames.title.height + frames.accessory.height) / 2 + gap
        let required = min(abs(dx) > 0.00001 ? horizontal / abs(dx) : .infinity,
                           abs(dy) > 0.00001 ? vertical / abs(dy) : .infinity)
        let sourceDistance = hypot(sourceVector.x, sourceVector.y)
        let targetDistance = hypot(targetVector.x, targetVector.y)
        let distance = max(required, sourceDistance + (targetDistance - sourceDistance) * progress)
        // Keep title travel monotonic. Route the accessory around its measured
        // title bounds instead of displacing the title to resolve collisions.
        let center = CGPoint(x: frames.title.midX, y: frames.title.midY)
        return Frames(
            title: frames.title,
            accessory: CGRect(x: center.x + dx * distance - frames.accessory.width / 2,
                              y: center.y + dy * distance - frames.accessory.height / 2,
                              width: frames.accessory.width, height: frames.accessory.height)
        )
    }

    func snapOffset(from offset: CGFloat, towardEnd: Bool?, maximum: CGFloat) -> CGFloat? {
        guard progress(at: offset) > 0, progress(at: offset) < 1 else { return nil }
        let target = (towardEnd ?? (progress(at: offset) >= 0.5)) ? end : start
        // Short content cannot reach every endpoint. Keep its actual scroll state.
        guard target >= 0, target <= maximum, abs(target - offset) > 0.5 else { return nil }
        return target
    }
}
