#if canImport(UIKit)
import SwiftUI
import UIKit

/// Uses SwiftUI's animation bridge where available and an interruptible UIKit
/// transition on older systems. A nil/disabled transaction is handled by callers.
@available(iOS 16.0, *)
@MainActor
enum PresentationAnimation {
    static func animate(_ animation: Animation, changes: @escaping () -> Void,
                        completion: @escaping () -> Void) {
        if #available(iOS 18.0, *) {
            UIView.animate(animation, changes: changes, completion: completion)
        } else {
            UIView.animate(withDuration: 0.35, delay: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseInOut],
                           animations: changes) { _ in completion() }
        }
    }
}
#endif
