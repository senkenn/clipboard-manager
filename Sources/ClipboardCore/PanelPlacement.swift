import CoreGraphics

/// All rectangles use AppKit's global coordinates: the origin is at the bottom left.
public enum PanelPlacement {
    public static let gap: CGFloat = 6

    public struct Screen: Sendable {
        public let frame: CGRect
        public let visible: CGRect

        public init(frame: CGRect, visible: CGRect) {
            self.frame = frame
            self.visible = visible
        }
    }

    public static func frame(anchor: CGRect, desired: CGSize, screens: [Screen]) -> CGRect {
        let visible = screen(for: anchor, in: screens)?.visible ?? .zero
        let anchor = clamp(anchor, into: visible)

        let below = CGRect(x: visible.minX, y: visible.minY,
                           width: visible.width, height: anchor.minY - gap - visible.minY)
        let above = CGRect(x: visible.minX, y: anchor.maxY + gap,
                           width: visible.width, height: visible.maxY - anchor.maxY - gap)
        let right = CGRect(x: anchor.maxX + gap, y: visible.minY,
                           width: visible.maxX - anchor.maxX - gap, height: visible.height)
        let left = CGRect(x: visible.minX, y: visible.minY,
                          width: anchor.minX - gap - visible.minX, height: visible.height)
        let regions = [below, above, right, left].filter { $0.width > 0 && $0.height > 0 }

        func fitted(_ region: CGRect) -> CGSize {
            CGSize(width: min(desired.width, region.width), height: min(desired.height, region.height))
        }
        func area(_ size: CGSize) -> CGFloat { size.width * size.height }

        guard let region = regions.first(where: { fitted($0) == desired })
            ?? regions.max(by: { area(fitted($0)) < area(fitted($1)) })
        else { return CGRect(origin: visible.origin, size: desired) }

        let size = fitted(region)
        let x = min(max(anchor.minX, region.minX), region.maxX - size.width)
        let top = min(max(anchor.minY - gap, region.minY + size.height), region.maxY)
        return CGRect(x: x, y: top - size.height, width: size.width, height: size.height)
    }

    private static func screen(for anchor: CGRect, in screens: [Screen]) -> Screen? {
        let topLeftPixel = CGPoint(x: anchor.minX + 0.5, y: anchor.maxY - 0.5)
        func distance(_ frame: CGRect) -> CGFloat {
            let dx = max(frame.minX - topLeftPixel.x, 0, topLeftPixel.x - frame.maxX)
            let dy = max(frame.minY - topLeftPixel.y, 0, topLeftPixel.y - frame.maxY)
            return dx * dx + dy * dy
        }
        return screens.min(by: { distance($0.frame) < distance($1.frame) })
    }

    private static func clamp(_ anchor: CGRect, into visible: CGRect) -> CGRect {
        let x = min(max(anchor.minX, visible.minX), visible.maxX)
        let y = min(max(anchor.minY, visible.minY), visible.maxY)
        let maxX = min(max(anchor.maxX, visible.minX), visible.maxX)
        let maxY = min(max(anchor.maxY, visible.minY), visible.maxY)
        return CGRect(x: x, y: y, width: maxX - x, height: maxY - y)
    }
}
