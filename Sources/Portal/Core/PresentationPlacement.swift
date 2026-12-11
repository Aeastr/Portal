import Foundation
import CoreGraphics

struct PresentationInsets: Equatable, Sendable {
    var top: CGFloat = 0
    var left: CGFloat = 0
    var bottom: CGFloat = 0
    var right: CGFloat = 0

    func inset(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX + left, y: rect.minY + top,
               width: rect.width - left - right, height: rect.height - top - bottom)
    }

    func outset(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - left, y: rect.minY - top,
               width: rect.width + left + right, height: rect.height + top + bottom)
    }
}

/// Fits visible content around individual obstacles without treating a corner
/// obstruction as an unavailable strip across the whole window.
enum PresentationPlacement {
    enum MovementAxis: Equatable { case horizontal, vertical }

    static func fitting(_ frame: CGRect, inside bounds: CGRect, obstacles: [CGRect],
                        preferredMovementAxis: MovementAxis? = nil) -> CGRect {
        guard PresentationGeometry.isUsable(frame), PresentationGeometry.isUsable(bounds) else { return frame }
        let visible = frame
        let blocked = obstacles.filter(PresentationGeometry.isUsable).filter { $0.intersects(bounds) }
        let initial = PresentationGeometry.fitting(visible, inside: bounds)
        var xs = [initial.minX]
        var ys = [initial.minY]
        if visible.width <= bounds.width {
            xs += [bounds.minX, bounds.maxX - visible.width]
            xs += blocked.flatMap { [$0.minX - visible.width, $0.maxX] }
                .filter { $0 >= bounds.minX && $0 + visible.width <= bounds.maxX }
        }
        if visible.height <= bounds.height {
            ys += [bounds.minY, bounds.maxY - visible.height]
            ys += blocked.flatMap { [$0.minY - visible.height, $0.maxY] }
                .filter { $0 >= bounds.minY && $0 + visible.height <= bounds.maxY }
        }
        var best = initial
        var bestOverlap = CGFloat.infinity
        var bestAxisPenalty = Int.max
        var bestDistance = CGFloat.infinity
        for x in xs {
            for y in ys {
                let candidate = CGRect(origin: CGPoint(x: x, y: y), size: visible.size)
                let overlap = blocked.reduce(CGFloat.zero) { area, obstacle in
                    let intersection = candidate.intersection(obstacle)
                    return area + (intersection.isNull ? 0 : intersection.width * intersection.height)
                }
                let dx = x - visible.minX
                let dy = y - visible.minY
                let distance = dx * dx + dy * dy
                // Prefer a clear position on the source's axis over a shorter
                // sideways move. If that axis has no clear fit, use the nearest
                // clear alternative. Overlap always takes precedence.
                let axisPenalty: Int
                switch preferredMovementAxis {
                case .vertical: axisPenalty = overlap == 0 && abs(x - initial.minX) > 0.5 ? 1 : 0
                case .horizontal: axisPenalty = overlap == 0 && abs(y - initial.minY) > 0.5 ? 1 : 0
                case nil: axisPenalty = 0
                }
                if overlap < bestOverlap || (overlap == bestOverlap &&
                    (axisPenalty < bestAxisPenalty || (axisPenalty == bestAxisPenalty && distance < bestDistance))) {
                    best = candidate
                    bestOverlap = overlap
                    bestAxisPenalty = axisPenalty
                    bestDistance = distance
                }
            }
        }
        return best
    }

    /// Keep a lift on its source's side of a display division.
    static func pane(containing source: CGRect, inside bounds: CGRect, divisions: [CGRect]) -> CGRect {
        var result = bounds
        for division in divisions where PresentationGeometry.isUsable(division) && division.intersects(result) {
            let proposed: CGRect
            if division.height > division.width && division.height >= result.height / 2 {
                if source.midX < division.midX {
                    proposed = CGRect(x: result.minX, y: result.minY,
                                      width: division.minX - result.minX, height: result.height)
                } else {
                    proposed = CGRect(x: division.maxX, y: result.minY,
                                      width: result.maxX - division.maxX, height: result.height)
                }
            } else if division.width > division.height && division.width >= result.width / 2 {
                if source.midY < division.midY {
                    proposed = CGRect(x: result.minX, y: result.minY,
                                      width: result.width, height: division.minY - result.minY)
                } else {
                    proposed = CGRect(x: result.minX, y: division.maxY,
                                      width: result.width, height: result.maxY - division.maxY)
                }
            } else { continue }
            if PresentationGeometry.isUsable(proposed) { result = result.intersection(proposed) }
        }
        return result
    }
}

/// A destination uses the control's final layout size, never intermediate animation samples.
struct PresentationPlacementPlan {
    struct Context: Equatable {
        var source: CGRect
        var bounds: CGRect
        var obstacles: [CGRect]
        var anchor = CGPoint(x: 0.5, y: 0.5)
        var offset = CGSize.zero
        var centered = false
        var preferredMovementAxis: PresentationPlacement.MovementAxis?

        func equivalent(to other: Self) -> Bool {
            func close(_ first: CGRect, _ second: CGRect) -> Bool {
                abs(first.minX - second.minX) <= 0.5 && abs(first.minY - second.minY) <= 0.5 &&
                abs(first.width - second.width) <= 0.5 && abs(first.height - second.height) <= 0.5
            }
            return anchor == other.anchor && offset == other.offset && centered == other.centered &&
                preferredMovementAxis == other.preferredMovementAxis &&
                close(source, other.source) && close(bounds, other.bounds) &&
                obstacles.count == other.obstacles.count && zip(obstacles, other.obstacles).allSatisfy { close($0.0, $0.1) }
        }
    }

    let contentSize: CGSize
    private(set) var frame: CGRect
    private var context: Context

    init(contentSize: CGSize, context: Context) {
        self.contentSize = contentSize
        self.context = context
        frame = Self.resolve(contentSize: contentSize, context: context)
    }

    mutating func updateEnvironment(_ context: Context) {
        guard !self.context.equivalent(to: context) else { return }
        self.context = context
        frame = Self.resolve(contentSize: contentSize, context: context)
    }

    private static func resolve(contentSize: CGSize, context: Context) -> CGRect {
        let proposed = PresentationGeometry.alignedFrame(size: contentSize,
                                                         source: context.centered ? context.bounds : context.source,
                                                         anchor: context.centered ? CGPoint(x: 0.5, y: 0.5) : context.anchor)
            .offsetBy(dx: context.offset.width, dy: context.offset.height)
        return PresentationPlacement.fitting(proposed, inside: context.bounds, obstacles: context.obstacles,
                                             preferredMovementAxis: context.preferredMovementAxis)
    }
}
