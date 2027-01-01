import AppKit
import ClipboardCore

final class PanelModel: ObservableObject {
    enum Preview {
        case none
        case text(String)
        case image(NSImage)
    }

    let store: HistoryStore
    @Published private(set) var results: [SearchResult] = []
    @Published private(set) var selectedID: Int64?
    @Published private(set) var preview = Preview.none
    @Published private(set) var editor: EditorModel?
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            refresh()
            select(query.isEmpty ? initialID : results.first?.id)
        }
    }
    /// Set by real mouse movement, so that a panel opening under the pointer does not change the selection.
    var followsMouse = false

    private let thumbnails = NSCache<NSNumber, NSImage>()
    private var previewTask: Task<Void, Never>?

    init(store: HistoryStore) {
        self.store = store
        refresh()
    }

    var selected: HistoryItem? { results.first { $0.id == selectedID }?.item }

    private var initialID: Int64? { (results.first { $0.item.pin == nil } ?? results.first)?.id }

    private func refresh() {
        results = Search.run(query, in: store.items)
    }

    func select(_ id: Int64?) {
        guard id != selectedID else { return }
        selectedID = id
        loadPreview()
    }

    func record(_ content: ClipContent, from application: String?) {
        perform { try store.add(content, from: application) }
        refresh()
    }

    func reset() {
        editor = nil
        query = ""
        refresh()
        select(initialID)
        followsMouse = false
    }

    func clearPreview() {
        editor = nil
        select(nil)
    }

    // MARK: Actions on the list

    func moveSelection(by offset: Int) {
        guard let index = results.firstIndex(where: { $0.id == selectedID }) else { return select(results.first?.id) }
        select(results[min(max(index + offset, 0), results.count - 1)].id)
    }

    func selectFirst() { select(results.first?.id) }
    func selectLast() { select(results.last?.id) }

    func togglePin() {
        guard let id = selectedID else { return }
        var changed = false
        perform { changed = try store.togglePin(id) }
        guard changed else { return NSSound.beep() }
        query = ""
        refresh()
        select(id)
    }

    func deleteSelected() {
        guard let index = results.firstIndex(where: { $0.id == selectedID }) else { return }
        perform { try store.delete(results[index].id) }
        refresh()
        select(results.isEmpty ? nil : results[min(index, results.count - 1)].id)
    }

    /// The item for Command + a pin letter, or Command + 1 to 9 for the first unpinned items.
    func item(forShortcut key: Character) -> Int64? {
        shortcuts.first { $0.value == key }?.key
    }

    var shortcuts: [Int64: Character] {
        var shortcuts: [Int64: Character] = [:]
        var number = 1
        for result in results {
            if let pin = result.item.pin {
                shortcuts[result.id] = pin
            } else if number <= 9 {
                shortcuts[result.id] = Character(String(number))
                number += 1
            }
        }
        return shortcuts
    }

    // MARK: Images

    func startEditing() {
        guard let id = selectedID, case .image(let png)? = content(of: id), let image = ImageCoding.decode(png)
        else { return NSSound.beep() }
        editor = EditorModel(image: image, dpi: ImageCoding.dpi(png))
    }

    func stopEditing() { editor = nil }

    func thumbnail(for id: Int64) -> NSImage? {
        if let image = thumbnails.object(forKey: NSNumber(value: id)) { return image }
        guard case .image(let png)? = content(of: id), let image = ImageCoding.thumbnail(png, maxPixels: 600)
        else { return nil }
        let thumbnail = NSImage(cgImage: image, size: .zero)
        thumbnails.setObject(thumbnail, forKey: NSNumber(value: id))
        return thumbnail
    }

    private func loadPreview() {
        previewTask?.cancel()
        guard let item = selected else { return preview = .none }
        if let text = item.text { return preview = .text(text) }
        preview = thumbnail(for: item.id).map { .image($0) } ?? .none
        guard case .image(let png)? = content(of: item.id) else { return }
        previewTask = Task { @MainActor [weak self] in
            let image = await Task.detached { ImageCoding.thumbnail(png, maxPixels: 2000) }.value
            guard !Task.isCancelled, let self, let image else { return }
            preview = .image(NSImage(cgImage: image, size: .zero))
        }
    }

    func content(of id: Int64) -> ClipContent? {
        var content: ClipContent?
        perform { content = try store.content(of: id) }
        return content
    }

    func moveToTop(_ id: Int64) {
        perform { try store.moveToTop(id) }
    }

    private func perform(_ action: () throws -> Void) {
        do { try action() } catch { NSLog("History database error: %@", "\(error)") }
    }
}
