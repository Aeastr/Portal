#if canImport(UIKit) || os(macOS)
import SwiftUI

/// The surface used during an explicit transition. Automatic stays in the
/// window whenever possible. Only macOS supports crossing windows.
@available(iOS 16, macOS 15, *)
public enum SharedElementBoundary: Sendable {
    case automatic, window
    #if os(macOS)
    case screen
    #endif

    func usesScreen(sameWindow: Bool) -> Bool? {
        #if os(macOS)
        if self == .screen { return true }
        if self == .automatic { return !sameWindow }
        #endif
        return sameWindow ? false : nil
    }
}

@available(iOS 16, macOS 15, *)
public extension View {
    /// Drive all pairs in this namespace from one persistent view. Both endpoints
    /// need to be laid out for the duration of the transition, including the return.
    func sharedElementTransition(isPresented: Bool, in namespace: Namespace.ID,
                                 boundary: SharedElementBoundary = .automatic) -> some View {
        background {
            ElementProgress(namespace: namespace, boundary: boundary, value: isPresented ? 1 : 0)
                .transaction { transaction in
                    if transaction.animation == nil && !transaction.disablesAnimations {
                        transaction.animation = .easeInOut(duration: 0.35)
                    }
                }
        }
    }

    /// Zero is the source, one is the destination. Intermediate values can be
    /// scrubbed in either direction or animated using a SwiftUI transaction.
    func sharedElementTransition(progress: CGFloat, in namespace: Namespace.ID,
                                 boundary: SharedElementBoundary = .automatic) -> some View {
        background { ElementProgress(namespace: namespace, boundary: boundary, value: progress) }
    }
}

@available(iOS 16, macOS 15, *)
private struct ElementProgress: View, Animatable {
    let namespace: Namespace.ID
    let boundary: SharedElementBoundary
    nonisolated var value: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    nonisolated var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        DriverProbe(namespace: namespace, boundary: boundary, progress: value, reduceMotion: reduceMotion)
            .frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true)
    }
}

#if os(macOS)
private typealias DriverRepresentable = NSViewRepresentable
#else
private typealias DriverRepresentable = UIViewRepresentable
#endif

@available(iOS 16, macOS 15, *)
private struct DriverProbe: DriverRepresentable {
    let namespace: Namespace.ID
    let boundary: SharedElementBoundary
    let progress: CGFloat
    let reduceMotion: Bool

    func makeCoordinator() -> ElementDriver { ElementDriver() }

    private func update(_ driver: ElementDriver) {
        driver.update(namespace, boundary: boundary, progress: reduceMotion ? (progress >= 0.5 ? 1 : 0) : progress)
    }

    #if os(macOS)
    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { update(context.coordinator) }
    static func dismantleNSView(_ view: NSView, coordinator: ElementDriver) { coordinator.detach() }
    #else
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) { update(context.coordinator) }
    static func dismantleUIView(_ view: UIView, coordinator: ElementDriver) { coordinator.detach() }
    #endif
}

@available(iOS 16, macOS 15, *)
@MainActor protocol DrivenEndpoint: AnyObject {
    var key: SharedElementKey { get }
    var role: SharedElementRole { get }
    var hidesWhilePresented: Bool { get }
    var windowID: ObjectIdentifier? { get }
    func endpointFrame(screen: Bool) -> CGRect
    func setTransitionHidden(_ hidden: Bool)
    func makeFlight(from source: any DrivenEndpoint, screen: Bool) -> (any DrivenFlight)?
}

@available(iOS 16, macOS 15, *)
@MainActor protocol DrivenFlight: AnyObject {
    #if os(visionOS)
    func setProgress(_ progress: CGFloat)
    #endif
    func move(to frame: CGRect)
    func remove()
}

@available(iOS 16, macOS 15, *)
@MainActor final class ElementDriver {
    private static var drivers: [Namespace.ID: ElementDriver] = [:]
    private static var markers: [SharedElementKey: [Reference]] = [:]
    private final class Reference {
        weak var value: (any DrivenEndpoint)?
        init(_ value: any DrivenEndpoint) { self.value = value }
    }

    private var namespace: Namespace.ID?
    private var boundary = SharedElementBoundary.automatic
    private(set) var progress: CGFloat = 0
    private var flights: [SharedElementKey: any DrivenFlight] = [:]
    private var rendering = false

    static func active(for key: SharedElementKey) -> ElementDriver? { drivers[key.namespace] }
    func isMoving(_ key: SharedElementKey) -> Bool { flights[key] != nil }

    static func register(_ endpoint: any DrivenEndpoint) {
        let key = endpoint.key
        var list = markers[key, default: []].filter { $0.value != nil }
        if !list.contains(where: { $0.value === endpoint }) { list.append(Reference(endpoint)) }
        markers[key] = list
        refresh(key)
    }

    static func unregister(_ endpoint: any DrivenEndpoint) {
        let key = endpoint.key
        markers[key]?.removeAll { $0.value == nil || $0.value === endpoint }
        if markers[key]?.isEmpty == true { markers[key] = nil }
        endpoint.setTransitionHidden(false)
        refresh(key)
    }

    static func refresh(_ key: SharedElementKey) { drivers[key.namespace]?.render(key) }

    func update(_ namespace: Namespace.ID, boundary: SharedElementBoundary, progress: CGFloat) {
        if self.namespace != namespace || self.boundary != boundary { detach() }
        self.namespace = namespace
        self.boundary = boundary
        self.progress = progress.isFinite ? min(1, max(0, progress)) : 0
        if let previous = Self.drivers[namespace], previous !== self { previous.detach() }
        Self.drivers[namespace] = self
        for key in Self.markers.keys where key.namespace == namespace { render(key) }
    }

    func detach() {
        guard let namespace else { return }
        self.namespace = nil
        Self.drivers[namespace] = nil
        for (key, refs) in Self.markers where key.namespace == namespace {
            refs.forEach { $0.value?.setTransitionHidden(false) }
        }
        flights.values.forEach { $0.remove() }
        flights.removeAll()
    }

    private func render(_ key: SharedElementKey) {
        guard !rendering else { return }
        rendering = true
        defer { rendering = false }
        let endpoints = Self.markers[key, default: []].compactMap(\.value)
        func restore() {
            endpoints.forEach { $0.setTransitionHidden(false) }
            flights.removeValue(forKey: key)?.remove()
        }
        guard endpoints.count == 2,
              let source = endpoints.first(where: { $0.role == .source }),
              let destination = endpoints.first(where: { $0.role == .destination }),
              let sourceWindow = source.windowID, let destinationWindow = destination.windowID,
              let screen = boundary.usesScreen(sameWindow: sourceWindow == destinationWindow) else { return restore() }

        if progress > 0 && progress < 1 {
            let start = source.endpointFrame(screen: screen)
            let end = destination.endpointFrame(screen: screen)
            guard PresentationGeometry.isUsable(start), PresentationGeometry.isUsable(end),
                  let flight = flights[key] ?? destination.makeFlight(from: source, screen: screen)
            else { return restore() }
            flights[key] = flight
            #if os(visionOS)
            flight.setProgress(progress)
            #endif
            flight.move(to: PresentationGeometry.interpolate(from: start, to: end, progress: progress))
        }
        source.setTransitionHidden(progress > 0 && (progress < 1 || source.hidesWhilePresented))
        // The destination host itself travels. Its layout anchor stays inline.
        destination.setTransitionHidden(progress == 0)
        if progress == 0 || progress == 1 { flights.removeValue(forKey: key)?.remove() }
    }
}
#endif
