#if canImport(UIKit)
import UIKit

/// Captured at willAppear/willDisappear, before endpoint layout is ready. Every
/// matched pair in the navigation transaction shares this native playhead.
@available(iOS 16.0, *)
@MainActor
final class SharedElementTransition {
    struct Settlement {
        let progress: Double
        let cancelled: Bool
    }

    // A flight can wait for a pop after UIKit has finished the push. Only
    // these snapshots are valid for that handoff.
    let presentationStyle: UIModalPresentationStyle
    let coordinatorIdentifier: String
    private(set) var activeCoordinator: (any UIViewControllerTransitionCoordinator)?
    private let probe = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    private let displayLink = PresentationDisplayLink()
    private var motion: LayerMotion?
    private var pageMotion: PageMotion?
    private var followsPage = false
    private var sheetMotion: SheetMotion?
    private var tracksSheetDismissal = false
    private(set) var followsSheet = false
    private(set) var sheetSample: SharedElementSheetProgress.Sample?
    private var playhead = SharedElementPlayhead()
    private var probeHasRun = false
    private var observedInteraction = false
    private var baseline: [ObjectIdentifier: [String: [Double]]] = [:]
    private var completions: [(Bool) -> Void] = []
    private var sampleObservers: [UUID: () -> Void] = [:]
    private var lastDiagnosticSample = 0.0
    var progress: Double { playhead.value }
    private(set) var result: Bool?
    private(set) var completionProgress: Double?
    private(set) var settlement: Settlement?

    init(coordinator: any UIViewControllerTransitionCoordinator) {
        activeCoordinator = coordinator
        presentationStyle = coordinator.presentationStyle
        coordinatorIdentifier = PortalDiagnosticsRecorder.identifier(coordinator as AnyObject)
        observedInteraction = coordinator.initiallyInteractive || coordinator.isInteractive
        if presentationStyle == .none,
           let view = coordinator.view(forKey: .from), let window = view.window {
            let startFrame = view.convert(view.bounds, to: window)
            if PresentationGeometry.isUsable(startFrame) {
                pageMotion = PageMotion(view: view, window: window,
                                        progress: SharedElementPageProgress(startFrame: startFrame))
            }
        } else if [.pageSheet, .formSheet].contains(presentationStyle),
                  let view = coordinator.view(forKey: .from), let window = view.window {
            // On dismissal, UIKit exposes the sheet itself as the departing
            // view. Keep its resting top and full offscreen travel throughout
            // dragging, release, cancellation, and upward rubber-banding.
            sheetMotion = SheetMotion(view: view, window: window,
                                      progress: SharedElementSheetProgress(restingFrame: view.convert(view.bounds, to: window),
                                                                           containerFrame: window.bounds))
        }
        for layer in candidateLayers(in: coordinator) {
            baseline[ObjectIdentifier(layer)] = Dictionary(uniqueKeysWithValues: Self.paths.compactMap { path in
                Self.vector(layer.value(forKeyPath: path)).map { (path, $0) }
            })
        }
    }

    func start() {
        guard let coordinator = activeCoordinator else { return }
        PortalDiagnosticsRecorder.record("transitionStart", [
            "coordinator": coordinatorIdentifier,
            "animated": coordinator.isAnimated, "initiallyInteractive": coordinator.initiallyInteractive,
            "interactive": coordinator.isInteractive, "duration": coordinator.transitionDuration,
            "presentationStyle": presentationStyle.rawValue,
            "from": PortalDiagnosticsRecorder.view(coordinator.view(forKey: .from)),
            "to": PortalDiagnosticsRecorder.view(coordinator.view(forKey: .to)),
            "container": PortalDiagnosticsRecorder.view(coordinator.containerView)])
        guard coordinator.isAnimated else { finish(cancelled: false); return }
        probe.isUserInteractionEnabled = false
        probe.center.x = 0
        coordinator.containerView.addSubview(probe)
        // The probe is inside UIKit's transition container. It is a backup for
        // transitions whose animators do not expose a geometric layer animation.
        let accepted = coordinator.animate(alongsideTransition: { [weak self] _ in
            guard let self, self.result == nil else { return }
            self.probeHasRun = true
            self.probe.center.x = 1_000
        }, completion: { [weak self] context in
            guard let self, self.result == nil else { return }
            self.finish(cancelled: context.isCancelled)
        })
        PortalDiagnosticsRecorder.record("probeRegistered", [
            "coordinator": coordinatorIdentifier, "accepted": accepted])
        guard result == nil else { return }
        coordinator.notifyWhenInteractionChanges { [weak self] context in
            guard let self, self.result == nil else { return }
            self.interactionChanged(context)
            PortalDiagnosticsRecorder.record("interactionChanged", [
                "coordinator": self.coordinatorIdentifier,
                "cancelled": context.isCancelled, "interactive": context.isInteractive,
                "percentComplete": PortalDiagnosticsRecorder.number(Double(context.percentComplete)),
                "progress": PortalDiagnosticsRecorder.number(self.progress),
                "completionVelocity": PortalDiagnosticsRecorder.number(Double(context.completionVelocity)),
                "completionCurve": context.completionCurve.rawValue])
        }
        guard result == nil else { return }
        displayLink.start { [weak self] in self?.sample() }
    }

    func onCompletion(_ completion: @escaping (Bool) -> Void) {
        if let result { completion(result) } else { completions.append(completion) }
    }

    func onSample(id: UUID, _ observer: @escaping () -> Void) {
        sampleObservers[id] = observer
    }

    func removeSampleObserver(id: UUID) {
        sampleObservers[id] = nil
    }

    func trackSheetDismissal() {
        // The flight knows whether this endpoint is returning. A sheet
        // presentation may also expose its presenting controller as `.from`.
        guard presentationStyle == .pageSheet || presentationStyle == .formSheet else { return }
        tracksSheetDismissal = true
    }

    /// The actual page animation takes precedence over the alongside probe.
    /// UIKit can implement its animator with Core Animation rather than UIView.
    func sample() {
        guard let coordinator = activeCoordinator else { return }
        // Also handle a coordinator captured just after the release notification.
        if observedInteraction != coordinator.isInteractive {
            interactionChanged(coordinator)
        }
        let pageProgress = pageMotion?.sample(isInteractive: coordinator.isInteractive,
                                              percentComplete: Double(coordinator.percentComplete))
        if pageProgress != nil { followsPage = true }
        sheetSample = tracksSheetDismissal ? sheetMotion?.sample(interactive: coordinator.isInteractive, cancelled: coordinator.isCancelled) : nil
        if sheetSample != nil { followsSheet = true }
        if motion == nil, !followsPage, !followsSheet {
            motion = findMotion(in: coordinator)
            if let motion {
                let origin = motion.layer.flatMap { baseline[ObjectIdentifier($0)]?[motion.path] }
                let startsAtOrigin = origin.map { start in
                    start.count == motion.start.count && zip(start, motion.start).allSatisfy { abs($0.0 - $0.1) < 0.000001 }
                } ?? false
                playhead.selectLayer(startsAtTransitionOrigin: startsAtOrigin)
                PortalDiagnosticsRecorder.record("motionSelected", [
                    "coordinator": coordinatorIdentifier,
                    "motion": motion.diagnostics,
                    "candidates": candidateLayers(in: coordinator).map { layer in
                        ["id": PortalDiagnosticsRecorder.identifier(layer),
                         "class": String(describing: type(of: layer)),
                         "animations": (layer.animationKeys() ?? []).map { key in
                             ["key": key, "animation": Self.animationDiagnostics(layer.animation(forKey: key))] as [String: Any]
                         }] as [String: Any]
                    }
                ])
            }
        }
        let motionProgress = motion?.sample()
        let probeProgress = probe.layer.presentation().map { Double($0.position.x / 1_000) }
        if followsPage {
            // Keep one clock throughout the flick and its settling spring. If the
            // page is briefly detached, hold rather than switch to the probe.
            playhead.sample(page: pageProgress, layer: nil, probe: nil, interactive: nil)
        } else if followsSheet {
            playhead.sample(sheet: sheetSample?.progress, layer: nil, probe: nil, interactive: nil)
        } else {
            playhead.sample(layer: motionProgress, probe: probeHasRun ? probeProgress : nil,
                            interactive: coordinator.isInteractive ? Double(coordinator.percentComplete) : nil,
                            openingSheet: !tracksSheetDismissal && !coordinator.initiallyInteractive &&
                                [.pageSheet, .formSheet].contains(presentationStyle))
        }
        let now = CACurrentMediaTime()
        if now - lastDiagnosticSample > 0.001 {
            lastDiagnosticSample = now
            PortalDiagnosticsRecorder.record("transitionFrame", [
                "coordinator": coordinatorIdentifier,
                "progress": PortalDiagnosticsRecorder.number(progress), "progressSource": playhead.source.rawValue,
                "layerRange": [playhead.layerRange.start, playhead.layerRange.end].map(PortalDiagnosticsRecorder.number),
                "percentComplete": PortalDiagnosticsRecorder.number(Double(coordinator.percentComplete)),
                "motionProgress": motionProgress.map(PortalDiagnosticsRecorder.number) ?? NSNull(),
                "pageProgress": pageProgress.map(PortalDiagnosticsRecorder.number) ?? NSNull(),
                "pageStartFrame": pageMotion.map { NSCoder.string(for: $0.progress.startFrame) } ?? "nil",
                "pageEndFrame": pageMotion?.progress.endFrame.map { NSCoder.string(for: $0) } ?? "nil",
                "sheetProgress": sheetSample.map { PortalDiagnosticsRecorder.number($0.progress) } ?? NSNull(),
                "sheetDisplacement": sheetSample.map { PortalDiagnosticsRecorder.number(Double($0.displacement)) } ?? NSNull(),
                "sheetRestingFrame": sheetMotion.map { NSCoder.string(for: $0.progress.restingFrame) } ?? "nil",
                "sheetContainerFrame": sheetMotion.map { NSCoder.string(for: $0.progress.containerFrame) } ?? "nil",
                "probeProgress": probeProgress.map(PortalDiagnosticsRecorder.number) ?? NSNull(),
                "probeHasRun": probeHasRun, "probeAnimationKeys": probe.layer.animationKeys() ?? [],
                "interactive": coordinator.isInteractive, "cancelled": coordinator.isCancelled,
                "motion": motion?.diagnostics ?? [:],
                "from": PortalDiagnosticsRecorder.view(coordinator.view(forKey: .from)),
                "to": PortalDiagnosticsRecorder.view(coordinator.view(forKey: .to))])
        }
        // Releasing a gesture only ends its interactive segment. The participating
        // controllers can stop exposing the coordinator while UIKit is still
        // settling the sheet. Its completion callback owns the flight's lifetime.
        // All flights consume this single measurement, rather than starting
        // another display link and sampling UIKit again for each element.
        for observer in Array(sampleObservers.values) { observer() }
    }

    private func interactionChanged(_ context: any UIViewControllerTransitionCoordinatorContext) {
        if context.isInteractive {
            settlement = nil
        } else if observedInteraction {
            settlement = Settlement(progress: progress, cancelled: context.isCancelled)
        }
        observedInteraction = context.isInteractive
        playhead.interactionChanged(isInteractive: context.isInteractive, cancelled: context.isCancelled,
                                    percentComplete: Double(context.percentComplete))
    }

    private func finish(cancelled: Bool) {
        guard result == nil else { return }
        completionProgress = progress
        result = cancelled
        activeCoordinator = nil
        PortalDiagnosticsRecorder.record("transitionFinish", [
            "coordinator": coordinatorIdentifier,
            "cancelled": cancelled, "progress": PortalDiagnosticsRecorder.number(progress)])
        playhead.finish(cancelled: cancelled)
        displayLink.stop()
        sampleObservers.removeAll()
        probe.removeFromSuperview()
        motion = nil
        let callbacks = completions
        completions.removeAll()
        for callback in callbacks { callback(cancelled) }
    }

    private func candidateLayers(in coordinator: any UIViewControllerTransitionCoordinator) -> [CALayer] {
        var result: [CALayer] = []
        var seen: Set<ObjectIdentifier> = []
        for key in [UITransitionContextViewKey.to, .from] {
            var layer = coordinator.view(forKey: key)?.layer
            while let current = layer {
                if seen.insert(ObjectIdentifier(current)).inserted { result.append(current) }
                if current === coordinator.containerView.layer { break }
                layer = current.superlayer
            }
        }
        return result
    }

    private func findMotion(in coordinator: any UIViewControllerTransitionCoordinator) -> LayerMotion? {
        var best: LayerMotion?
        for layer in candidateLayers(in: coordinator) {
            for key in layer.animationKeys() ?? [] {
                guard let animation = layer.animation(forKey: key) else { continue }
                for property in Self.propertyAnimations(in: animation) {
                    guard let path = property.keyPath, Self.paths.contains(path) else { continue }
                    let model = layer.value(forKeyPath: path)
                    let from: Any?
                    let to: Any?
                    if let basic = property as? CABasicAnimation {
                        from = basic.fromValue
                        to = basic.toValue
                    } else if let keyframes = property as? CAKeyframeAnimation {
                        from = keyframes.values?.first
                        to = keyframes.values?.last
                    } else { continue }
                    guard let start = Self.vector(from, adding: property.isAdditive ? model : nil)
                            ?? baseline[ObjectIdentifier(layer)]?[path],
                          let end = Self.vector(to, adding: property.isAdditive ? model : nil) ?? Self.vector(model),
                          start.count == end.count else { continue }
                    let candidate = LayerMotion(layer: layer, path: path, start: start, end: end)
                    if candidate.distance > 0.000001 && candidate.distance > (best?.distance ?? 0) {
                        best = candidate
                    }
                }
            }
            // Some system animators expose presentation values without exposing
            // a CABasicAnimation. Compare the captured start to the model's end.
            if best == nil, !coordinator.isInteractive, !tracksSheetDismissal, layer.presentation() != nil {
                for path in Self.paths {
                    guard let start = baseline[ObjectIdentifier(layer)]?[path],
                          let end = Self.vector(layer.value(forKeyPath: path)), start.count == end.count else { continue }
                    let candidate = LayerMotion(layer: layer, path: path, start: start, end: end)
                    if candidate.distance > 0.000001 && candidate.distance > (best?.distance ?? 0) { best = candidate }
                }
            }
        }
        return best
    }

    private static let paths: Set<String> = [
        "position", "position.x", "position.y", "bounds", "bounds.origin", "bounds.size",
        "bounds.origin.x", "bounds.origin.y", "bounds.size.width", "bounds.size.height", "sublayerTransform",
        "transform", "transform.translation", "transform.translation.x", "transform.translation.y",
        "transform.scale", "transform.scale.x", "transform.scale.y"
    ]

    private static func propertyAnimations(in animation: CAAnimation) -> [CAPropertyAnimation] {
        if let property = animation as? CAPropertyAnimation { return [property] }
        if let group = animation as? CAAnimationGroup { return (group.animations ?? []).flatMap(propertyAnimations) }
        return []
    }

    private static func animationDiagnostics(_ animation: CAAnimation?) -> [String: Any] {
        guard let animation else { return [:] }
        var result: [String: Any] = ["class": String(describing: type(of: animation)),
                                     "duration": PortalDiagnosticsRecorder.number(animation.duration),
                                     "beginTime": PortalDiagnosticsRecorder.number(animation.beginTime),
                                     "timeOffset": PortalDiagnosticsRecorder.number(animation.timeOffset),
                                     "speed": PortalDiagnosticsRecorder.number(Double(animation.speed))]
        if let property = animation as? CAPropertyAnimation {
            result["path"] = property.keyPath
            result["additive"] = property.isAdditive
        }
        if let basic = animation as? CABasicAnimation {
            result["from"] = vector(basic.fromValue)?.map(PortalDiagnosticsRecorder.number) ?? []
            result["to"] = vector(basic.toValue)?.map(PortalDiagnosticsRecorder.number) ?? []
            result["by"] = vector(basic.byValue)?.map(PortalDiagnosticsRecorder.number) ?? []
        }
        if let keyframes = animation as? CAKeyframeAnimation {
            result["first"] = vector(keyframes.values?.first)?.map(PortalDiagnosticsRecorder.number) ?? []
            result["last"] = vector(keyframes.values?.last)?.map(PortalDiagnosticsRecorder.number) ?? []
        }
        if let group = animation as? CAAnimationGroup { result["animations"] = group.animations?.map(animationDiagnostics) ?? [] }
        return result
    }

    private static func vector(_ value: Any?, adding model: Any?) -> [Double]? {
        guard let model else { return vector(value) }
        if let value = value as? NSValue, let model = model as? NSValue,
           String(cString: value.objCType).hasPrefix("{CATransform3D="),
           String(cString: model.objCType).hasPrefix("{CATransform3D=") {
            return vector(NSValue(caTransform3D: CATransform3DConcat(value.caTransform3DValue, model.caTransform3DValue)))
        }
        guard let offset = vector(value), let base = vector(model), offset.count == base.count else { return nil }
        return zip(offset, base).map(+)
    }

    private static func vector(_ value: Any?) -> [Double]? {
        if let number = value as? NSNumber { return [number.doubleValue] }
        guard let value = value as? NSValue else { return nil }
        let type = String(cString: value.objCType)
        if type.hasPrefix("{CGPoint=") {
            let point = value.cgPointValue
            return [Double(point.x), Double(point.y)]
        }
        if type.hasPrefix("{CGSize=") {
            let size = value.cgSizeValue
            return [Double(size.width), Double(size.height)]
        }
        if type.hasPrefix("{CGRect=") {
            let rect = value.cgRectValue
            return [Double(rect.minX), Double(rect.minY), Double(rect.width), Double(rect.height)]
        }
        if type.hasPrefix("{CATransform3D=") {
            let transform = value.caTransform3DValue
            return [transform.m11, transform.m12, transform.m13, transform.m14,
                    transform.m21, transform.m22, transform.m23, transform.m24,
                    transform.m31, transform.m32, transform.m33, transform.m34,
                    transform.m41, transform.m42, transform.m43, transform.m44].map(Double.init)
        }
        return nil
    }

    private struct LayerMotion {
        weak var layer: CALayer?
        let path: String
        let start: [Double]
        let end: [Double]
        var distance: Double { zip(start, end).reduce(0) { $0 + ($1.1 - $1.0) * ($1.1 - $1.0) } }

        @MainActor func sample() -> Double? {
            guard let visible = layer?.presentation(),
                  let current = SharedElementTransition.vector(visible.value(forKeyPath: path)) else { return nil }
            return PresentationGeometry.progress(from: start, to: end, current: current)
        }

        @MainActor var diagnostics: [String: Any] {
            ["layer": PortalDiagnosticsRecorder.identifier(layer), "path": path,
             "start": start.map(PortalDiagnosticsRecorder.number), "end": end.map(PortalDiagnosticsRecorder.number),
             "model": SharedElementTransition.vector(layer?.value(forKeyPath: path))?.map(PortalDiagnosticsRecorder.number) ?? [],
             "presentation": SharedElementTransition.vector(layer?.presentation()?.value(forKeyPath: path))?.map(PortalDiagnosticsRecorder.number) ?? [],
             "animationKeys": layer?.animationKeys() ?? []]
        }
    }

    private struct PageMotion {
        weak var view: UIView?
        weak var window: UIWindow?
        var progress: SharedElementPageProgress

        @MainActor mutating func sample(isInteractive: Bool, percentComplete: Double) -> Double? {
            guard let view, let window, view.window === window,
                  let visible = view.layer.presentation(), let canvas = window.layer.presentation() else { return nil }
            return progress.sample(modelFrame: view.convert(view.bounds, to: window),
                                   visibleFrame: visible.convert(visible.bounds, to: canvas),
                                   isInteractive: isInteractive, percentComplete: percentComplete)
        }
    }

    private struct SheetMotion {
        weak var view: UIView?
        weak var window: UIWindow?
        let progress: SharedElementSheetProgress

        var release = SharedElementSheetProgress.Release()

        @MainActor mutating func sample(interactive: Bool, cancelled: Bool) -> SharedElementSheetProgress.Sample? {
            guard let view, let window, view.window === window,
                  let visible = view.layer.presentation(), let canvas = window.layer.presentation() else { return nil }
            guard let sample = progress.sample(visibleFrame: visible.convert(visible.bounds, to: canvas)) else { return nil }
            if cancelled { return sample }
            let modelY = view.convert(view.bounds, to: window).minY
            return release.adjust(sample, interactive: interactive, modelDisplacement: modelY - progress.restingFrame.minY)
        }
    }

    deinit {
        performPresentationCleanup { [probe] in probe.removeFromSuperview() }
    }
}
#endif
