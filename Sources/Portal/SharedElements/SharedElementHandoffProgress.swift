/// Keeps one source-to-destination morph alive when UIKit replaces an unfinished
/// push with a pop. Cancelling that pop must settle at the full destination,
/// rather than at the fraction where the push was interrupted.
struct SharedElementHandoffProgress {
    private var startProgress = 0.0
    private var endProgress = 1.0
    private var startValue: Double
    private var endValue = 0.0
    private var isCancelling = false

    init(interruptedValue: Double) { startValue = interruptedValue }

    func value(at progress: Double) -> Double {
        guard progress.isFinite else { return startValue }
        let distance = endProgress - startProgress
        guard abs(distance) > 0.000001 else { return endValue }
        let fraction = (progress - startProgress) / distance
        return startValue + (endValue - startValue) * fraction
    }

    mutating func cancel(at progress: Double) {
        guard !isCancelling, progress.isFinite else { return }
        startValue = value(at: progress)
        startProgress = progress
        endProgress = 0
        endValue = 1
        isCancelling = true
    }
}
