#if canImport(UIKit)
import SwiftUI
import UIKit

@available(iOS 16.0, *)
@MainActor
final class SharedElementRegistry {
    private static let registries = NSMapTable<UIWindow, SharedElementRegistry>(
        keyOptions: .weakMemory, valueOptions: .weakMemory
    )
    private weak var window: UIWindow?

    private final class EndpointReference {
        weak var value: (any SharedElementEndpoint)?
        init(_ value: any SharedElementEndpoint) { self.value = value }
    }

    @MainActor
    private final class Pair {
        let source: EndpointReference
        let destination: EndpointReference
        let sourceFrame: CGRect
        private var hiddenSources: [ObjectIdentifier: SharedElementVisibility.Lease] = [:]

        init(source: EndpointReference, destination: EndpointReference, sourceFrame: CGRect) {
            self.source = source
            self.destination = destination
            self.sourceFrame = sourceFrame
        }

        func updateSourceVisibility(_ sources: [any SharedElementEndpoint]) {
            let hidden = sources.filter { $0.role == .source && $0.hidesWhilePresented && $0.anchor.window != nil }
            let identifiers = Set(hidden.map { ObjectIdentifier($0) })
            for id in Array(hiddenSources.keys) where !identifiers.contains(id) {
                hiddenSources.removeValue(forKey: id)?.release()
            }
            for source in hidden where hiddenSources[ObjectIdentifier(source)] == nil {
                hiddenSources[ObjectIdentifier(source)] = source.visibility.hide()
            }
        }
    }

    private var endpoints: [SharedElementKey: [EndpointReference]] = [:]
    private var pairs: [SharedElementKey: Pair] = [:]
    private var flights: [SharedElementKey: SharedElementFlight] = [:]
    private var fading: [SharedElementKey: SharedElementFlight] = [:]
    private var transitions: [ObjectIdentifier: SharedElementTransition] = [:]
    // UIKit may still expose a finished coordinator. Compare its address
    // without asking it for a hash or equality.
    private let completedTransitions = NSHashTable<AnyObject>(options: [.weakMemory, .objectPointerPersonality])
    private var scheduled = false
    private var isMatching = false
    private var appearingDestinations: Set<ObjectIdentifier> = []

    static func registry(for window: UIWindow) -> SharedElementRegistry {
        if let registry = registries.object(forKey: window) { return registry }
        let registry = SharedElementRegistry(window: window)
        registries.setObject(registry, forKey: window)
        return registry
    }

    private init(window: UIWindow) { self.window = window }

    func register(_ endpoint: any SharedElementEndpoint, appearing: Bool) {
        PortalDiagnosticsRecorder.record("register", ["endpoint": PortalDiagnosticsRecorder.endpoint(endpoint), "appearing": appearing])
        if let coordinator = coordinator(for: endpoint) { _ = capture(coordinator) }
        var values = endpoints[endpoint.key, default: []].filter { $0.value != nil }
        let isNew = !values.contains(where: { $0.value === endpoint })
        if isNew { values.append(EndpointReference(endpoint)) }
        endpoints[endpoint.key] = values
        sourceVisibilityChanged(endpoint)
        // A representable may attach after its parent's willAppear callback.
        if endpoint.role == .destination, appearing || isNew {
            appearingDestinations.insert(ObjectIdentifier(endpoint))
        }
        scheduleMatching()
    }

    func geometryChanged(_ endpoint: any SharedElementEndpoint) {
        if let coordinator = coordinator(for: endpoint) { _ = capture(coordinator) }
        PortalDiagnosticsRecorder.record("layout", ["endpoint": PortalDiagnosticsRecorder.endpoint(endpoint)])
        // UIKit lays out the arriving page before committing its animation.
        // Prepare the canvas in that transaction. Deferring this work to the
        // next main-queue turn can spend the opening spring on first-use hosting
        // setup, leaving only its final frames visible as a shared transition.
        matchAppearingElements(requiringNativeTransition: true)
        scheduleMatching()
    }

    func sourceVisibilityChanged(_ endpoint: any SharedElementEndpoint) {
        pairs[endpoint.key]?.updateSourceVisibility(endpoints[endpoint.key, default: []].compactMap(\.value))
    }

    private func scheduleMatching() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scheduled = false
            self.matchAppearingElements()
        }
    }

    private func matchAppearingElements(requiringNativeTransition: Bool = false) {
        guard !isMatching, let window else { return }
        isMatching = true
        defer { isMatching = false }
        // A dismantled destination may outlive its registration until a forward
        // flight finishes. It must not keep the next visit to that element blocked.
        pairs = pairs.filter { key, pair in
            flights[key] != nil || pair.destination.value.map { isRegistered($0) } == true
        }
        for (key, references) in endpoints where flights[key] == nil && pairs[key] == nil {
            if ElementDriver.active(for: key) != nil { continue }
            let values = references.compactMap(\.value)
            let allSources = values.filter { $0.role == .source && PresentationGeometry.isUsable($0.lastFrame) }
            let visibleSources = allSources.filter { $0.anchor.window === window }
            let sources = visibleSources.isEmpty ? allSources : visibleSources
            let destinations = values.filter {
                $0.role == .destination && $0.anchor.window === window &&
                appearingDestinations.contains(ObjectIdentifier($0)) &&
                PresentationGeometry.isUsable($0.lastFrame)
            }
            // Ambiguous pairs must not select an arbitrary row or scene.
            guard sources.count == 1, destinations.count == 1,
                  let source = sources.first, let destination = destinations.first else { continue }
            // Rapid pop/push sequences can still expose the previous coordinator.
            // Only consume an appearance for the transition bringing THIS endpoint in.
            let coordinator = coordinator(for: destination, arriving: true)
            if requiringNativeTransition, coordinator == nil { continue }
            if coordinator == nil, self.coordinator(for: destination) != nil { continue }
            // Two permanently visible markers are not a request to animate between them.
            guard coordinator != nil || destination.transaction.animation != nil else { continue }
            appearingDestinations.remove(ObjectIdentifier(destination))
            let cached = source.lastFrame
            let transition = coordinator.map(capture)
            let measured = transition.flatMap {
                SharedElementFlight.restingFrame(of: source, in: window, transition: $0, pageKey: .from)
            }
            if let measured {
                source.lastFrame = measured
            } else if coordinator == nil, source.anchor.window === window {
                let live = source.anchor.convert(source.anchor.bounds, to: window)
                if PresentationGeometry.isUsable(live) { source.lastFrame = live }
            }
            PortalDiagnosticsRecorder.record("sourceMatch", [
                "cached": NSCoder.string(for: cached), "measured": NSCoder.string(for: measured ?? .null),
                "source": PortalDiagnosticsRecorder.endpoint(source)])
            pairs[key] = Pair(source: EndpointReference(source), destination: EndpointReference(destination),
                              sourceFrame: source.lastFrame)
            sourceVisibilityChanged(source)
            start(source: source, destination: destination, sourceFrame: source.lastFrame,
                  returning: false, transition: transition)
        }
    }

    func willDisappear(_ endpoint: any SharedElementEndpoint) {
        let nativeCoordinator = coordinator(for: endpoint)
        PortalDiagnosticsRecorder.record("willDisappear", ["endpoint": PortalDiagnosticsRecorder.endpoint(endpoint),
                                                           "coordinator": PortalDiagnosticsRecorder.identifier(nativeCoordinator as AnyObject?)])
        guard let coordinator = nativeCoordinator else { return }
        guard endpoint.role == .destination, let pair = pairs[endpoint.key],
              pair.destination.value === endpoint else {
            _ = capture(coordinator)
            return
        }
        let source = currentSource(for: endpoint.key) ?? pair.source.value
        // A sheet covering the destination or a push further into the detail screen
        // does not mean the element is returning to its original source.
        let returnsToSource = coordinator.viewController(forKey: .to).map { to in
            source.map { Self.belongs($0.controller, to: to) } ?? false
        } ?? false
        let transition = capture(coordinator)
        guard returnsToSource || Self.isBeingRemoved(endpoint.controller) else { return }
        if let flight = flights[endpoint.key] {
            flight.continueReturning(source: source, transition: transition)
            return
        }
        // Keep the original frame as a fallback until the returning page is laid out.
        start(source: source, destination: endpoint, sourceFrame: pair.sourceFrame,
              returning: true, transition: transition)
    }

    func unregister(_ endpoint: any SharedElementEndpoint, returning: Bool) {
        PortalDiagnosticsRecorder.record("unregister", ["endpoint": PortalDiagnosticsRecorder.endpoint(endpoint), "returning": returning])
        let key = endpoint.key
        appearingDestinations.remove(ObjectIdentifier(endpoint))
        // SwiftUI can dismantle a representable during a sheet layout update.
        // Teardown alone is not a dismissal or a request for a return flight.
        if returning { willDisappear(endpoint) }
        if !returning, let flight = flights[key], flight.contains(endpoint) {
            flight.finish(cancelled: true)
        }
        endpoints[key]?.removeAll { $0.value == nil || $0.value === endpoint }
        if endpoints[key]?.isEmpty == true { endpoints[key] = nil }
        sourceVisibilityChanged(endpoint)
        if endpoint.role == .destination, flights[key] == nil,
           pairs[key]?.destination.value === endpoint { pairs[key] = nil }
    }

    private func isRegistered(_ endpoint: any SharedElementEndpoint) -> Bool {
        endpoints[endpoint.key, default: []].contains { $0.value === endpoint }
    }

    private func currentSource(for key: SharedElementKey) -> (any SharedElementEndpoint)? {
        let sources = endpoints[key, default: []].compactMap(\.value).filter {
            $0.role == .source && $0.anchor.window === window && PresentationGeometry.isUsable($0.lastFrame)
        }
        return sources.count == 1 ? sources.first : nil
    }

    private func start(source: (any SharedElementEndpoint)?, destination: any SharedElementEndpoint,
                       sourceFrame: CGRect, returning: Bool,
                       transition: SharedElementTransition?) {
        guard let window, PresentationGeometry.isUsable(sourceFrame),
              PresentationGeometry.isUsable(destination.lastFrame) else { return }
        let key = destination.key
        let flight = SharedElementFlight(window: window, source: source, destination: destination,
                                         sourceFrame: sourceFrame, returning: returning)
        flight.resolveSource = { [weak self] in self?.currentSource(for: key) }
        fading.removeValue(forKey: key)?.removeCanvas()
        flights[key] = flight
        flight.onFade = { [weak self] flight in
            self?.fading[key] = flight
            flight.onFadeFinished = { [weak self, weak flight] in
                if self?.fading[key] === flight { self?.fading[key] = nil }
            }
        }
        flight.completion = { [weak self, weak flight] cancelled in
            guard let self, let flight, self.flights[key] === flight else { return }
            self.flights[key] = nil
            if flight.returning != cancelled { self.pairs[key] = nil }
            self.scheduleMatching()
        }
        flight.start(transition: transition)
    }

    private func capture(_ coordinator: any UIViewControllerTransitionCoordinator) -> SharedElementTransition {
        let id = ObjectIdentifier(coordinator as AnyObject)
        if let transition = transitions[id] { return transition }
        let transition = SharedElementTransition(coordinator: coordinator)
        transitions[id] = transition
        transition.onCompletion { [weak self, weak coordinator] _ in
            if let coordinator { self?.completedTransitions.add(coordinator as AnyObject) }
            self?.transitions[id] = nil
        }
        transition.start()
        return transition
    }

    private func coordinator(for endpoint: any SharedElementEndpoint, arriving: Bool? = nil) -> (any UIViewControllerTransitionCoordinator)? {
        func accepts(_ coordinator: any UIViewControllerTransitionCoordinator) -> Bool {
            guard !completedTransitions.contains(coordinator as AnyObject) else { return false }
            let keys: [UITransitionContextViewControllerKey] = arriving.map { [$0 ? .to : .from] } ?? [.from, .to]
            return keys.contains { key in
                if let controller = coordinator.viewController(forKey: key), Self.belongs(endpoint.controller, to: controller) {
                    return true
                }
                // View containment is available earlier than controller containment.
                let viewKey: UITransitionContextViewKey = key == .to ? .to : .from
                return coordinator.view(forKey: viewKey).map { endpoint.anchor.isDescendant(of: $0) } ?? false
            }
        }
        for candidate in [endpoint.enclosingTransition, endpoint.appearanceTransition].compactMap({ $0 }) where accepts(candidate) {
            return candidate
        }
        // Representables can acquire their window before UIKit establishes their
        // controller parent. The actual window still knows the active page transition.
        func find(in controller: UIViewController) -> (any UIViewControllerTransitionCoordinator)? {
            if let presented = controller.presentedViewController, let result = find(in: presented) { return result }
            if let result = controller.transitionCoordinator, accepts(result) { return result }
            for child in controller.children.reversed() {
                if let result = find(in: child) { return result }
            }
            return nil
        }
        return window?.rootViewController.flatMap { find(in: $0) }
    }

    private static func belongs(_ child: UIViewController, to ancestor: UIViewController) -> Bool {
        PresentationNavigation.contains(child, in: ancestor)
    }

    private static func isBeingRemoved(_ child: UIViewController) -> Bool {
        var controller: UIViewController? = child.parent
        while let current = controller {
            if current.isBeingDismissed { return true }
            if current.isMovingFromParent, current.parent is UINavigationController { return true }
            controller = current.parent
        }
        return false
    }
}
#endif
