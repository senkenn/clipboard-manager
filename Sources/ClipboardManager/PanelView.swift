import AppKit
import ClipboardCore
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: PanelModel
    let paste: (Int64) -> Void

    var body: some View {
        Group {
            if let editor = model.editor {
                EditorView(editor: editor)
            } else {
                VStack(spacing: 0) {
                    SearchField(text: $model.query)
                        .frame(height: 22)
                        .padding(10)
                    Divider()
                    GeometryReader { geometry in
                        HStack(spacing: 0) {
                            HistoryList(model: model, paste: paste)
                                .frame(width: geometry.size.width * 0.45)
                            Divider()
                            PreviewPane(model: model)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
    }
}

private struct SearchField: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = FocusedTextField()
        field.placeholderString = "検索"
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 15)
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchField
        init(_ parent: SearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }
    }
}

final class FocusedTextField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.initialFirstResponder = self
        window?.makeFirstResponder(self)
    }
}

private struct HistoryList: View {
    @ObservedObject var model: PanelModel
    let paste: (Int64) -> Void

    var body: some View {
        let shortcuts = model.shortcuts
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.results) { result in
                        HistoryRow(result: result, shortcut: shortcuts[result.id],
                                   isSelected: result.id == model.selectedID, model: model)
                            .contentShape(Rectangle())
                            .onHover { if $0, model.followsMouse { model.select(result.id) } }
                            .onTapGesture { paste(result.id) }
                            .id(result.id)
                    }
                }
                .padding(6)
            }
            .onChange(of: model.selectedID) { _, id in
                if let id, !model.followsMouse { proxy.scrollTo(id) }
            }
        }
    }
}

private struct HistoryRow: View {
    let result: SearchResult
    let shortcut: Character?
    let isSelected: Bool
    let model: PanelModel

    var body: some View {
        HStack(spacing: 6) {
            if result.item.pin != nil {
                Image(systemName: "pin.fill").font(.caption).opacity(0.7)
            }
            if let text = result.item.text {
                title(RowTitle(text: text, match: result.match))
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if let image = model.thumbnail(for: result.id) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 200, maxHeight: 40, alignment: .leading)
            }
            Spacer(minLength: 0)
            if let shortcut {
                Text("⌘\(shortcut.uppercased())")
                    .font(.callout.monospaced())
                    .opacity(0.6)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(minHeight: 24)
        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
    }

    private func title(_ title: RowTitle) -> Text {
        Text(verbatim: title.before) + Text(verbatim: title.match).bold() + Text(verbatim: title.after)
    }
}

private struct PreviewPane: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch model.preview {
            case .none:
                Spacer()
            case .text(let text):
                TextPreview(text: text)
            case .image(let image):
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let item = model.selected {
                Divider()
                details(item)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(10)
            }
        }
    }

    private func details(_ item: HistoryItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let application = item.application {
                Text(verbatim: "アプリ: \(Self.name(of: application))")
            }
            if case .image(let width, let height) = item.kind {
                Text(verbatim: "サイズ: \(width)×\(height)")
            }
            Text(verbatim: "最初のコピー: \(item.firstCopiedAt.formatted(date: .numeric, time: .standard))")
            Text(verbatim: "最後のコピー: \(item.copiedAt.formatted(date: .numeric, time: .standard))")
            Text(verbatim: "コピー回数: \(item.copies)")
        }
    }

    private static func name(of bundleIdentifier: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
            .map { FileManager.default.displayName(atPath: $0.path) } ?? bundleIdentifier
    }
}

private struct TextPreview: NSViewRepresentable {
    let text: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        let textView = scrollView.documentView as! NSTextView
        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 6, height: 10)
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = .labelColor
        context.coordinator.scrollView = scrollView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let textView = scrollView.documentView as! NSTextView
        guard textView.string != text else { return }
        textView.string = text
        textView.scrollToBeginningOfDocument(nil)
    }

    final class Coordinator {
        weak var scrollView: NSScrollView?
        private var observer: NSObjectProtocol?

        init() {
            observer = NotificationCenter.default.addObserver(forName: .scrollPreview, object: nil, queue: .main) {
                [weak self] notification in
                guard let textView = self?.scrollView?.documentView as? NSTextView,
                      let direction = notification.object as? Int else { return }
                direction > 0 ? textView.scrollPageDown(nil) : textView.scrollPageUp(nil)
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }
    }
}
