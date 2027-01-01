import AppKit
import Carbon.HIToolbox
import ClipboardCore
import SwiftUI

final class Panel: NSPanel {
    var onKeyDown: (NSEvent) -> Bool = { _ in false }
    var onMouseMoved: () -> Void = {}
    var onResignKey: () -> Void = {}

    override var canBecomeKey: Bool { true }

    private var isComposing: Bool { (firstResponder as? NSTextInputClient)?.hasMarkedText() ?? false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, !isComposing, onKeyDown(event) { return true }
        return super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !isComposing, onKeyDown(event) { return }
        if event.type == .mouseMoved { onMouseMoved() }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        onResignKey()
    }
}

final class PanelController {
    private static let listSize = CGSize(width: 760, height: 440)
    private static let editorSize = CGSize(width: 1100, height: 760)

    private let model: PanelModel
    private let monitor: PasteboardMonitor
    private let panel: Panel
    private var target: NSRunningApplication?
    private var anchor = CGRect.zero

    init(model: PanelModel, monitor: PasteboardMonitor) {
        self.model = model
        self.monitor = monitor
        panel = Panel(contentRect: CGRect(origin: .zero, size: Self.listSize),
                      styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.auxiliary, .stationary, .moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.acceptsMouseMovedEvents = true
        panel.animationBehavior = .none
        let host = NSHostingView(rootView: PanelView(model: model, paste: { [weak self] in self?.paste($0) }))
        host.sizingOptions = []
        panel.contentView = host

        panel.onKeyDown = { [weak self] in self?.handle($0) ?? false }
        panel.onMouseMoved = { [weak model] in model?.followsMouse = true }
        panel.onResignKey = { [weak self] in
            guard let self, self.model.editor == nil else { return }
            close()
        }
    }

    func toggle() {
        panel.isVisible ? close() : open()
    }

    private func open() {
        monitor.poll()
        target = NSWorkspace.shared.frontmostApplication
        anchor = CaretLocator.anchor()
        model.reset()
        place(Self.listSize)
        panel.makeFirstResponder(panel.initialFirstResponder)
        panel.makeKeyAndOrderFront(nil)
    }

    private func close() {
        guard panel.isVisible else { return }
        (panel.firstResponder as? NSTextView)?.inputContext?.discardMarkedText()
        panel.makeFirstResponder(nil)
        panel.orderOut(nil)
        model.clearPreview()
    }

    private func place(_ size: CGSize) {
        let frame = PanelPlacement.frame(anchor: anchor, desired: size,
                                         screens: NSScreen.screens.map { .init(frame: $0.frame, visible: $0.visibleFrame) })
        panel.setFrame(frame, display: true)
    }

    private func paste(_ id: Int64) {
        guard let content = model.content(of: id) else { return }
        model.moveToTop(id)
        deliver(content)
    }

    private func deliver(_ content: ClipContent) {
        PasteboardAccess.write(content, to: .general)
        monitor.skipCurrentContent()
        close()
        Paster.paste(into: target)
    }

    // MARK: Keys

    private func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if let editor = model.editor { return handle(event, flags, in: editor) }
        if [kVK_DownArrow, kVK_UpArrow, kVK_PageDown, kVK_PageUp].contains(Int(event.keyCode)) {
            model.followsMouse = false
        }

        let character = event.charactersIgnoringModifiers?.lowercased().first
        switch (Int(event.keyCode), flags) {
        case (kVK_Return, _), (kVK_ANSI_KeypadEnter, _):
            if let id = model.selectedID { paste(id) }
        case (kVK_Escape, _): close()
        case (kVK_DownArrow, []): model.moveSelection(by: 1)
        case (kVK_UpArrow, []): model.moveSelection(by: -1)
        case (kVK_DownArrow, [.shift]): NotificationCenter.default.post(name: .scrollPreview, object: 1)
        case (kVK_UpArrow, [.shift]): NotificationCenter.default.post(name: .scrollPreview, object: -1)
        case (kVK_DownArrow, [.command]), (kVK_DownArrow, [.option]), (kVK_PageDown, []): model.selectLast()
        case (kVK_UpArrow, [.command]), (kVK_UpArrow, [.option]), (kVK_PageUp, []): model.selectFirst()
        case (kVK_Delete, [.option]): model.deleteSelected()
        case (kVK_ANSI_P, [.option]): model.togglePin()
        case (kVK_ANSI_N, [.control]), (kVK_ANSI_J, [.control]): model.moveSelection(by: 1)
        case (kVK_ANSI_P, [.control]), (kVK_ANSI_K, [.control]): model.moveSelection(by: -1)
        case (kVK_ANSI_U, [.control]): model.query = ""
        case (kVK_ANSI_E, [.command]): openEditor()
        case (_, [.command]):
            guard let character, let id = model.item(forShortcut: character) else { return false }
            paste(id)
        default: return false
        }
        return true
    }

    private func openEditor() {
        model.startEditing()
        if model.editor != nil { place(Self.editorSize) }
    }

    private func handle(_ event: NSEvent, _ flags: NSEvent.ModifierFlags, in editor: EditorModel) -> Bool {
        let keyCode = Int(event.keyCode)
        let isReturn = keyCode == kVK_Return || keyCode == kVK_ANSI_KeypadEnter
        if flags == [.command], isReturn {
            finishEditing(editor)
            return true
        }
        if editor.textEntry != nil {
            if isReturn {
                editor.commitText()
            } else if keyCode == kVK_Escape {
                editor.cancelText()
            } else {
                return false
            }
            return true
        }
        let resize = flags.contains(.shift)
        switch keyCode {
        case kVK_Escape where editor.selection != nil: editor.selection = nil
        case kVK_Escape:
            model.stopEditing()
            place(Self.listSize)
        case kVK_Tab: editor.selectNext()
        case kVK_LeftArrow: editor.nudge(dx: -1, dy: 0, resize: resize)
        case kVK_RightArrow: editor.nudge(dx: 1, dy: 0, resize: resize)
        case kVK_UpArrow: editor.nudge(dx: 0, dy: -1, resize: resize)
        case kVK_DownArrow: editor.nudge(dx: 0, dy: 1, resize: resize)
        case kVK_ANSI_Z where flags == [.command]: editor.undo()
        default:
            guard flags.isEmpty, let number = event.charactersIgnoringModifiers?.first?.wholeNumberValue,
                  let tool = Tool(rawValue: number - 1) else { return !flags.contains(.command) }
            editor.tool = tool
        }
        return true
    }

    private func finishEditing(_ editor: EditorModel) {
        editor.commitText()
        guard let png = editor.output() else { return NSSound.beep() }
        let content = ClipContent.image(png: png)
        model.record(content, from: Bundle.main.bundleIdentifier)
        deliver(content)
    }
}

extension Notification.Name {
    static let scrollPreview = Notification.Name("scrollPreview")
}
