import CoreGraphics
import Foundation
import Testing
@testable import ClipboardCore

struct ImageDocumentTests {
    @Test func mosaicLeavesNoOriginalPixels() throws {
        let base = noiseImage(width: 200, height: 160)
        var document = ImageDocument(base: base)
        let area = CGRect(x: 30, y: 20, width: 101, height: 63)
        document.add(.mosaic(area))
        let output = try #require(document.rendered()); let png = try #require(ImageCoding.png(output))
        let before = pixels(base), after = pixels(try #require(ImageCoding.decode(png)))

        var colors: [[UInt8]: Int] = [:]
        for y in 0..<160 {
            for x in 0..<200 {
                let offset = (y * 200 + x) * 4
                if area.contains(CGPoint(x: x, y: y)) {
                    colors[Array(after[offset..<offset + 4]), default: 0] += 1
                } else if after[offset..<offset + 4] != before[offset..<offset + 4] {
                    Issue.record("pixel outside the mosaic changed at \(x),\(y)")
                }
            }
        }
        #expect(colors.count <= 15)
        #expect(colors.values.allSatisfy { $0 >= 400 })
    }

    @Test func mosaicDoesNotDependOnPixelArrangementInsideACell() throws {
        func solidAverage(_ flip: Bool) -> [UInt8] {
            let context = ImageCoding.bitmapContext(width: 20, height: 20)!
            let data = context.data!.assumingMemoryBound(to: UInt8.self)
            for index in 0..<400 {
                let value: UInt8 = (index % 2 == 0) != flip ? 200 : 100
                for channel in 0..<3 { data[index * 4 + channel] = value }
                data[index * 4 + 3] = 255
            }
            var document = ImageDocument(base: context.makeImage()!)
            document.add(.mosaic(CGRect(x: 0, y: 0, width: 20, height: 20)))
            return pixels(document.rendered()!)
        }
        #expect(solidAverage(false) == solidAverage(true))
        #expect(solidAverage(false)[0] == 150)
    }

    @Test func cropGivesTheSelectedSizeAndPixels() throws {
        let base = noiseImage(width: 120, height: 90)
        var document = ImageDocument(base: base)
        document.setCrop(CGRect(x: 10, y: 15, width: 50, height: 40))
        let image = try #require(document.rendered())
        #expect((image.width, image.height) == (50, 40))
        #expect(Array(pixels(image)[0..<4]) == Array(pixels(base)[((15 * 120 + 10) * 4)...].prefix(4)))

        document.setCrop(CGRect(x: 100, y: 80, width: 500, height: 500))
        let clipped = try #require(document.rendered())
        #expect((clipped.width, clipped.height) == (20, 10))
    }

    @Test func undoGoesBackOneChangeAtATime() {
        var document = ImageDocument(base: noiseImage(width: 50, height: 50))
        let original = pixels(document.rendered()!)
        document.checkpoint()
        let index = document.add(.rectangle(CGRect(x: 5, y: 5, width: 20, height: 20)))
        document.checkpoint()
        document.replace(index, with: document.shapes[index].moved(by: CGVector(dx: 10, dy: 0)))
        document.checkpoint()
        document.setCrop(CGRect(x: 0, y: 0, width: 10, height: 10))

        document.undo()
        #expect(document.crop == nil)
        document.undo()
        #expect(document.shapes == [.rectangle(CGRect(x: 5, y: 5, width: 20, height: 20))])
        document.undo()
        #expect(pixels(document.rendered()!) == original)
        document.undo()
        #expect(document.shapes.isEmpty)
    }

    @Test func shapesMoveAndResize() {
        let rectangle = Shape.rectangle(CGRect(x: 10, y: 10, width: 20, height: 20))
        #expect(rectangle.resized(handle: 2, to: CGPoint(x: 50, y: 40))
            == .rectangle(CGRect(x: 10, y: 10, width: 40, height: 30)))
        #expect(rectangle.resized(handle: 0, to: CGPoint(x: 5, y: 0))
            == .rectangle(CGRect(x: 5, y: 0, width: 25, height: 30)))

        let arrow = Shape.arrow(from: .zero, to: CGPoint(x: 10, y: 0))
        #expect(arrow.moved(by: CGVector(dx: 1, dy: 2))
            == .arrow(from: CGPoint(x: 1, y: 2), to: CGPoint(x: 11, y: 2)))
        #expect(arrow.resized(handle: 1, to: CGPoint(x: 0, y: 9)) == .arrow(from: .zero, to: CGPoint(x: 0, y: 9)))

        let label = Shape.text("文字", origin: CGPoint(x: 5, y: 5), fontSize: 20)
        let doubled = label.resized(handle: 0, to: CGPoint(x: 0, y: 5 + label.bounds.height * 2))
        #expect(doubled == .text("文字", origin: CGPoint(x: 5, y: 5), fontSize: 40))
    }

    @Test func clickingFindsTheTopmostSelectableShape() {
        var document = ImageDocument(base: noiseImage(width: 100, height: 100))
        document.add(.rectangle(CGRect(x: 10, y: 10, width: 50, height: 50)))
        document.add(.arrow(from: CGPoint(x: 0, y: 30), to: CGPoint(x: 90, y: 30)))
        document.add(.mosaic(CGRect(x: 0, y: 0, width: 100, height: 100)))
        #expect(document.shape(at: CGPoint(x: 10, y: 50), tolerance: 3) == 0)
        #expect(document.shape(at: CGPoint(x: 30, y: 31), tolerance: 3) == 1)
        #expect(document.shape(at: CGPoint(x: 30, y: 45), tolerance: 3) == nil)
    }
}
