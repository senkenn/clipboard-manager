import Foundation
import Testing
@testable import ClipboardCore

struct HistoryStoreTests {
    let folder = TemporaryFolder()

    private func texts(_ store: HistoryStore) -> [String] { store.items.compactMap(\.text) }

    @Test func copyingTheSameTextAgainMovesItToTheTop() throws {
        let store = try HistoryStore(directory: folder.url)
        for value in ["a", "b", "c", "a"] { try store.add(text(value)) }
        #expect(texts(store) == ["a", "c", "b"])
        #expect(store.items[0].copies == 2)
    }

    @Test func copyingTheSameImageAgainDoesNotDuplicateIt() throws {
        let store = try HistoryStore(directory: folder.url)
        let image = noiseImage(width: 40, height: 30)
        try store.add(.image(png: ImageCoding.png(image)!))
        try store.add(text("between"))
        try store.add(.image(png: ImageCoding.png(image, dpi: 144)!))
        #expect(store.items.map(\.kind) == [.image(width: 40, height: 30), .text("between")])
    }

    @Test func oldestItemsAreRemovedBeyondTheLimit() throws {
        let store = try HistoryStore(directory: folder.url)
        for index in 0..<1003 { try store.add(text("item \(index)")) }
        #expect(store.items.count == 1000)
        #expect(texts(store).first == "item 1002")
        #expect(texts(store).last == "item 3")
    }

    @Test func pinnedItemsStayOnTopAndSurviveTheLimit() throws {
        let store = try HistoryStore(directory: folder.url, limit: 3)
        for value in ["first", "second", "x"] { try store.add(text(value)) }
        for value in ["first", "second"] {
            try store.togglePin(#require(store.items.first { $0.text == value }).id)
        }
        for index in 0..<10 { try store.add(text("new \(index)")) }
        #expect(texts(store) == ["first", "second", "new 9", "new 8", "new 7"])
        try store.add(text("second"))
        #expect(texts(store) == ["first", "second", "new 9", "new 8", "new 7"])
    }

    @Test func pinLettersAreUniqueStableAndAvoidPanelShortcuts() throws {
        let store = try HistoryStore(directory: folder.url)
        let count = HistoryStore.pinLetters.count
        for index in 0...count { try store.add(text("\(index)")) }
        let ids = store.items.map(\.id)
        for id in ids.prefix(count) { #expect(try store.togglePin(id)) }
        #expect(try !store.togglePin(ids[count]))

        let pins = Dictionary(uniqueKeysWithValues: store.items.compactMap { item in item.pin.map { (item.id, $0) } })
        #expect(Set(pins.values).count == count)
        #expect(Set(pins.values).isDisjoint(with: "aceqvwxyzp"))

        try store.togglePin(ids[0])
        try store.add(text("another"))
        for item in store.items where item.pin != nil { #expect(item.pin == pins[item.id]) }
        try store.togglePin(ids[count])
        #expect(store.items.first { $0.id == ids[count] }?.pin == pins[ids[0]])
    }

    @Test func historyIsRestoredAfterRestart() throws {
        let png = ImageCoding.png(noiseImage(width: 20, height: 10))!
        let rich = ClipContent.text("rich\0\n日本語🎉", rtf: Data("rtf".utf8), html: Data("<b>".utf8))
        var store: HistoryStore? = try HistoryStore(directory: folder.url)
        try store!.add(rich, from: "com.example.app")
        try store!.add(.image(png: png))
        try store!.add(text("pinned"))
        try store!.togglePin(store!.items[0].id)
        try store!.add(text("last"))
        let before = store!.items
        store = nil

        let restored = try HistoryStore(directory: folder.url)
        #expect(restored.items == before)
        #expect(restored.items[0].pin == "b")
        #expect(try restored.content(of: before[2].id) == .image(png: png))
        #expect(try restored.content(of: before[3].id) == rich)
    }

    @Test func deletedTextIsGoneFromTheFile() throws {
        let store = try HistoryStore(directory: folder.url)
        try store.add(text("DELETED-MARKER-41c9"))
        #expect(try savedBytes(folder.url).contains("DELETED-MARKER-41c9"))
        try store.delete(store.items[0].id)
        #expect(store.items.isEmpty)
        #expect(try !savedBytes(folder.url).contains("DELETED-MARKER-41c9"))
    }

    @Test func onlyTheUserCanReadTheFile() throws {
        _ = try HistoryStore(directory: folder.url)
        func mode(_ url: URL) throws -> Int? {
            try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        }
        #expect(try mode(folder.url) == 0o700)
        #expect(try mode(folder.url.appendingPathComponent(HistoryStore.fileName)) == 0o600)
    }
}

func savedBytes(_ folder: URL) throws -> String {
    try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        .map { String(decoding: try Data(contentsOf: $0), as: Unicode.ASCII.self) }.joined()
}
