#if canImport(UIKit)
import SwiftUI
import UIKit

/// The system regions lifted content should avoid. Safe-area avoidance is opt-in.
@available(iOS 16.0, *)
public struct LiftAvoidance: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let statusArea = Self(rawValue: 1 << 0)
    /// System-reported camera cutouts and other display occlusions (iOS 27.1+).
    public static let displayCutouts = Self(rawValue: 1 << 1)
    /// Keeps content in the source's display pane (iOS 27.1+).
    public static let displayDivisions = Self(rawValue: 1 << 2)
    public static let keyboard = Self(rawValue: 1 << 3)
    /// Restricts placement to the window's safe-area layout frame.
    public static let safeArea = Self(rawValue: 1 << 4)
    /// Avoids visible tab bars while leaving space beside and between bars available.
    public static let tabBar = Self(rawValue: 1 << 5)
    #if os(visionOS)
    public static let automatic: Self = [.safeArea, .keyboard]
    #else
    public static let automatic: Self = [.statusArea, .displayCutouts, .displayDivisions, .keyboard]
    #endif
    public static let unrestricted: Self = []
}

@available(iOS 16.0, *)
struct LiftAvoidanceConfiguration: Equatable {
    var areas: LiftAvoidance = .automatic
    var edgeInsets = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
    var clearance: CGFloat = 8
    var excludedRects: [CGRect] = []
}

@available(iOS 16.0, *)
private struct LiftAvoidanceKey: EnvironmentKey {
    static let defaultValue = LiftAvoidanceConfiguration()
}

@available(iOS 16.0, *)
extension EnvironmentValues {
    var liftAvoidance: LiftAvoidanceConfiguration {
        get { self[LiftAvoidanceKey.self] }
        set { self[LiftAvoidanceKey.self] = newValue }
    }
}

@available(iOS 16.0, *)
public extension View {
    /// Selects avoided areas directly: `.liftAvoidance(.statusArea, .displayCutouts)`.
    /// Edge insets and clearance add space around edges and excluded regions.
    func liftAvoidance(_ areas: LiftAvoidance..., edgeInsets: EdgeInsets? = nil,
                       clearance: CGFloat = 8, excluding rects: [CGRect] = []) -> some View {
        let selection = areas.isEmpty ? LiftAvoidance.automatic : areas.reduce([]) { $0.union($1) }
        let edges = edgeInsets ?? (selection.isEmpty ? EdgeInsets()
            : EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        return environment(\.liftAvoidance, LiftAvoidanceConfiguration(
            areas: selection, edgeInsets: edges, clearance: clearance, excludedRects: rects))
    }
}

@available(iOS 16.0, *)
@MainActor
enum LiftAvoidanceResolver {
    struct Layout {
        let bounds: CGRect
        let obstacles: [CGRect]
        var preferredMovementAxis: PresentationPlacement.MovementAxis?

        func fitting(_ frame: CGRect) -> CGRect {
            PresentationPlacement.fitting(frame, inside: bounds, obstacles: obstacles,
                                          preferredMovementAxis: preferredMovementAxis)
        }
    }

    static func measurement(_ policy: LiftAvoidanceConfiguration, in surface: UIView, window: UIWindow,
                            source: CGRect) -> (bounds: CGRect, divisions: [CGRect]) {
        var bounds = surface.bounds
        var divisions: [CGRect] = []
        if policy.areas.contains(.safeArea) {
            bounds = bounds.intersection(window.convert(window.safeAreaLayoutGuide.layoutFrame, to: surface))
        }
        if #available(iOS 27.1, visionOS 27.1, *), policy.areas.contains(.displayDivisions) {
            divisions = surface.reservedRegions(kind: .division).filter(\.isActive).map { region in
                PresentationInsets(top: positive(region.margins.top), left: positive(region.margins.left),
                                   bottom: positive(region.margins.bottom), right: positive(region.margins.right))
                    .outset(region.frame)
            }
            bounds = PresentationPlacement.pane(containing: source, inside: bounds, divisions: divisions)
        }
        let rtl = window.effectiveUserInterfaceLayoutDirection == .rightToLeft
        return (insets(policy.edgeInsets, rtl: rtl).inset(bounds), divisions)
    }

    static func resolve(_ policy: LiftAvoidanceConfiguration, in surface: UIView, window: UIWindow,
                        source: CGRect, contentSize: CGSize, tabBars: [CGRect] = []) -> Layout {
        let limits = measurement(policy, in: surface, window: window, source: source)
        let gap = positive(policy.clearance)
        var obstacles = policy.excludedRects.map { window.convert($0, to: surface) }
        var preferredMovementAxis: PresentationPlacement.MovementAxis?
        if policy.areas.contains(.tabBar) {
            obstacles += tabBars
            // Keep a source in the vertical bar's column if the complete expanded
            // control fits between its obstacles. Only then consider moving sideways.
            if tabBars.contains(where: { bar in
                bar.height > bar.width && source.maxX > bar.minX && source.minX < bar.maxX
            }) {
                preferredMovementAxis = .vertical
            }
        }
        if policy.areas.contains(.statusArea), let scene = window.windowScene {
            if let bar = scene.statusBarManager?.statusBarFrame, PresentationGeometry.isUsable(bar) {
                if #available(iOS 26.0, visionOS 26.0, *) {
                    obstacles.append(surface.convert(bar, from: scene.effectiveGeometry.coordinateSpace))
                } else {
                    obstacles.append(surface.convert(bar, from: scene.coordinateSpace))
                }
            }
            if #available(iOS 27.1, visionOS 27.1, *) {
                // The intersection of the top and side bar exclusions describes
                // floating status areas at the corners, without excluding the whole top edge.
                let visibleSize = contentSize
                let extent = max(44, min(visibleSize.width, visibleSize.height))
                let top = window.edgeInsets(for: .bar(onEdge: UIRectEdge.top, extent: extent))
                for edge in [UIRectEdge.left, .right] {
                    let width = edge == .left ? top.left : top.right
                    let height = window.edgeInsets(for: .bar(onEdge: edge, extent: extent)).top
                    if width > 0 && height > 0 {
                        let x = edge == .left ? window.bounds.minX : window.bounds.maxX - width
                        obstacles.append(window.convert(CGRect(x: x, y: window.bounds.minY,
                                                               width: width, height: height), to: surface))
                    }
                }
            }
        }
        if #available(iOS 27.1, visionOS 27.1, *) {
            if policy.areas.contains(.displayCutouts) {
                obstacles += surface.reservedRegions(kind: .occlusion).filter(\.isActive).map { region in
                    PresentationInsets(top: positive(region.margins.top), left: positive(region.margins.left),
                                       bottom: positive(region.margins.bottom), right: positive(region.margins.right))
                        .outset(region.frame)
                }
            }
        }
        obstacles += limits.divisions
        if policy.areas.contains(.keyboard) {
            let keyboard = surface.keyboardLayoutGuide.layoutFrame
            if keyboard.height > window.safeAreaInsets.bottom && keyboard.intersects(surface.bounds) {
                obstacles.append(keyboard)
            }
        }
        obstacles = obstacles.filter(PresentationGeometry.isUsable).map { $0.insetBy(dx: -gap, dy: -gap) }
        return Layout(bounds: limits.bounds, obstacles: obstacles, preferredMovementAxis: preferredMovementAxis)
    }

    private static func positive(_ value: CGFloat) -> CGFloat { value.isFinite ? max(0, value) : 0 }

    private static func insets(_ value: EdgeInsets, rtl: Bool) -> PresentationInsets {
        PresentationInsets(top: positive(value.top), left: positive(rtl ? value.trailing : value.leading),
                           bottom: positive(value.bottom), right: positive(rtl ? value.leading : value.trailing))
    }
}
#endif
