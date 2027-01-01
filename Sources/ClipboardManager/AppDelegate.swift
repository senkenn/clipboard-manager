import AppKit
import Carbon.HIToolbox
import ClipboardCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var controller: PanelController?
    private var hotKey: HotKey?
    private var timer: Timer?
    private var statusItem: NSStatusItem?
    private let permissionItem = NSMenuItem(title: "アクセシビリティを許可…", action: #selector(requestPermission), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let store: HistoryStore
        do {
            store = try HistoryStore(directory: support.appendingPathComponent("dev.senkenn.clipboard-manager"))
        } catch {
            return quit("履歴を開けませんでした", "\(error)")
        }

        let model = PanelModel(store: store)
        let monitor = PasteboardMonitor(pasteboard: .general, frontmostApp: {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        }, onCopy: model.record)
        let controller = PanelController(model: model, monitor: monitor)
        self.controller = controller

        hotKey = HotKey(keyCode: kVK_ANSI_V, modifiers: optionKey) { controller.toggle() }
        guard hotKey != nil else { return quit("Option+V を登録できませんでした", "ほかのアプリが使っていないか確かめてください。") }

        let timer = Timer(timeInterval: 0.5, repeats: true) { _ in monitor.poll() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        installMenus()
        requestPermission()
    }

    private func installMenus() {
        let edit = NSMenu(title: "編集")
        edit.addItem(withTitle: "取り消す", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "カット", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "コピー", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "ペースト", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "すべてを選択", action: #selector(NSText.selectAll), keyEquivalent: "a")
        let main = NSMenu()
        main.addItem(NSMenuItem())
        main.addItem(withTitle: "編集", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main

        let menu = NSMenu()
        menu.delegate = self
        permissionItem.target = self
        menu.addItem(permissionItem)
        menu.addItem(withTitle: "終了", action: #selector(NSApplication.terminate), keyEquivalent: "")
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "Clipboard Manager")
        statusItem.menu = menu
        self.statusItem = statusItem
    }

    func menuNeedsUpdate(_ menu: NSMenu) { permissionItem.isHidden = AXIsProcessTrusted() }

    @objc private func requestPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
    }

    private func quit(_ message: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = detail
        NSApp.activate()
        alert.runModal()
        NSApp.terminate(nil)
    }
}
