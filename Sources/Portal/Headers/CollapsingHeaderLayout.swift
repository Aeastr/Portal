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

    /// The navigation bar first asks for a preferred size, then fits the slot
    /// between its buttons. Keep the title and subtitle centered as a unit.
    struct Compact {
        let horizontal: Bool
        let accessory: CGSize
        let subtitle: CGSize
        let gap: CGFloat
        let preferredWidth: CGFloat

        init(title: CGSize, subtitle: CGSize, accessory: CGSize, horizontal: Bool, height: CGFloat, imageLimit: CGFloat) {
            self.horizontal = horizontal
            let hasImage = accessory.width > 0 && accessory.height > 0
            let both = hasImage && title.height > 0
            gap = both ? (horizontal ? 8 : 2) : 0
            // Keep the title legible at large text sizes and leave room for a stacked accessory.
            let reserved = both && !horizontal ? gap + 1 : 0
            self.subtitle = title.height + subtitle.height + reserved <= height ? subtitle : .zero
            let remaining = height - title.height - self.subtitle.height - gap
            let limit = both && !horizontal ? max(1, remaining) : min(height, imageLimit)
            let scale = hasImage ? limit / max(accessory.width, accessory.height) : 0
            self.accessory = CGSize(width: accessory.width * scale, height: accessory.height * scale)
            let textWidth = max(title.width, self.subtitle.width)
            preferredWidth = horizontal ? textWidth + self.accessory.width + gap : max(textWidth, self.accessory.width)
        }

        func titleSpace(in slot: CGSize) -> CGSize {
            CGSize(width: max(1, slot.width - (horizontal ? accessory.width + gap : 0)),
                   height: max(1, slot.height - subtitle.height - (horizontal ? 0 : accessory.height + gap)))
        }

        func frames(in slot: CGSize, title: CGSize, rightToLeft: Bool) -> Frames {
            let blockWidth = max(title.width, min(titleSpace(in: slot).width, subtitle.width))
            let blockHeight = title.height + subtitle.height
            let direction: CGFloat = rightToLeft ? -1 : 1
            let center = CGPoint(x: slot.width / 2, y: slot.height / 2)
            let titleX = center.x + (horizontal ? direction * (accessory.width + gap) / 2 : 0)
            let titleY = center.y + (horizontal ? 0 : (accessory.height + gap) / 2)
            let imageX = center.x - (horizontal ? direction * (blockWidth + gap) / 2 : 0)
            let imageY = center.y - (horizontal ? 0 : (blockHeight + gap) / 2)
            return Frames(title: CGRect(x: titleX - title.width / 2, y: titleY - blockHeight / 2,
                                        width: title.width, height: title.height),
                          accessory: CGRect(x: imageX - accessory.width / 2, y: imageY - accessory.height / 2,
                                            width: accessory.width, height: accessory.height))
        }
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
