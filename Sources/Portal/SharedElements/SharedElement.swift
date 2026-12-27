#if canImport(UIKit) || os(macOS)
import SwiftUI
#if canImport(UIKit)
import UIKit

/// Selects which inline endpoint receives the fade when movement ends.
@available(iOS 16.0, *)
public enum SharedElementFade: Hashable, Sendable {
    case always
    case onSource
    case onDestination
    case never

    func includes(_ role: SharedElementRole) -> Bool {
        switch self {
        case .always: true
        case .onSource: role == .source
        case .onDestination: role == .destination
        case .never: false
        }
    }
}

@available(iOS 16.0, *)
private enum SharedElementFadeKey: EnvironmentKey {
    static let defaultValue = SharedElementFade.always
}

@available(iOS 16.0, *)
extension EnvironmentValues {
    var portalSharedElementFade: SharedElementFade {
        get { self[SharedElementFadeKey.self] }
        set { self[SharedElementFadeKey.self] = newValue }
    }
}

@available(iOS 16.0, *)
public extension View {
    /// Fades the overlay at the selected endpoints after native movement ends.
    /// Apply to a common ancestor or after each marker. The arriving endpoint
    /// supplies the setting, including when an interactive transition cancels.
    /// The arriving view is fully visible beneath the overlay. Defaults to `.always`.
    func sharedElementFade(_ mode: SharedElementFade) -> some View {
        environment(\.portalSharedElementFade, mode)
    }
}
#endif

@available(iOS 16, macOS 15, *)
public extension View {
    /// Marks the departing element. Match its identifier and namespace at the destination.
    ///
    /// Use an explicit transition for custom presentations. On iOS, native
    /// navigation drives movement automatically when no driver is provided.
    /// By default, the source stays hidden while its destination is presented. Set
    /// `hidesWhilePresented` to `false` to reveal it after the opening animation.
    /// Both endpoints are hidden during the transition itself.
    func sharedElementSource<ID: Hashable>(id: ID, in namespace: Namespace.ID,
                                           hidesWhilePresented: Bool = true) -> some View {
        SharedElementRepresentable(content: self, key: .init(id: AnyHashable(id), namespace: namespace),
                                   role: .source, hidesWhilePresented: hidesWhilePresented)
    }

    /// Marks the arriving element. Its content retains its own SwiftUI identity.
    func sharedElementDestination<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View {
        SharedElementRepresentable(content: self, key: .init(id: AnyHashable(id), namespace: namespace), role: .destination)
    }
}

@available(iOS 16, macOS 15, *)
struct SharedElementKey: Hashable {
    let id: AnyHashable
    let namespace: Namespace.ID
}

enum SharedElementRole { case source, destination }
#endif

#if canImport(UIKit)

@available(iOS 16.0, *)
struct SharedElementRepresentable<Content: View>: UIViewControllerRepresentable {
    let content: Content
    let key: SharedElementKey
    let role: SharedElementRole
    var hidesWhilePresented = false

    func makeUIViewController(context: Context) -> SharedElementController<Content> {
        SharedElementController(content: HostedContentRoot(content: content, environment: context.environment),
                                key: key, role: role, hidesWhilePresented: hidesWhilePresented)
    }

    func updateUIViewController(_ controller: SharedElementController<Content>, context: Context) {
        var root = HostedContentRoot(content: content, environment: context.environment)
        #if os(visionOS)
        root.flightProgress = controller.hosting.rootView.flightProgress
        #endif
        controller.update(content: root, transaction: context.transaction)
        controller.updateRegistration(key: key, role: role, hidesWhilePresented: hidesWhilePresented)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: SharedElementController<Content>, context: Context) -> CGSize? {
        uiViewController.sizeThatFits(proposal)
    }

    static func dismantleUIViewController(_ controller: SharedElementController<Content>, coordinator: ()) {
        controller.dismantle()
    }
}

@available(iOS 16.0, *)
@MainActor
protocol SharedElementEndpoint: AnyObject {
    var key: SharedElementKey { get }
    var role: SharedElementRole { get }
    var anchor: PresentationAnchorView { get }
    var controller: UIViewController { get }
    var hostedView: UIView { get }
    var visibility: SharedElementVisibility { get }
    var hidesWhilePresented: Bool { get }
    var transaction: Transaction { get }
    var isFloating: Bool { get set }
    var lastFrame: CGRect { get set }
    var reduceMotion: Bool { get }
    var transitionContent: AnyView { get }
    var transitionContentType: ObjectIdentifier { get }
    var transitionEnvironment: EnvironmentValues { get }
    var appearanceTransition: (any UIViewControllerTransitionCoordinator)? { get }
    var enclosingTransition: (any UIViewControllerTransitionCoordinator)? { get }
    #if os(visionOS)
    func setFlightProgress(_ progress: CGFloat)
    #endif
    func detachHostingForPresentation()
    func returnInline()
}

@available(iOS 16.0, *)
@MainActor
final class SharedElementController<Content: View>: HostedContentController<HostedContentRoot<Content>>, SharedElementEndpoint, DrivenEndpoint {
    private(set) var key: SharedElementKey
    private(set) var role: SharedElementRole
    private(set) var hidesWhilePresented: Bool
    private var registry: SharedElementRegistry?
    private var explicitVisibility: SharedElementVisibility.Lease?
    var windowID: ObjectIdentifier? { anchor.window.map(ObjectIdentifier.init) }

    func endpointFrame(screen: Bool) -> CGRect { anchor.convert(anchor.bounds, to: anchor.window) }

    func setTransitionHidden(_ hidden: Bool) {
        if hidden {
            if explicitVisibility == nil { explicitVisibility = visibility.hide() }
        } else {
            explicitVisibility?.release()
            explicitVisibility = nil
        }
    }

    func makeFlight(from source: any DrivenEndpoint, screen: Bool) -> (any DrivenFlight)? {
        guard let window = anchor.window, !isFloating else { return nil }
        return UIKitDrivenFlight(endpoint: self, window: window)
    }

    #if os(visionOS)
    func setFlightProgress(_ progress: CGFloat) {
        guard hosting.rootView.flightProgress != progress else { return }
        hosting.rootView.flightProgress = progress
    }
    #endif

    var lastFrame: CGRect = .null
    var controller: UIViewController { self }
    var hostedView: UIView { hosting.view }
    lazy var visibility = SharedElementVisibility(view: hostedView)
    var reduceMotion: Bool { hosting.rootView.environment.accessibilityReduceMotion }
    var transitionContent: AnyView { AnyView(hosting.rootView.content) }
    var transitionContentType: ObjectIdentifier { ObjectIdentifier(Content.self) }
    var transitionEnvironment: EnvironmentValues { hosting.rootView.environment }
    private(set) var appearanceTransition: (any UIViewControllerTransitionCoordinator)?
    private var isAppearing = false

    init(content: HostedContentRoot<Content>, key: SharedElementKey, role: SharedElementRole,
         hidesWhilePresented: Bool = true) {
        self.key = key
        self.role = role
        self.hidesWhilePresented = hidesWhilePresented
        super.init(content: content)
        onWindowChange = { [weak self] in self?.windowChanged() }
        onLayout = { [weak self] in self?.geometryChanged() }
        onAppearance = { [weak self] appearing in
            guard let self else { return }
            // Scrolling an ancestor need not lay out the marker. Sample before
            // the outgoing page commits its offscreen model position.
            if !appearing, self.role == .source, let window = self.anchor.window,
               let visible = self.anchor.layer.presentation(), let canvas = window.layer.presentation() {
                let frame = visible.convert(visible.bounds, to: canvas)
                if PresentationGeometry.isUsable(frame) { self.lastFrame = frame }
            }
            self.isAppearing = appearing
            self.appearanceTransition = self.enclosingTransition
            if appearing { self.register() } else { self.registry?.willDisappear(self) }
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        geometryChanged()
        appearanceTransition = nil
    }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        // A representable can receive its window before its controller parent.
        // Matching must retry once the transition's destination can be identified.
        guard parent != nil else { return }
        register()
        geometryChanged()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        appearanceTransition = nil
    }

    func updateRegistration(key: SharedElementKey, role: SharedElementRole, hidesWhilePresented: Bool = true) {
        guard self.key != key || self.role != role else {
            if self.hidesWhilePresented != hidesWhilePresented {
                self.hidesWhilePresented = hidesWhilePresented
                ElementDriver.refresh(key)
                registry?.sourceVisibilityChanged(self)
            }
            return
        }
        ElementDriver.unregister(self)
        registry?.unregister(self, returning: false)
        self.key = key
        self.role = role
        self.hidesWhilePresented = hidesWhilePresented
        lastFrame = .null
        appearanceTransition = nil
        register()
    }

    private func windowChanged() {
        if anchor.window != nil { register() } else { ElementDriver.unregister(self) }
        // Keep a departing endpoint registered through the UIKit transition.
        // SwiftUI's dismantle callback releases it when its actual lifetime ends.
    }

    private func register() {
        guard let window = anchor.window else { return }
        ElementDriver.register(self)
        let next = SharedElementRegistry.registry(for: window)
        if let previous = registry, previous !== next {
            previous.unregister(self, returning: false)
            lastFrame = anchor.convert(anchor.bounds, to: window)
        }
        registry = next
        next.register(self, appearing: isAppearing)
    }

    private func geometryChanged() {
        if !isFloating, let window = anchor.window, !anchor.bounds.isEmpty {
            // During navigation, the model frame can already be the offscreen final
            // position. Keep the last visible source frame until that transition ends.
            if lastFrame.isNull || enclosingTransition == nil || (isAppearing && role == .destination) {
                lastFrame = anchor.convert(anchor.bounds, to: window)
            }
        }
        ElementDriver.refresh(key)
        registry?.geometryChanged(self)
    }

    func dismantle() {
        ElementDriver.unregister(self)
        registry?.unregister(self, returning: true)
        registry = nil
    }
}
#endif
