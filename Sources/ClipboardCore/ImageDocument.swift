import AppKit

public enum Tool: Int, CaseIterable, Sendable {
    case rectangle, arrow, text, mosaic, pen, highlighter, crop
}

/// Points are in image pixels with the origin at the top left.
public enum Shape: Equatable, Sendable {
    case rectangle(CGRect)
    case arrow(from: CGPoint, to: CGPoint)
    case text(String, origin: CGPoint, fontSize: CGFloat)
    case mosaic(CGRect)
    case pen([CGPoint])
    case highlighter([CGPoint])

    public var isSelectable: Bool {
        switch self {
        case .rectangle, .arrow, .text: true
        case .mosaic, .pen, .highlighter: false
        }
    }

    public var handles: [CGPoint] {
        switch self {
        case .rectangle(let rect):
            [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
             CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
        case .arrow(let from, let to): [from, to]
        case .text: [CGPoint(x: bounds.maxX, y: bounds.maxY)]
        case .mosaic, .pen, .highlighter: []
        }
    }

    public var bounds: CGRect {
        switch self {
        case .rectangle(let rect), .mosaic(let rect): rect
        case .arrow(let from, let to): CGRect(from, to)
        case .text(let string, let origin, let fontSize):
            CGRect(origin: origin, size: Shape.attributed(string, fontSize: fontSize).size())
        case .pen(let points), .highlighter(let points):
            points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        }
    }

    public func moved(by delta: CGVector) -> Shape {
        func move(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + delta.dx, y: point.y + delta.dy) }
        return switch self {
        case .rectangle(let rect): .rectangle(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        case .mosaic(let rect): .mosaic(rect.offsetBy(dx: delta.dx, dy: delta.dy))
        case .arrow(let from, let to): .arrow(from: move(from), to: move(to))
        case .text(let string, let origin, let size): .text(string, origin: move(origin), fontSize: size)
        case .pen(let points): .pen(points.map(move))
        case .highlighter(let points): .highlighter(points.map(move))
        }
    }

    public func resized(handle: Int, to point: CGPoint) -> Shape {
        switch self {
        case .rectangle:
            return .rectangle(CGRect(handles[(handle + 2) % 4], point))
        case .arrow(let from, let to):
            return handle == 0 ? .arrow(from: point, to: to) : .arrow(from: from, to: point)
        case .text(let string, let origin, let size):
            let scale = (point.y - origin.y) / max(bounds.height, 1)
            return .text(string, origin: origin, fontSize: max(8, size * scale))
        case .mosaic, .pen, .highlighter:
            return self
        }
    }

    func contains(_ point: CGPoint, tolerance: CGFloat) -> Bool {
        switch self {
        case .rectangle(let rect):
            return rect.insetBy(dx: -tolerance, dy: -tolerance).contains(point)
                && !rect.insetBy(dx: tolerance, dy: tolerance).contains(point)
        case .arrow(let from, let to):
            let length = max(hypot(to.x - from.x, to.y - from.y), 1)
            let along = ((point.x - from.x) * (to.x - from.x) + (point.y - from.y) * (to.y - from.y)) / length
            let clamped = min(max(along, 0), length) / length
            let nearest = CGPoint(x: from.x + (to.x - from.x) * clamped, y: from.y + (to.y - from.y) * clamped)
            return hypot(point.x - nearest.x, point.y - nearest.y) <= tolerance
        case .text:
            return bounds.contains(point)
        case .mosaic, .pen, .highlighter:
            return false
        }
    }

    static func attributed(_ string: String, fontSize: CGFloat) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [
            .font: NSFont.boldSystemFont(ofSize: fontSize), .foregroundColor: NSColor.systemRed,
        ])
    }
}

extension CGRect {
    public init(_ a: CGPoint, _ b: CGPoint) {
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}

public struct ImageDocument {
    struct State: Equatable {
        var shapes: [Shape] = []
        var crop: CGRect?
    }

    public let base: CGImage
    private var state = State()
    private var undoStack: [State] = []

    public init(base: CGImage) { self.base = base }

    public var size: CGSize { CGSize(width: base.width, height: base.height) }
    public var shapes: [Shape] { state.shapes }
    public var crop: CGRect? { state.crop }
    public var strokeWidth: CGFloat { max(3, max(size.width, size.height) / 300) }
    public var defaultFontSize: CGFloat { strokeWidth * 8 }
    public var mosaicCell: Int { Int(max(20, min(size.width, size.height) / 40)) }

    /// Saves the current state so that everything changed after this call is undone at once.
    public mutating func checkpoint() { undoStack.append(state) }

    public mutating func undo() {
        while let previous = undoStack.popLast() {
            guard previous != state else { continue }
            state = previous
            return
        }
    }

    @discardableResult
    public mutating func add(_ shape: Shape) -> Int {
        state.shapes.append(shape)
        return state.shapes.count - 1
    }

    public mutating func replace(_ index: Int, with shape: Shape) { state.shapes[index] = shape }

    public mutating func setCrop(_ rect: CGRect) {
        let rect = rect.integral.intersection(CGRect(origin: .zero, size: size))
        guard rect.width >= 1, rect.height >= 1 else { return }
        state.crop = rect
    }

    public func shape(at point: CGPoint, tolerance: CGFloat) -> Int? {
        shapes.indices.last { shapes[$0].contains(point, tolerance: tolerance) }
    }

    public func rendered() -> CGImage? {
        guard let image = renderedUncropped() else { return nil }
        return crop.map { image.cropping(to: $0) } ?? image
    }

    public func renderedUncropped() -> CGImage? {
        guard let context = ImageCoding.bitmapContext(width: base.width, height: base.height) else { return nil }
        context.draw(base, in: CGRect(origin: .zero, size: size))
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        for shape in shapes { draw(shape, in: context) }
        return context.makeImage()
    }

    private func draw(_ shape: Shape, in context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }
        context.setStrokeColor(NSColor.systemRed.cgColor)
        context.setFillColor(NSColor.systemRed.cgColor)
        context.setLineWidth(strokeWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        switch shape {
        case .rectangle(let rect):
            context.stroke(rect)
        case .arrow(let from, let to):
            drawArrow(from: from, to: to, in: context)
        case .text(let string, let origin, let fontSize):
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            Shape.attributed(string, fontSize: fontSize).draw(at: origin)
            NSGraphicsContext.restoreGraphicsState()
        case .mosaic(let rect):
            pixelate(rect, in: context)
        case .pen(let points):
            context.addLines(between: points)
            context.strokePath()
        case .highlighter(let points):
            context.setBlendMode(.multiply)
            context.setStrokeColor(CGColor(srgbRed: 1, green: 0.92, blue: 0.2, alpha: 1))
            context.setLineWidth(strokeWidth * 6)
            context.setLineCap(.butt)
            context.addLines(between: points)
            context.strokePath()
        }
    }

    private func drawArrow(from: CGPoint, to: CGPoint, in context: CGContext) {
        let length = hypot(to.x - from.x, to.y - from.y)
        guard length > 0 else { return }
        let head = min(strokeWidth * 5, length)
        let (ux, uy) = ((to.x - from.x) / length, (to.y - from.y) / length)
        let neck = CGPoint(x: to.x - ux * head, y: to.y - uy * head)
        context.move(to: from)
        context.addLine(to: neck)
        context.strokePath()
        context.move(to: to)
        context.addLine(to: CGPoint(x: neck.x - uy * head / 2, y: neck.y + ux * head / 2))
        context.addLine(to: CGPoint(x: neck.x + uy * head / 2, y: neck.y - ux * head / 2))
        context.closePath()
        context.fillPath()
    }

    private func pixelate(_ rect: CGRect, in context: CGContext) {
        let rect = rect.integral.intersection(CGRect(origin: .zero, size: size))
        guard !rect.isEmpty, let data = context.data else { return }
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        let stride = context.bytesPerRow

        // Every cell is at least `mosaicCell` wide, so no thin edge cell keeps original pixels.
        func edges(_ start: CGFloat, _ length: CGFloat) -> [Int] {
            let count = max(1, Int(length) / mosaicCell)
            return (0...count).map { Int(start) + Int(length) * $0 / count }
        }
        let xs = edges(rect.minX, rect.width), ys = edges(rect.minY, rect.height)
        for (top, bottom) in zip(ys, ys.dropFirst()) {
            for (left, right) in zip(xs, xs.dropFirst()) {
                var sum = (0, 0, 0, 0)
                for y in top..<bottom {
                    for x in left..<right {
                        let pixel = pixels + y * stride + x * 4
                        sum = (sum.0 + Int(pixel[0]), sum.1 + Int(pixel[1]),
                               sum.2 + Int(pixel[2]), sum.3 + Int(pixel[3]))
                    }
                }
                let count = (bottom - top) * (right - left)
                let average = (UInt8(sum.0 / count), UInt8(sum.1 / count), UInt8(sum.2 / count), UInt8(sum.3 / count))
                for y in top..<bottom {
                    for x in left..<right {
                        let pixel = pixels + y * stride + x * 4
                        (pixel[0], pixel[1], pixel[2], pixel[3]) = average
                    }
                }
            }
        }
    }
}
