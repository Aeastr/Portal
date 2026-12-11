#if canImport(UIKit)
import SwiftUI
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
struct SharedElementFadeSettings: EnvironmentKey, Sendable {
    let mode: SharedElementFade
    let fadeIn: Bool
    static let defaultValue = Self(mode: .always, fadeIn: false)
}

@available(iOS 16.0, *)
extension EnvironmentValues {
    var portalSharedElementFade: SharedElementFadeSettings {
        get { self[SharedElementFadeSettings.self] }
        set { self[SharedElementFadeSettings.self] = newValue }
    }
}

@available(iOS 16.0, *)
public extension View {
    /// Fades the overlay at the selected endpoints after native movement ends.
    /// Apply to a common ancestor or after each marker. The arriving endpoint
    /// supplies the setting, including when an interactive transition cancels.
    /// Set `fadeIn` to gently reveal the inline content under the fading overlay.
    func sharedElementFade(_ mode: SharedElementFade, fadeIn: Bool = false) -> some View {
        environment(\.portalSharedElementFade, .init(mode: mode, fadeIn: fadeIn))
    }

    /// Marks the departing element. Match its identifier and namespace at the destination.
    ///
    /// The owning window supplies the presentation layer automatically. Navigation and
    /// presentation lifecycles drive movement, including interactive cancellation.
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

@available(iOS 16.0, *)
struct SharedElementKey: Hashable {
    let id: AnyHashable
    let namespace: Namespace.ID
}

enum SharedElementRole { case source, destination }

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
        controller.update(content: HostedContentRoot(content: content, environment: context.environment),
                          transaction: context.transaction)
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
    func detachHostingForPresentation()
    func returnInline()
}

@available(iOS 16.0, *)
@MainActor
final class SharedElementController<Content: View>: HostedContentController<HostedContentRoot<Content>>, SharedElementEndpoint {
    private(set) var key: SharedElementKey
    private(set) var role: SharedElementRole
    private(set) var hidesWhilePresented: Bool
    private var registry: SharedElementRegistry?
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
                registry?.sourceVisibilityChanged(self)
            }
            return
        }
        registry?.unregister(self, returning: false)
        self.key = key
        self.role = role
        self.hidesWhilePresented = hidesWhilePresented
        lastFrame = .null
        appearanceTransition = nil
        register()
    }

    private func windowChanged() {
        if anchor.window != nil { register() }
        // Keep a departing endpoint registered through the UIKit transition.
        // SwiftUI's dismantle callback releases it when its actual lifetime ends.
    }

    private func register() {
        guard let window = anchor.window else { return }
        let next = SharedElementRegistry.registry(for: window)
        if registry !== next { registry?.unregister(self, returning: false) }
        registry = next
        next.register(self, appearing: isAppearing)
    }

    private func geometryChanged() {
        if !isFloating, let window = anchor.window, !anchor.bounds.isEmpty {
            // During navigation, the model frame can already be the offscreen final
            // position. Keep the last visible source frame until that transition ends.
            if lastFrame.isNull || (isAppearing && (enclosingTransition == nil || role == .destination)) {
                lastFrame = anchor.convert(anchor.bounds, to: window)
            }
        }
        registry?.geometryChanged(self)
    }

    func dismantle() {
        registry?.unregister(self, returning: true)
        registry = nil
    }
}
#endif
