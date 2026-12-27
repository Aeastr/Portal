#if canImport(UIKit)
import UIKit

/// A pair and its current flight can independently hide the same endpoint.
/// Releasing either owner must not reveal content still hidden by the other.
@available(iOS 16.0, *)
@MainActor
final class SharedElementVisibility {
    private weak var view: UIView?
    private var owners = 0
    private var originalHidden = false

    init(view: UIView) { self.view = view }

    func hide() -> Lease {
        if owners == 0 { originalHidden = view?.isHidden ?? false }
        owners += 1
        view?.isHidden = true
        return Lease(visibility: self)
    }

    private func release() {
        owners -= 1
        if owners == 0 { view?.isHidden = originalHidden }
    }

    @MainActor
    final class Lease {
        private var visibility: SharedElementVisibility?
        fileprivate init(visibility: SharedElementVisibility) { self.visibility = visibility }

        func release() {
            visibility?.release()
            visibility = nil
        }

        deinit {
            guard let visibility else { return }
            performPresentationCleanup { visibility.release() }
        }
    }
}
#endif
