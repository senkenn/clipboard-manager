import AppKit
import ClipboardCore

final class EditorModel: ObservableObject {
    struct TextEntry {
        let origin: CGPoint
        var string = ""
    }

    @Published private(set) var document: ImageDocument {
        didSet { if let rendered = document.renderedUncropped() { image = rendered } }
    }
    private(set) var image: CGImage
    @Published var tool = Tool.rectangle
    @Published var selection: Int?
    @Published var textEntry: TextEntry?
    private let dpi: Double?

    init(image: CGImage, dpi: Double?) {
        document = ImageDocument(base: image)
        self.image = image
        self.dpi = dpi
    }

    func output() -> Data? {
        document.rendered().flatMap { ImageCoding.png($0, dpi: dpi) }
    }

    func undo() {
        selection = nil
        document.undo()
    }

    func beginChange() { document.checkpoint() }

    func add(_ shape: Shape) {
        document.checkpoint()
        let index = document.add(shape)
        selection = shape.isSelectable ? index : nil
    }

    func replaceSelected(with shape: Shape) {
        guard let selection else { return }
        document.replace(selection, with: shape)
    }

    func crop(to rect: CGRect) {
        document.checkpoint()
        document.setCrop(rect)
    }

    func commitText() {
        guard let entry = textEntry else { return }
        textEntry = nil
        guard !entry.string.isEmpty else { return }
        add(.text(entry.string, origin: entry.origin, fontSize: document.defaultFontSize))
    }

    func cancelText() { textEntry = nil }

    // MARK: Keyboard

    func selectNext() {
        let selectable = document.shapes.indices.filter { document.shapes[$0].isSelectable }
        selection = selectable.first { $0 > selection ?? -1 } ?? selectable.first
    }

    func nudge(dx: CGFloat, dy: CGFloat, resize: Bool) {
        guard let selection else { return }
        let step = document.strokeWidth * 2
        let shape = document.shapes[selection]
        document.checkpoint()
        guard resize else {
            return document.replace(selection, with: shape.moved(by: CGVector(dx: dx * step, dy: dy * step)))
        }
        let index = shape.handles.count == 4 ? 2 : shape.handles.count - 1
        let handle = shape.handles[index]
        let isText = shape.handles.count == 1
        let point = CGPoint(x: handle.x + dx * step, y: handle.y + (isText ? dx + dy : dy) * step)
        document.replace(selection, with: shape.resized(handle: index, to: point))
    }
}
