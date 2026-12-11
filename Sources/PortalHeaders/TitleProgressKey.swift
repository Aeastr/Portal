//
//  TitleProgressKey.swift
//  Portal
//
//  Created by Aether, 2025.
//
//  Copyright © 2025 Aether. All rights reserved.
//  Licensed under the MIT License.
//

import SwiftUI

/// Environment key for tracking title transition progress.
///
/// This key stores a `Double` value from 0.0 to 1.0 representing how far
/// the header has transitioned toward the navigation bar state.
@available(iOS 13.0, *)
internal struct TitleProgressKey: EnvironmentKey {
    static let defaultValue: Double = 0.0
}

@available(iOS 13.0, *)
extension EnvironmentValues {
    /// The current progress of the flowing header transition.
    ///
    /// This value ranges from 0.0 (header fully visible) to 1.0 (header fully
    /// transitioned to navigation bar). Views can use this to create custom
    /// animations that sync with the header transition.
    internal var titleProgress: Double {
        get { self[TitleProgressKey.self] }
        set { self[TitleProgressKey.self] = newValue }
    }
}

/// Visibility follows presentation progress, including spring/snap interpolation.
/// Keeping this animatable avoids handing off when only the model reaches an endpoint.
@available(iOS 16.0, macOS 15.0, *)
internal struct PortalHeaderVisibility: AnimatableModifier {
    enum Layer { case source, destination, transition }

    nonisolated var progress: Double
    let layer: Layer

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var visible: Bool {
        switch layer {
        case .source: progress <= 0
        case .destination: progress >= 1
        case .transition: progress > 0 && progress < 1
        }
    }

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .accessibilityHidden(!visible)
            .allowsHitTesting(visible)
            .transaction { $0.animation = nil }
    }
}

/// Only the visibility modifier observes progress; the full source header does
/// not need to rebuild its layout and content for each scroll update.
@available(iOS 16.0, macOS 15.0, *)
internal struct PortalHeaderSourceVisibility: ViewModifier {
    @Environment(\.titleProgress) private var progress

    func body(content: Content) -> some View {
        content.modifier(PortalHeaderVisibility(progress: progress, layer: .source))
    }
}
