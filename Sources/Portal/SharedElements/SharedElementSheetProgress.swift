import CoreGraphics

/// Measures dismissal against the sheet's full travel to the bottom of its
/// window. Rubber-banding changes the sheet's height by a few points; that height
/// change is not an animation from the shared element's destination to its source.
struct SharedElementSheetProgress {
    // UIKit can settle a floating sheet inside or beyond the window edge. Map the
    // remaining travel from rest or the last drag, preserving spring overshoot.
    struct Release {
        private var lastDrag: Sample?
        private var endDisplacement: CGFloat?

        mutating func adjust(_ sample: Sample, interactive: Bool, modelDisplacement: CGFloat) -> Sample {
            if interactive {
                lastDrag = sample
                endDisplacement = nil
                return sample
            }
            // Taps and programmatic dismissals never supply a drag sample.
            let startProgress = lastDrag?.progress ?? 0
            let startDisplacement = lastDrag?.displacement ?? 0
            guard startProgress < 1 else { return sample }
            // An inset sheet can stop at its resting bottom (670 on a
            // 678-point Duo). Ignore intermediate model positions until
            // the sheet has cleared its resting bounds or the window.
            if endDisplacement == nil, modelDisplacement.isFinite,
               modelDisplacement >= min(sample.travel, sample.restingHeight) - 0.001,
               modelDisplacement > startDisplacement + 1 {
                endDisplacement = modelDisplacement
            }
            guard let endDisplacement else { return sample }
            let fraction = (sample.displacement - startDisplacement) / (endDisplacement - startDisplacement)
            return Sample(progress: startProgress + (1 - startProgress) * fraction,
                          displacement: sample.displacement, travel: sample.travel, restingHeight: sample.restingHeight)
        }
    }

    struct Sample {
        let progress: Double
        let displacement: CGFloat
        let travel: CGFloat
        let restingHeight: CGFloat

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
        return Sample(progress: Double(displacement / travel), displacement: displacement, travel: travel,
                      restingHeight: restingFrame.height)
    }
}
