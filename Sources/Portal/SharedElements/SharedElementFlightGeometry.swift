import CoreGraphics

/// The native spring can travel beyond an endpoint before settling. Preserve
/// that movement while keeping arbitrary SwiftUI sizes and styling within the
/// two endpoint appearances; extrapolating those can create negative dimensions.
enum SharedElementFlightGeometry {
    /// Endpoint layout stays constant for an ordinary flight. Only the native
    /// playhead changes; SwiftUI evaluates this path inside its retained animation.
    struct Path: Equatable {
        let start: CGRect
        let end: CGRect
        var sheetTravel: CGFloat? = nil

        func frame(at progress: Double) -> CGRect {
            if let sheetTravel, progress.isFinite, progress < 0 {
                // Above the sheet's resting position, follow the sheet itself.
                return start.offsetBy(dx: 0, dy: CGFloat(progress) * sheetTravel)
            }
            return SharedElementFlightGeometry.frame(from: start, to: end, progress: progress)
        }

        func hasSameLayout(as other: Self) -> Bool {
            let values = [start.minX, start.minY, start.width, start.height,
                          end.minX, end.minY, end.width, end.height]
            let otherValues = [other.start.minX, other.start.minY, other.start.width, other.start.height,
                               other.end.minX, other.end.minY, other.end.width, other.end.height]
            // Ignore floating-point noise from converting presentation layers
            // into window coordinates, without hiding a visible layout change.
            return sheetTravel == other.sheetTravel && zip(values, otherValues).allSatisfy {
                abs($0 - $1) < 1.0 / 1_024
            }
        }
    }

    static func contentProgress(_ progress: Double) -> Double {
        progress.isFinite ? min(1, max(0, progress)) : 0
    }

    static func frame(from start: CGRect, to end: CGRect, progress: Double) -> CGRect {
        let movement = progress.isFinite ? progress : 0
        let content = contentProgress(movement)
        let frame = PresentationGeometry.interpolate(from: start, to: end, progress: content)
        let overshoot = movement - content
        return frame.offsetBy(dx: (end.midX - start.midX) * overshoot,
                              dy: (end.midY - start.midY) * overshoot)
    }
}
