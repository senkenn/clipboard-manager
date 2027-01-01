import Foundation
import Testing
@testable import ClipboardCore

struct SearchTests {
    let folder = TemporaryFolder()

    private func search(_ query: String, in values: [String]) throws -> [String] {
        let store = try HistoryStore(directory: folder.url)
        for value in values.reversed() { try store.add(text(value)) }
        return Search.run(query, in: store.items).compactMap(\.item.text)
    }

    @Test func ignoresCase() throws {
        #expect(try search("hELLo", in: ["Hello World", "help", "say HELLO"]) == ["Hello World", "say HELLO"])
    }

    @Test func treatsTheWholeInputAsOneString() throws {
        #expect(try search("foo bar", in: ["foo bar", "bar foo", "foo  bar", "xfoo bary"]) == ["foo bar", "xfoo bary"])
    }

    @Test func doesNotTreatTheInputAsAPattern() throws {
        #expect(try search("a.c*", in: ["abc", "a.c*d"]) == ["a.c*d"])
    }

    @Test func findsJapaneseAndTextFarFromTheStart() throws {
        let long = String(repeating: "x", count: 5000) + "東京都"
        #expect(try search("東京", in: [long, "大阪"]) == [long])
    }

    @Test func titleShowsTheMatchedPart() throws {
        let value = "  first\nsecond\tThird"
        let title = RowTitle(text: value, match: value.range(of: "second"))
        #expect(title.before == "first⏎")
        #expect(title.match == "second")
        #expect(title.after == "⇥Third")
    }

    @Test func titleStartsNearAMatchFarFromTheStart() {
        let value = String(repeating: "x", count: 500) + "needle"
        let title = RowTitle(text: value, match: value.range(of: "needle"))
        #expect(title.before == "…" + String(repeating: "x", count: 20))
        #expect(title.match == "needle")
    }
}
