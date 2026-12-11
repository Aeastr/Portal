//
//  PortalHeaderView.swift
//  Portal
//
//  Created by Aether, 2025.
//
//  Copyright © 2025 Aether. All rights reserved.
//  Licensed under the MIT License.
//

import SwiftUI

/// A header view that smoothly transitions to the navigation bar during scroll.
///
/// `PortalHeaderView` reads its configuration from the environment, set by the
/// `.portalHeader()` modifier applied to the parent NavigationStack.
///
/// ## Basic Usage
///
/// ```swift
/// NavigationStack {
///     ScrollView {
///         PortalHeaderView()
///     }
///     .portalHeaderDestination()
/// }
/// .portalHeader(title: "Favorites", subtitle: "Your starred items")
/// ```
///
/// ## With Accessory
///
/// ```swift
/// NavigationStack {
///     ScrollView {
///         PortalHeaderView()
///     }
///     .portalHeaderDestination(displays: [.title, .accessory])
/// }
/// .portalHeader(
///     title: "Profile",
///     subtitle: "Account settings",
///     displays: [.title, .accessory]
/// ) {
///     Image(systemName: "person.circle")
///         .font(.system(size: 64))
/// }
/// ```
///
/// Available on iOS 16+ and macOS 15+. Earlier iOS versions use UIKit scroll
/// observation; iOS 18+ and macOS use native SwiftUI scroll tracking.
@available(iOS 16.0, macOS 15.0, *)
public struct PortalHeaderView: View {
    @Environment(\.portalHeaderContent) private var config
    @Environment(\.portalHeaderAccessoryView) private var accessoryView
    @Environment(\.accessoryFlowing) private var accessoryFlowing
    @Environment(\.portalHeaderDebugSettings) private var debugSettings

    private let id: String
    private let visibleComponents: Set<PortalHeaderDisplayComponent>?

    /// Creates a flowing header that reads configuration from environment.
    ///
    /// - Parameters:
    ///   - id: Optional identifier to match specific header config (default: "default")
    ///   - displays: Optional override for which components to show in the header (default: shows all)
    public init(id: String = "default", displays: Set<PortalHeaderDisplayComponent>? = nil) {
        self.id = id
        self.visibleComponents = displays
    }

    public var body: some View {
        Group {
            if let config = config, config.id == id {
                headerContent(config: config)
            } else {
                // Fallback when no config is provided
                Text("No flowing header configuration found (expected id: \"\(id)\")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func headerContent(config: PortalHeaderContent) -> some View {
        // visibleComponents controls what shows in the header
        // config.displays controls what flows to nav bar (creates anchors)
        let showComponents = visibleComponents ?? [.title, .accessory]  // Default: show everything
        let flowComponents = config.displays  // What flows to nav bar

        let showAccessory = showComponents.contains(.accessory) && accessoryView != nil
        let showTitle = showComponents.contains(.title)
        let createAccessoryAnchor = flowComponents.contains(.accessory) && accessoryView != nil
        let createTitleAnchor = flowComponents.contains(.title)

        VStack(spacing: showAccessory ? 12 : 8) {
            // Show accessory if in visibleComponents
            // Settled content stays in this hierarchy so parent effects apply.
            if showAccessory, let accessoryView = accessoryView {
                if createAccessoryAnchor {
                    accessoryView
                        .modifier(PortalHeaderSourceVisibility())
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: AccessorySourceHeightKey.self,
                                    value: geo.size.height
                                )
                            }
                        )
                        .overlay(
                            Group {
                                #if DEBUG
                                let sourceStyle = debugSettings.style(for: .source)
                                if !sourceStyle.isEmpty {
                                    PortalHeaderDebugOverlay("Source", color: .blue, showing: sourceStyle)
                                }
                                #endif
                            }
                        )
                        .anchorPreference(key: AnchorKey.self, value: .bounds) { anchor in
                            return [AnchorKeyID(kind: "source", id: config.id, type: "accessory"): anchor]
                        }
                } else {
                    // Not flowing - just show the accessory normally (no transition)
                    accessoryView
                }
            }

            VStack(spacing: 4) {
                // The source and transition use the same title typography.
                if showTitle {
                    if createTitleAnchor {
                        Text(config.title)
                            .font(config.sourceTitleFont)
                            .lineLimit(1)
                            .modifier(PortalHeaderFontMeasurement(font: config.sourceTitleFont,
                                key: AnchorKeyID(kind: "source", id: config.id, type: "title")))
                            .modifier(PortalHeaderTitleTypography())
                            .modifier(PortalHeaderSourceVisibility())
                            .overlay(
                                Group {
                                    #if DEBUG
                                    let sourceStyle = debugSettings.style(for: .source)
                                    if !sourceStyle.isEmpty {
                                        PortalHeaderDebugOverlay("Source", color: .blue, showing: sourceStyle)
                                    }
                                    #endif
                                }
                            )
                            .anchorPreference(key: AnchorKey.self, value: .bounds) { anchor in
                                return [AnchorKeyID(kind: "source", id: config.id, type: "title"): anchor]
                            }
                    } else {
                        // Show title but don't create anchor (not flowing)
                        Text(config.title)
                            .font(config.sourceTitleFont)
                            .modifier(PortalHeaderTitleTypography())
                            .lineLimit(1)

                    }
                }

                Text(config.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .navigationTitle(config.title)
        #if canImport(UIKit)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

// MARK: - Preview
#if DEBUG
@available(iOS 16.0, macOS 15.0, *)
#Preview {
    NavigationStack {
        ScrollView {
            PortalHeaderView()
                .padding(.top, 20)

            ForEach(0..<20) { index in
                Text("Item \(index)")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(8)
                    .padding(.horizontal)
            }
        }
        .portalHeaderDestination()
    }
    .portalHeader(
        title: "Preview Title",
        subtitle: "This is a preview of the flowing header",
        displays: [.title]
    ) {
        Image(systemName: "star.fill")
            .font(.system(size: 64))
            .foregroundStyle(.yellow)
    }
    .portalHeaderDebugOverlays([.border], for: .all)
}
#endif
