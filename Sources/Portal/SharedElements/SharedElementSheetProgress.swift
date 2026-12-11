import CoreGraphics

/// Measures dismissal against the sheet's full travel to the bottom of its
/// window. Rubber-banding changes the sheet's height by a few points; that height
/// change is not an animation from the shared element's destination to its source.
struct SharedElementSheetProgress {
    struct Sample {
        let progress: Double
        let displacement: CGFloat
        let travel: CGFloat

        func elementPath(visibleDestination: CGRect, source: CGRect) -> SharedElementFlightGeometry.Path {
            // Keep sheet movement in the playhead, so a drag/release does not
            // replace the SwiftUI root just to advance the element's position.
            SharedElementFlightGeometry.Path(
                start: visibleDestination.offsetBy(dx: 0, dy: -displacement),
                end: source, sheetTravel: travel)
        }

        func elementFrame(visibleDestination: CGRect, source: CGRect) -> CGRect {
            elementPath(visibleDestination: visibleDestination, source: source).frame(at: progress)
        }
    }

    let restingFrame: CGRect
    let containerFrame: CGRect

    func sample(visibleFrame: CGRect) -> Sample? {
        guard PresentationGeometry.isUsable(restingFrame), PresentationGeometry.isUsable(containerFrame),
              PresentationGeometry.isUsable(visibleFrame) else { return nil }
        let travel = containerFrame.maxY - restingFrame.minY
        guard travel > 1 else { return nil }
        let displacement = visibleFrame.minY - restingFrame.minY
        return Sample(progress: Double(displacement / travel), displacement: displacement, travel: travel)
    }
}
