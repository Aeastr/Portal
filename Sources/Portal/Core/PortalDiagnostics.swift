#if canImport(UIKit)
import UIKit

#if DEBUG
@available(iOS 16.0, *)
@_spi(PortalExample) @MainActor
public enum PortalTransitionDiagnostics {
    public static func start() { PortalDiagnosticsRecorder.beginRecording() }
    public static func finish() async throws -> URL { try await PortalDiagnosticsRecorder.export() }
}
#endif

/// Internal opt-in, bounded recording for development. File encoding happens on export,
/// rather than on every animation frame. Release builds do not collect events.
@available(iOS 16.0, *)
@MainActor
enum PortalDiagnosticsRecorder {
    #if DEBUG
    private static let capacity = 12_000
    private static var events: [[String: Any]] = []
    private static var next = 0
    private static var recording = false
    private static var started = Date()
    private static var origin = 0.0

    static func beginRecording() {
        events.removeAll(keepingCapacity: true)
        next = 0
        recording = true
        origin = CACurrentMediaTime()
        started = Date()
        events.reserveCapacity(capacity)
    }

    static func export() async throws -> URL {
        // Capture value snapshots and UIKit metadata on the main actor. Ordering,
        // JSON encoding, and disk I/O then run without blocking animation.
        recording = false
        let snapshot = DiagnosticsSnapshot(events: events, next: next, started: started,
                                           system: UIDevice.current.systemVersion,
                                           device: UIDevice.current.model)
        return try await Task.detached(priority: .userInitiated) {
            try snapshot.write()
        }.value
    }
    #endif

    static var isRecording: Bool {
        #if DEBUG
        recording
        #else
        false
        #endif
    }

    static func record(_ event: String, _ fields: @autoclosure () -> [String: Any]) {
        #if DEBUG
        guard recording else { return }
        var row = fields()
        row["event"] = event
        row["time"] = CACurrentMediaTime() - origin
        if events.count < capacity {
            events.append(row)
        } else {
            events[next] = row
            next = (next + 1) % capacity
        }
        #endif
    }

    static func identifier(_ object: AnyObject?) -> String {
        object.map { String(describing: ObjectIdentifier($0)) } ?? "nil"
    }

    static func number(_ value: Double) -> Any { value.isFinite ? value as Any : String(describing: value) }

    static func endpoint(_ endpoint: (any SharedElementEndpoint)?) -> [String: Any] {
        guard let endpoint else { return [:] }
        var scrolls: [[String: String]] = []
        var ancestor = endpoint.anchor.superview
        while let view = ancestor {
            if let scroll = view as? UIScrollView {
                scrolls.append(["id": identifier(scroll), "offset": NSCoder.string(for: scroll.contentOffset),
                                "insets": NSCoder.string(for: scroll.adjustedContentInset)])
            }
            ancestor = view.superview
        }
        let window = endpoint.anchor.window
        return ["windowBounds": NSCoder.string(for: window?.bounds ?? .null),
                "scene": identifier(window?.windowScene), "scrolls": scrolls,
                "safeArea": NSCoder.string(for: window?.safeAreaInsets ?? .zero),
                "id": identifier(endpoint), "role": String(describing: endpoint.role),
                "lastFrame": NSCoder.string(for: endpoint.lastFrame),
                "anchor": view(endpoint.anchor), "hostHidden": endpoint.hostedView.isHidden,
                "hidesWhilePresented": endpoint.hidesWhilePresented]
    }

    static func view(_ view: UIView?) -> [String: Any] {
        guard let view else { return [:] }
        let modelFrame = view.window.map { view.convert(view.bounds, to: $0) } ?? .null
        let visibleFrame: CGRect
        if let visible = view.layer.presentation(), let window = view.window?.layer.presentation() {
            visibleFrame = visible.convert(visible.bounds, to: window)
        } else { visibleFrame = .null }
        return ["id": identifier(view), "class": String(describing: type(of: view)),
                "frame": NSCoder.string(for: view.frame), "bounds": NSCoder.string(for: view.bounds),
                "windowFrame": NSCoder.string(for: modelFrame), "visibleWindowFrame": NSCoder.string(for: visibleFrame),
                "window": identifier(view.window), "superview": identifier(view.superview),
                "hidden": view.isHidden, "alpha": number(Double(view.alpha)),
                "transform": NSCoder.string(for: view.transform)]
    }
}

#if DEBUG
// Events contain immutable JSON values in copy-on-write Swift collections.
// Any erasure prevents synthesized Sendable conformance for this read-only snapshot.
private struct DiagnosticsSnapshot: @unchecked Sendable {
    let events: [[String: Any]]
    let next: Int
    let started: Date
    let system: String
    let device: String

    func write() throws -> URL {
        let ordered = next == 0 ? events : Array(events[next...] + events[..<next])
        let report: [String: Any] = [
            "schema": 1, "implementation": "window-relative-geometry-13",
            "started": ISO8601DateFormatter().string(from: started),
            "system": system, "device": device, "events": ordered
        ]
        // Keep transfers independent while preserving the shared file's name.
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Portal-diagnostics-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("Portal-transition-diagnostics.json")
        do {
            try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
                .write(to: url, options: .atomic)
            return url
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }
}


#endif
#endif
