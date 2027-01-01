import Foundation

public struct SearchResult: Identifiable, Equatable {
    public let item: HistoryItem
    public let match: Range<String.Index>?
    public var id: Int64 { item.id }
}

public enum Search {
    public static func run(_ query: String, in items: [HistoryItem]) -> [SearchResult] {
        guard !query.isEmpty else { return items.map { SearchResult(item: $0, match: nil) } }
        return items.compactMap { item in
            item.text?.range(of: query, options: .caseInsensitive).map { SearchResult(item: item, match: $0) }
        }
    }
}

/// A single list row: the text on one line, split around the match.
public struct RowTitle: Equatable {
    public let before: String
    public let match: String
    public let after: String

    static let maxLength = 1000
    static let contextBeforeMatch = 20

    public init(text: String, match range: Range<String.Index>?) {
        guard let range else {
            before = Self.oneLine(text.drop(while: \.isWhitespace).prefix(Self.maxLength))
            match = ""
            after = ""
            return
        }
        let start = text.index(range.lowerBound, offsetBy: -Self.contextBeforeMatch, limitedBy: text.startIndex)
            ?? text.startIndex
        let head = text[start..<range.lowerBound]
        before = start == text.startIndex ? Self.oneLine(head.drop(while: \.isWhitespace)) : "…" + Self.oneLine(head)
        match = Self.oneLine(text[range])
        after = Self.oneLine(text[range.upperBound...].prefix(Self.maxLength))
    }

    private static func oneLine(_ text: Substring) -> String {
        String(text.map { $0.isNewline ? "⏎" : $0 == "\t" ? "⇥" : $0 })
    }
}
