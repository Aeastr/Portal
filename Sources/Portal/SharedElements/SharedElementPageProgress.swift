import CoreGraphics

/// Tracks a navigation page in window coordinates, including transforms applied
/// by wrappers that UIKit inserts after the transition's appearance callbacks.
struct SharedElementPageProgress {
    let startFrame: CGRect
    private(set) var endFrame: CGRect?

    mutating func sample(modelFrame: CGRect, visibleFrame: CGRect,
                         isInteractive: Bool, percentComplete: Double) -> Double? {
        guard PresentationGeometry.isUsable(startFrame), PresentationGeometry.isUsable(modelFrame),
              PresentationGeometry.isUsable(visibleFrame) else { return nil }
        if endFrame == nil {
            let end: CGRect
            if isInteractive {
                // During a drag the model follows the interaction controller;
                // its presentation follows UIKit's smoothing spring. Recover the
                // full travel once, then measure what is actually onscreen.
                guard percentComplete.isFinite, percentComplete > 0.000001 else { return nil }
                end = PresentationGeometry.interpolate(from: startFrame, to: modelFrame,
                                                        progress: 1 / percentComplete)
            } else {
                end = modelFrame
            }
            guard PresentationGeometry.isUsable(end),
                  PresentationGeometry.progress(from: vector(startFrame), to: vector(end), current: vector(startFrame)) != nil
            else { return nil }
            endFrame = end
        }
        guard let endFrame else { return nil }
        return PresentationGeometry.progress(from: vector(startFrame), to: vector(endFrame), current: vector(visibleFrame))
    }

    private func vector(_ frame: CGRect) -> [Double] {
        [frame.midX, frame.midY, frame.width, frame.height].map(Double.init)
    }
}
