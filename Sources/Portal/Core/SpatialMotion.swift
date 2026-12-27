import Foundation

/// Window-relative point distances. The caller chooses a peak that fits the scene.
enum SpatialMotion {
    static func elevation(_ points: CGFloat, presented: Bool, reduceMotion: Bool) -> CGFloat {
        presented && !reduceMotion && points.isFinite ? max(0, points) : 0
    }

    static func arc(_ peak: CGFloat, progress: CGFloat, reduceMotion: Bool) -> CGFloat {
        guard progress > 0, progress < 1 else { return 0 }
        let height = elevation(peak, presented: true, reduceMotion: reduceMotion)
        return height * (4 * progress * (1 - progress))
    }
}
