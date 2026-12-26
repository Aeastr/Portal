import CoreGraphics

/// Tracks a navigation page in window coordinates, including transforms applied
/// by wrappers that UIKit inserts after the transition's appearance callbacks.
struct SharedElementPageProgress {
    let startFrame: CGRect
    private(set) var endFrame: CGRect?
    /// The first interactive sample, until a later one shows what its model meant.
    private var unconfirmed: (model: CGRect, percentComplete: Double, visibleDistance: Double)?

    init(startFrame: CGRect) { self.startFrame = startFrame }

    mutating func sample(modelFrame: CGRect, visibleFrame: CGRect,
                         isInteractive: Bool, percentComplete: Double) -> Double? {
        guard PresentationGeometry.isUsable(startFrame), PresentationGeometry.isUsable(modelFrame),
              PresentationGeometry.isUsable(visibleFrame) else { return nil }
        if endFrame == nil {
            let end: CGRect
            if isInteractive {
                // During a drag the model can follow the interaction controller
                // while its presentation follows UIKit's smoothing spring. Recover
                // the full travel once, then measure what is actually onscreen.
                guard percentComplete.isFinite, percentComplete > 0.000001 else { return nil }
                let estimate = PresentationGeometry.interpolate(from: startFrame, to: modelFrame,
                                                                progress: 1 / percentComplete)
                // Extrapolating an already-final shrink can invert the bounds.
                // In that case the measured model is the only usable endpoint.
                if estimate.size.width > 0, estimate.size.height > 0 {
                    end = estimate
                    unconfirmed = (modelFrame, percentComplete, distance(startFrame, visibleFrame))
                } else {
                    end = modelFrame
                }
            } else {
                end = modelFrame
            }
            guard PresentationGeometry.isUsable(end),
                  PresentationGeometry.progress(from: vector(startFrame), to: vector(end), current: vector(startFrame)) != nil
            else { return nil }
            endFrame = end
        } else if let first = unconfirmed {
            // A scrubbed animation (iOS 18's back swipe, or any animator driven by
            // UIPercentDrivenInteractiveTransition) sets the model to its final
            // value straight away. If the gesture advances and the model does not,
            // the model is already the full travel.
            let travel = distance(startFrame, first.model)
            let expected = travel * abs(percentComplete / first.percentComplete - 1)
            if distance(first.model, modelFrame) > 0.5 {
                // It follows the finger, even if a release suggested otherwise.
                endFrame = PresentationGeometry.interpolate(from: startFrame, to: first.model,
                                                            progress: 1 / first.percentComplete)
                unconfirmed = nil
            } else if !isInteractive {
                // A page already farther along than a scrub of this model
                // would allow was following the finger. Keep its full travel
                // even if the model lags the release by a frame.
                if first.visibleDistance <= travel * first.percentComplete + 0.5 {
                    endFrame = first.model
                }
            } else if expected > 1 {
                endFrame = first.model
                unconfirmed = nil
            }
        }
        guard let endFrame else { return nil }
        return PresentationGeometry.progress(from: vector(startFrame), to: vector(endFrame), current: vector(visibleFrame))
    }

    private func distance(_ first: CGRect, _ second: CGRect) -> Double {
        zip(vector(first), vector(second)).reduce(0) { $0 + ($1.1 - $1.0) * ($1.1 - $1.0) }.squareRoot()
    }

    private func vector(_ frame: CGRect) -> [Double] {
        [frame.midX, frame.midY, frame.width, frame.height].map(Double.init)
    }
}
