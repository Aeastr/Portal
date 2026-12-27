import AppKit

// 0 = status item, 1 = compact, 2 = conversation.
// Keep the release velocity when a pull turns into a spring.
struct Motion {
    // Below a tenth of a Retina pixel even on the longest return.
    static let returnTolerance = 0.0002
    var value = 0.0
    var target = 0.0
    var velocity = 0.0
    var tracking = false
    var settled: Bool { !tracking && value == target && velocity == 0 }

    mutating func animate(to end: Double) {
        tracking = false
        target = end
        // A fast flick landing on a stop should not cross into the next gesture.
        let limit = abs(end - value) * 20
        velocity = max(-limit, min(limit, velocity))
    }

    mutating func tick(_ dt: Double, rate: Double? = nil) {
        guard !tracking, !settled else { return }
        let rate = rate ?? (target == 0 ? 21.0 : 22.0)
        let distance = value - target
        let slope = velocity + rate * distance
        let decay = exp(-rate * dt)
        value = target + (distance + slope * dt) * decay
        velocity = (velocity - rate * slope * dt) * decay
        if abs(value - target) < (target == 0 ? Self.returnTolerance : 0.001) && abs(velocity) < 0.03 {
            value = target
            velocity = 0
        }
    }

    mutating func pull(_ delta: Double, travel: Double, dt: Double) {
        let previous = value
        let points = value < 1 ? (value - 1) * 180 : (value - 1) * travel
        let next = points + delta
        value = min(2, max(0, 1 + next / (next < 0 ? 180 : travel)))
        if !tracking { velocity = 0 }
        velocity = 0.6 * velocity + 0.4 * (value - previous) / max(dt, 1.0/120)
        tracking = true
    }

    mutating func release() {
        let projected = value + min(0.45, max(-0.45, velocity * 0.14))
        animate(to: min(2, max(0, projected.rounded())))
    }
}

// A single portrait travels through the button. Only the chevron stays in it.
struct Handoff {
    var flight = Motion()
    init(flight: Motion = Motion()) { self.flight = flight }
    var lift: Double { min(1, max(0, flight.value)) }
    // During a tap dismissal the icon shrinks ahead of its upward travel.
    // Keep the size continuous when a drag or an interrupted return takes over.
    var size: Double {
        let scale = fromRest && elapsed != nil ? lift * lift : lift
        return 17 + 20 * scale
    }
    var atSource: Bool { lift == 0 }
    private(set) var elapsed: Double?
    private var initialChevron = 0.0
    private var fromRest = false

    // The glyph fades separately from the selection behind it.
    var chevron: Double {
        if let elapsed { return initialChevron * (1 - smooth(elapsed / 0.125)) }
        return smooth((lift - 0.66) / 0.30)
    }

    // A reversed return can start with the two surfaces at different positions.
    // Carry only that difference forward, easing it away over the remaining lift.
    private var reversalOffset = 0.0
    mutating func animate(to target: Double, panelValue: Double) {
        reversalOffset = 0
        if target > 0, elapsed != nil, panelValue < 1 {
            reversalOffset = (lift - panelValue) / (1 - panelValue)
        }
        if target == 0 && elapsed == nil {
            initialChevron = chevron
            fromRest = flight.settled && lift == 1
            elapsed = 0
        } else if target != 0 {
            elapsed = nil
        }
        flight.animate(to: target)
    }

    mutating func tick(_ dt: Double, panel: Motion, syncReturn: Bool = false) {
        if let time = elapsed { elapsed = time + dt }
        // The large timer dial must clear the preset row throughout dismissal.
        // The chevron still uses its own time curve.
        guard let t = elapsed, !syncReturn else {
            let progress = min(1, max(0, panel.value))
            flight.value = progress + reversalOffset * (1 - progress)
            flight.velocity = progress < 1 ? panel.velocity * (1 - reversalOffset) : 0
            return
        }
        if fromRest {
            // Third-order response: a gentle departure, then a faster middle
            // and a long approach. Interactive releases retain finger velocity.
            let x = 24 * t
            flight.value = (1 + x + x * x / 2) * exp(-x)
            flight.velocity = -12 * x * x * exp(-x)
            if flight.value < Motion.returnTolerance { flight = Motion() }
        } else {
            flight.tick(dt, rate: 16)
        }
    }
    var fill: Double {
        // The returning icon becomes an outline while still below the menu bar.
        smooth((lift + flight.velocity * 0.024 - 0.17) / 0.32)
    }

    private func smooth(_ amount: Double) -> Double {
        let t = min(1, max(0, amount))
        return t * t * (3 - 2 * t)
    }
}
