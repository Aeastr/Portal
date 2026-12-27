import Foundation
import CoreGraphics

/// Geometry shared by lifts and element transitions. Coordinates belong to one window.
enum PresentationGeometry {
    static func isUsable(_ rect: CGRect) -> Bool {
        !rect.isNull && !rect.isInfinite && rect.size.width > 0 && rect.size.height > 0 &&
        [rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite)
    }

    static func alignedFrame(size: CGSize, source: CGRect, anchor: CGPoint) -> CGRect {
        CGRect(
            x: source.minX + (source.width - size.width) * anchor.x,
            y: source.minY + (source.height - size.height) * anchor.y,
            width: size.width,
            height: size.height
        )
    }

    /// Adjusts position without scaling or shrinking the content.
    static func fitting(_ rect: CGRect, inside limits: CGRect) -> CGRect {
        guard isUsable(limits) else { return rect }
        var result = rect
        result.origin.x = rect.width <= limits.width
            ? min(max(rect.minX, limits.minX), limits.maxX - rect.width)
            : limits.midX - rect.width / 2
        result.origin.y = rect.height <= limits.height
            ? min(max(rect.minY, limits.minY), limits.maxY - rect.height)
            : limits.midY - rect.height / 2
        return result
    }

    static func interpolate(from: CGRect, to: CGRect, progress: CGFloat) -> CGRect {
        CGRect(
            x: from.minX + (to.minX - from.minX) * progress,
            y: from.minY + (to.minY - from.minY) * progress,
            width: from.width + (to.width - from.width) * progress,
            height: from.height + (to.height - from.height) * progress
        )
    }

    /// Recover the playhead from a native presentation value, preserving springs
    /// and interactive reversal rather than estimating progress from elapsed time.
    static func progress(from start: [Double], to end: [Double], current: [Double]) -> Double? {
        guard start.count == end.count, start.count == current.count, !start.isEmpty else { return nil }
        var distance = 0.0
        var projection = 0.0
        for index in start.indices {
            let delta = end[index] - start[index]
            distance += delta * delta
            projection += (current[index] - start[index]) * delta
        }
        guard distance > 0.000001 else { return nil }
        let value = projection / distance
        return value.isFinite ? value : nil
    }
}

/// A completion from an interrupted animation must never tear down a newer presentation.
struct PresentationLifetime {
    enum Phase: Equatable { case inline, presenting, presented, returning }
    private(set) var phase: Phase = .inline
    private(set) var generation = 0

    var occupiesPresentationLayer: Bool { phase != .inline }

    @discardableResult
    mutating func setPresented(_ presented: Bool) -> Int {
        generation += 1
        phase = presented ? .presenting : .returning
        return generation
    }

    @discardableResult
    mutating func complete(generation: Int) -> Bool {
        guard self.generation == generation else { return false }
        switch phase {
        case .presenting: phase = .presented
        case .returning: phase = .inline
        case .inline, .presented: return false
        }
        return true
    }

    mutating func reset() {
        generation += 1
        phase = .inline
    }
}
