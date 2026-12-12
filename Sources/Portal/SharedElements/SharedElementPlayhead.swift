/// Combines native measurements into progress for the whole transition. A sheet
/// can drive its drag directly, then install a separate spring for the remaining
/// distance. That spring's zero means "finger released", not "transition began".
struct SharedElementPlayhead {
    enum Source: String { case page, sheet, layer, probe, coordinator, held }

    struct Range: Equatable {
        let start: Double
        let end: Double
        static let full = Range(start: 0, end: 1)
        func value(at fraction: Double) -> Double { start + (end - start) * fraction }
    }

    private(set) var value = 0.0
    private(set) var source = Source.held
    private(set) var layerRange = Range.full
    private var settlingRange: Range?

    mutating func interactionChanged(isInteractive: Bool, cancelled: Bool, percentComplete: Double) {
        if isInteractive {
            settlingRange = nil
        } else {
            settlingRange = Range(start: percentComplete.isFinite ? percentComplete : value,
                                  end: cancelled ? 0 : 1)
        }
    }

    mutating func selectLayer(startsAtTransitionOrigin: Bool) {
        // An animation that was already tracking the entire transition keeps its
        // original range, including if it is first discovered after finger release.
        layerRange = startsAtTransitionOrigin ? .full : (settlingRange ?? .full)
    }

    mutating func sample(page: Double? = nil, sheet: Double? = nil, layer: Double?, probe: Double?, interactive: Double?,
                         openingSheet: Bool = false) {
        if let page, page.isFinite {
            // Reaching 1 is not completion: UIKit's spring can overshoot and
            // settle back. Appearance limits are applied separately by the flight.
            value = page
            source = .page
        } else if let sheet, sheet.isFinite {
            value = sheet
            source = .sheet
        } else if openingSheet, let probe, probe.isFinite {
            // A floating sheet can change its inset after the layer animation
            // is captured. Its original position range then ends short of 1.
            value = probe
            source = .probe
        } else if let layer, layer.isFinite {
            value = layerRange.value(at: layer)
            source = .layer
        } else if let probe, probe.isFinite {
            // Presentation values remain valid when UIKit's animator doesn't
            // expose CAAnimation keys. Their presence is not a prerequisite.
            value = probe
            source = .probe
        } else if let interactive, interactive.isFinite {
            value = interactive
            source = .coordinator
        } else {
            source = .held
        }
    }

    mutating func finish(cancelled: Bool) { value = cancelled ? 0 : 1 }
}
