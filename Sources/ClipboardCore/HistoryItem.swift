import CryptoKit
import Foundation

public struct HistoryItem: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case text(String)
        case image(width: Int, height: Int)
    }

    public let id: Int64
    public let kind: Kind
    public let copiedAt: Date
    public let firstCopiedAt: Date
    public let copies: Int
    public let application: String?
    public let pin: Character?

    public var text: String? {
        if case .text(let text) = kind { text } else { nil }
    }
}

/// What gets recorded from, and written back to, the pasteboard.
public enum ClipContent: Equatable, Sendable {
    case text(String, rtf: Data?, html: Data?)
    case image(png: Data)

    func digest() -> Data? {
        switch self {
        case .text(let text, _, _):
            return Data(SHA256.hash(data: Data(text.utf8)))
        case .image(let png):
            guard let image = ImageCoding.decode(png), let pixels = ImageCoding.rgba(image) else { return nil }
            var hash = SHA256()
            hash.update(data: Data("\(image.width)x\(image.height)".utf8))
            hash.update(data: pixels)
            return Data(hash.finalize())
        }
    }
}
