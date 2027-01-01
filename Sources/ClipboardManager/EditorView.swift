import AppKit
import ClipboardCore
import SwiftUI

struct EditorView: View {
    @ObservedObject var editor: EditorModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(Tool.allCases, id: \.self) { tool in
                    Button { editor.tool = tool } label: {
                        Label("\(tool.rawValue + 1) \(tool.title)", systemImage: tool.symbol)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .foregroundStyle(editor.tool == tool ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                            .background(editor.tool == tool ? Color.accentColor : .clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                }
            }
            .lineLimit(1)
            .padding(8)
            Divider()
            Canvas(editor: editor)
                .padding(10)
            Divider()
            Text("⌘↩ 貼り付け　⌘Z 取り消し　クリック・Tab 選択　矢印キー 移動　⇧矢印キー サイズ変更　Esc 一覧に戻る")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(8)
        }
    }
}

private extension Tool {
    var title: String {
        switch self {
        case .rectangle: "矩形"
        case .arrow: "矢印"
        case .text: "文字"
        case .mosaic: "モザイク"
        case .pen: "ペン"
        case .highlighter: "蛍光ペン"
        case .crop: "切り抜き"
        }
    }

    var symbol: String {
        switch self {
        case .rectangle: "rectangle"
        case .arrow: "arrow.up.right"
        case .text: "textformat"
        case .mosaic: "square.grid.3x3.fill"
        case .pen: "pencil"
        case .highlighter: "highlighter"
        case .crop: "crop"
        }
    }
}

private struct Canvas: NSViewRepresentable {
    @ObservedObject var editor: EditorModel

    func makeNSView(context: Context) -> CanvasView { CanvasView(editor: editor) }

    func updateNSView(_ view: CanvasView, context: Context) { view.refresh() }
}

private final class CanvasView: NSView, NSTextFieldDelegate {
    private enum Drag {
        case drawing(from: CGPoint, points: [CGPoint])
        case moving(ClipboardCore.Shape, from: CGPoint)
        case resizing(ClipboardCore.Shape, handle: Int)
    }

    private let editor: EditorModel
    private var drag: Drag?
    private var draft: ClipboardCore.Shape?
    private var draftCrop: CGRect?
    private var didMove = false
    private var textField: NSTextField?

    init(editor: EditorModel) {
        self.editor = editor
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        refresh()
    }

    func refresh() {
        needsDisplay = true
        updateTextField()
    }

    // MARK: Coordinates

    private var imageFrame: CGRect {
        let size = editor.document.size
        let scale = min(bounds.width / size.width, bounds.height / size.height, 1)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: (bounds.width - fitted.width) / 2, y: (bounds.height - fitted.height) / 2,
                      width: fitted.width, height: fitted.height)
    }

    private var scale: CGFloat { max(imageFrame.width / editor.document.size.width, 0.0001) }

    private func toView(_ point: CGPoint) -> CGPoint {
        CGPoint(x: imageFrame.minX + point.x * scale, y: imageFrame.minY + point.y * scale)
    }

    private func toView(_ rect: CGRect) -> CGRect {
        CGRect(toView(rect.origin), toView(CGPoint(x: rect.maxX, y: rect.maxY)))
    }

    private func imagePoint(_ event: NSEvent) -> CGPoint {
        let point = convert(event.locationInWindow, from: nil)
        let size = editor.document.size
        return CGPoint(x: min(max((point.x - imageFrame.minX) / scale, 0), size.width),
                       y: min(max((point.y - imageFrame.minY) / scale, 0), size.height))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        var image = editor.image
        if let draft {
            var document = editor.document
            document.add(draft)
            image = document.renderedUncropped() ?? image
        }
        context.interpolationQuality = .high
        context.saveGState()
        context.translateBy(x: imageFrame.minX, y: imageFrame.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: imageFrame.size))
        context.restoreGState()

        if let crop = (draftCrop ?? editor.document.crop).map(toView) {
            context.setFillColor(NSColor.black.withAlphaComponent(0.55).cgColor)
            context.addRect(imageFrame)
            context.addRect(crop)
            context.fillPath(using: .evenOdd)
            context.setStrokeColor(NSColor.white.cgColor)
            context.stroke(crop, width: 1)
        }
        if let selection = editor.selection {
            for handle in editor.document.shapes[selection].handles.map(toView) {
                let knob = CGRect(x: handle.x - 4, y: handle.y - 4, width: 8, height: 8)
                context.setFillColor(NSColor.white.cgColor)
                context.fillEllipse(in: knob)
                context.setStrokeColor(NSColor.controlAccentColor.cgColor)
                context.setLineWidth(2)
                context.strokeEllipse(in: knob)
            }
        }
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        editor.commitText()
        let point = imagePoint(event)
        didMove = false
        drag = .drawing(from: point, points: [point])
        guard let selection = editor.selection else { return }
        let shape = editor.document.shapes[selection]
        if let handle = shape.handles.firstIndex(where: { hypot($0.x - point.x, $0.y - point.y) <= 8 / scale }) {
            drag = .resizing(shape, handle: handle)
        } else if editor.document.shape(at: point, tolerance: 6 / scale) == selection {
            drag = .moving(shape, from: point)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let point = imagePoint(event)
        if !didMove {
            didMove = true
            if case .drawing? = drag { editor.selection = nil } else { editor.beginChange() }
        }
        switch drag {
        case .moving(let shape, let start)?:
            editor.replaceSelected(with: shape.moved(by: CGVector(dx: point.x - start.x, dy: point.y - start.y)))
        case .resizing(let shape, let handle)?:
            editor.replaceSelected(with: shape.resized(handle: handle, to: point))
        case .drawing(let start, let previous)?:
            let points = previous + [point]
            drag = .drawing(from: start, points: points)
            switch editor.tool {
            case .rectangle: draft = .rectangle(CGRect(start, point))
            case .arrow: draft = .arrow(from: start, to: point)
            case .mosaic: draft = .mosaic(CGRect(start, point))
            case .pen: draft = .pen(points)
            case .highlighter: draft = .highlighter(points)
            case .crop: draftCrop = CGRect(start, point)
            case .text: break
            }
            needsDisplay = true
        case nil: break
        }
    }

    override func mouseUp(with event: NSEvent) {
        let finished = (drag: drag, draft: draft, crop: draftCrop)
        drag = nil
        draft = nil
        draftCrop = nil
        needsDisplay = true
        if let draft = finished.draft { return editor.add(draft) }
        if let crop = finished.crop { return editor.crop(to: crop) }
        guard !didMove || editor.tool == .text, case .drawing(let point, _)? = finished.drag else { return }
        editor.selection = editor.document.shape(at: point, tolerance: 6 / scale)
        if editor.selection == nil, editor.tool == .text { editor.textEntry = .init(origin: point) }
    }

    // MARK: Text entry

    private func updateTextField() {
        guard let entry = editor.textEntry else {
            guard let field = textField else { return }
            textField = nil
            field.removeFromSuperview()
            window?.makeFirstResponder(self)
            return
        }
        let origin = toView(entry.origin)
        let font = NSFont.boldSystemFont(ofSize: editor.document.defaultFontSize * scale)
        let field = textField ?? FocusedTextField()
        field.font = font
        field.frame = CGRect(x: origin.x - 2, y: origin.y, width: max(bounds.maxX - origin.x, 80),
                             height: ceil(font.boundingRectForFont.height))
        guard textField == nil else { return }
        textField = field
        field.textColor = .systemRed
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.cell?.isScrollable = true
        field.delegate = self
        addSubview(field)
    }

    func controlTextDidChange(_ notification: Notification) {
        editor.textEntry?.string = textField?.stringValue ?? ""
    }
}
