import AppKit
@testable import ClipboardCore

final class TemporaryFolder {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("clipboard-tests-\(UUID().uuidString)")
    deinit { try? FileManager.default.removeItem(at: url) }
}

final class TestPasteboard {
    let pasteboard = NSPasteboard(name: .init("clipboard-tests-\(UUID().uuidString)"))
    deinit { pasteboard.releaseGlobally() }
}

func text(_ string: String) -> ClipContent { .text(string, rtf: nil, html: nil) }

/// Every pixel differs from its neighbours.
func noiseImage(width: Int, height: Int) -> CGImage {
    let context = ImageCoding.bitmapContext(width: width, height: height)!
    let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
    var seed: UInt32 = 1
    for index in 0..<(width * height) {
        for channel in 0..<3 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            pixels[index * 4 + channel] = UInt8(seed >> 24)
        }
        pixels[index * 4 + 3] = 255
    }
    return context.makeImage()!
}

func pixels(_ image: CGImage) -> [UInt8] { Array(ImageCoding.rgba(image)!) }
