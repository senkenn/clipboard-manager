import AppKit
import Carbon.HIToolbox

enum Paster {
    static func paste(into app: NSRunningApplication?) {
        guard let app, !app.isActive else { return sendCommandV() }
        app.activate()
        waitUntilActive(app, attempts: 40)
    }

    private static func waitUntilActive(_ app: NSRunningApplication, attempts: Int) {
        if app.isActive { return sendCommandV() }
        guard attempts > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) { waitUntilActive(app, attempts: attempts - 1) }
    }

    private static func sendCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents], state: .eventSuppressionStateSuppressionInterval)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cgSessionEventTap)
        }
    }
}
