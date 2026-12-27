#if canImport(UIKit)
import UIKit

@available(iOS 16, *)
@MainActor final class UIKitDrivenFlight: DrivenFlight {
    private let id = UUID()
    private let layer: PresentationLayer
    private weak var endpoint: (any SharedElementEndpoint)?

    init(endpoint: any SharedElementEndpoint, window: UIWindow) {
        self.endpoint = endpoint
        layer = PresentationLayer.acquire(in: window)
        endpoint.detachHostingForPresentation()
        layer.install(.init(view: endpoint.hostedView, isInteractive: false, dismissal: [], dismiss: {}), id: id)
    }

    #if os(visionOS)
    func setProgress(_ progress: CGFloat) {
        endpoint?.setFlightProgress(progress)
    }
    #endif

    func move(to frame: CGRect) {
        guard let endpoint else { return }
        let size = endpoint.anchor.bounds.size
        let rect = layer.convert(frame, from: layer.window)
        UIView.performWithoutAnimation {
            let view = endpoint.hostedView
            view.bounds = CGRect(origin: .zero, size: size)
            view.center = CGPoint(x: rect.midX, y: rect.midY)
            view.transform = CGAffineTransform(scaleX: rect.width / size.width, y: rect.height / size.height)
        }
    }

    func remove() {
        #if os(visionOS)
        endpoint?.setFlightProgress(0)
        #endif
        layer.remove(id: id)
        endpoint?.returnInline()
    }
}
#endif
