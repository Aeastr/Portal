#if canImport(UIKit)
import UIKit

/// A feathered covering, drawn entirely with public APIs.
/// Its mask follows the capsule and optional caption; no shadow or blur filter.
@MainActor
final class ExampleWheelBackdrop: UIView {
    private let feather = CALayer()
    private var cachedCapsule = CGSize.zero
    private var cachedTitle = CGSize.zero
    private let reach: CGFloat = 90
    private var maskTask: Task<Void, Never>?
    private var maskGeneration = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        feather.magnificationFilter = .linear
        layer.mask = feather
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func update(capsule: CGRect, title: CGRect = .null, expandedCapsule: CGSize,
                expandedTitle: CGSize = .zero, progress: CGFloat, color: UIColor = .systemBackground) {
        // Prepare the fixed expanded outline while collapsed. Rasterization must
        // never block the first interpolated layout or subsequent animation frames.
        // The 90-point feather is low-frequency: one sample per point
        // retains its smooth edge when the layer interpolates the mask. Avoid
        // doing screen-resolution work for a soft covering with no sharp detail.
        let scale: CGFloat = 1
        if expandedCapsule != cachedCapsule || expandedTitle != cachedTitle {
            cachedCapsule = expandedCapsule
            cachedTitle = expandedTitle
            maskGeneration += 1
            let generation = maskGeneration
            let drawing = maskDrawing(capsule: expandedCapsule, title: expandedTitle, scale: scale)
            maskTask?.cancel()
            maskTask = Task { [weak self] in
                let image = await Task.detached(priority: .userInitiated) {
                    drawing.render()
                }.value
                guard !Task.isCancelled, let self, self.maskGeneration == generation else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.feather.contents = image
                self.feather.contentsScale = scale
                CATransaction.commit()
                self.maskTask = nil
            }
        }
        let amount = min(1, max(0, progress))
        isHidden = amount <= 0
        guard amount > 0 else { return }
        frame = capsule.union(title).insetBy(dx: -reach, dy: -reach)
        feather.frame = bounds
        // This replaces both the source's tint and its private blur. Cover nearby
        // text and controls strongly at the center, then feather into the page.
        backgroundColor = color.resolvedColor(with: traitCollection)
            .withAlphaComponent(0.95 * amount)
    }

    private func maskDrawing(capsule: CGSize, title: CGSize, scale: CGFloat) -> MaskDrawing {
        let hasTitle = title.width > 0 && title.height > 0
        let titleSpace = hasTitle ? title.height + 13 : 0
        let pill = CGRect(x: reach, y: reach + titleSpace,
                          width: capsule.width, height: capsule.height)
        let caption = CGRect(x: pill.midX - title.width / 2, y: reach,
                             width: title.width, height: title.height)
        let size = CGSize(width: pill.width + 2 * reach,
                          height: pill.height + titleSpace + 2 * reach)
        let radius = min(pill.width, pill.height) / 2
        let left = pill.minX + radius
        let right = pill.maxX - radius
        let outline: UIBezierPath
        if !hasTitle {
            outline = UIBezierPath(roundedRect: pill, cornerRadius: radius)
        } else if caption.minX <= left || caption.maxX >= right {
            outline = UIBezierPath(roundedRect: pill.union(caption), cornerRadius: radius)
        } else {
            outline = UIBezierPath()
            outline.move(to: CGPoint(x: left, y: pill.minY))
            let slope = (caption.minX - left) / 2
            outline.addCurve(to: CGPoint(x: caption.minX, y: caption.minY),
                             controlPoint1: CGPoint(x: left + slope, y: pill.minY),
                             controlPoint2: CGPoint(x: caption.minX - slope, y: caption.minY))
            outline.addLine(to: CGPoint(x: caption.maxX, y: caption.minY))
            outline.addCurve(to: CGPoint(x: right, y: pill.minY),
                             controlPoint1: CGPoint(x: caption.maxX + slope, y: caption.minY),
                             controlPoint2: CGPoint(x: right - slope, y: pill.minY))
            outline.addArc(withCenter: CGPoint(x: right, y: pill.midY), radius: radius,
                           startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: true)
            outline.addLine(to: CGPoint(x: left, y: pill.maxY))
            outline.addArc(withCenter: CGPoint(x: left, y: pill.midY), radius: radius,
                           startAngle: .pi / 2, endAngle: 3 * .pi / 2, clockwise: true)
            outline.close()
        }
        return MaskDrawing(path: outline.cgPath.copy()!, size: size, scale: scale, reach: reach)
    }

    // The copied path is immutable and owned by this rendering request. Only the
    // resulting image crosses back to the main actor; no view or layer is captured.
    private struct MaskDrawing: @unchecked Sendable {
        let path: CGPath
        let size: CGSize
        let scale: CGFloat
        let reach: CGFloat

        nonisolated func render() -> CGImage? {
            let width = Int(ceil(size.width * scale))
            let height = Int(ceil(size.height * scale))
            guard let context = CGContext(data: nil, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale, y: -scale)
            // Rasterize the outline once. Every remaining operation works on
            // pixels, rather than repeatedly stroking the entire shape.
            context.setFillColor(gray: 1, alpha: 1)
            context.addPath(path)
            context.fillPath()
            guard let data = context.data else { return nil }
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            let rowBytes = context.bytesPerRow
            let limit = width + height
            let distances = UnsafeMutablePointer<Int>.allocate(capacity: width * height)
            defer { distances.deallocate() }

            // Exact squared Euclidean distance transform: nearest filled pixel
            // along columns, followed by the lower envelope of row parabolas.
            // Both stages take linear time in the number of mask pixels.
            var column = 0
            while column < width {
                let x = column
                column += 1
                var distance = limit
                var y = 0
                while y < height {
                    if pixels[y * rowBytes + x * 4 + 3] >= 128 { distance = 0 }
                    else { distance += 1 }
                    distances[y * width + x] = distance * distance
                    y += 1
                }
                distance = limit
                y = height - 1
                while y >= 0 {
                    if pixels[y * rowBytes + x * 4 + 3] >= 128 { distance = 0 }
                    else { distance += 1 }
                    let index = y * width + x
                    distances[index] = min(distances[index], distance * distance)
                    y -= 1
                }
            }
            let radius = reach * scale
            let radiusSquared = Int(ceil(radius * radius))
            let opacity = UnsafeMutablePointer<UInt8>.allocate(capacity: radiusSquared + 1)
            let sites = UnsafeMutablePointer<Int>.allocate(capacity: width)
            let boundaries = UnsafeMutablePointer<Double>.allocate(capacity: width + 1)
            defer { opacity.deallocate(); sites.deallocate(); boundaries.deallocate() }
            var squared = 0
            while squared <= radiusSquared {
                let t = max(0, 1 - sqrt(Double(squared)) / Double(radius))
                opacity[squared] = UInt8((255 * pow(t * t * (3 - 2 * t), 1.2)).rounded())
                squared += 1
            }
            var y = 0
            while y < height {
                let row = y * width
                var last = 0
                sites[0] = 0
                boundaries[0] = -.infinity
                boundaries[1] = .infinity
                var x = 1
                while x < width {
                    var intersection: Double
                    repeat {
                        let previous = sites[last]
                        intersection = Double(distances[row + x] + x * x
                            - distances[row + previous] - previous * previous) / Double(2 * (x - previous))
                        if intersection > boundaries[last] { break }
                        last -= 1
                    } while last >= 0
                    last += 1
                    sites[last] = x
                    boundaries[last] = intersection
                    boundaries[last + 1] = .infinity
                    x += 1
                }
                var nearest = 0
                x = 0
                while x < width {
                    while boundaries[nearest + 1] < Double(x) { nearest += 1 }
                    let dx = x - sites[nearest]
                    let squared = dx * dx + distances[row + sites[nearest]]
                    let alpha = opacity[min(squared, radiusSquared)]
                    let pixel = y * rowBytes + x * 4
                    pixels[pixel] = alpha
                    pixels[pixel + 1] = alpha
                    pixels[pixel + 2] = alpha
                    pixels[pixel + 3] = alpha
                    x += 1
                }
                y += 1
            }
            return context.makeImage()
        }
    }
}
#endif
