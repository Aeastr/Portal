import Foundation

/// Drawing and selection use one sample of the expansion, including spring overshoot.
struct ExampleDateWheelGeometry {
    let size: CGSize
    let scale: CGFloat
    let selectionCenter: CGPoint
    let selectionDiameter: CGFloat

    /// `selectionOffset` is the final displacement from the expanded control's
    /// centre, measured in the unscaled host's coordinate space.
    init(vertical: Bool, progress: CGFloat, selectionOffset: CGFloat = 0, expandedSize: CGSize? = nil) {
        let target = expandedSize.map { CGSize(width: $0.width / 1.05, height: $0.height / 1.05) }
            ?? CGSize(width: vertical ? 70 : 318, height: vertical ? 318 : 70)
        size = CGSize(width: 48 + (target.width - 48) * progress,
                      height: 48 + (target.height - 48) * progress)
        scale = 1 + 0.05 * progress
        let length = vertical ? size.height : size.width
        let thickness = vertical ? size.width : size.height
        selectionDiameter = max(1, min(44, thickness - 8))
        let inset = min(length / 2, selectionDiameter / 2 + 4)
        // The source offset is measured outside the scaled surface. Convert it
        // into this sample's local coordinates so scaling doesn't move it again.
        let coordinate = length / 2 + selectionOffset * progress / scale
        let focus = min(max(coordinate, inset), max(inset, length - inset))
        selectionCenter = CGPoint(x: vertical ? size.width / 2 : focus,
                                  y: vertical ? focus : size.height / 2)
    }

    static func measuredSize(expanded: Bool, vertical: Bool) -> CGSize {
        let geometry = Self(vertical: vertical, progress: expanded ? 1 : 0)
        return CGSize(width: geometry.size.width * geometry.scale,
                      height: geometry.size.height * geometry.scale)
    }
}
