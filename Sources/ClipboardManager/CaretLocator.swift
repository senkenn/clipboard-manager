import AppKit
import ApplicationServices

enum CaretLocator {
    /// The caret of the frontmost app, or the mouse pointer when the app does not report one.
    static func anchor() -> CGRect {
        fromInputMethod() ?? fromAccessibility() ?? pointer()
    }

    private static func fromInputMethod() -> CGRect? {
        guard let port = CFMessagePortCreateRemote(nil, "io.github.senkenn.inputmethod.SenkennIME.caret" as CFString)
        else { return nil }
        var reply: Unmanaged<CFData>?
        guard CFMessagePortSendRequest(port, 0, nil, 0.3, 0.3, CFRunLoopMode.defaultMode.rawValue, &reply) == kCFMessagePortSuccess,
              let data = reply?.takeRetainedValue() as Data? else { return nil }
        let rect = NSRectFromString(String(decoding: data, as: UTF8.self))
        return isPlausible(rect) ? rect : nil
    }

    private static func fromAccessibility() -> CGRect? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        guard let focused = copy(element, kAXFocusedUIElementAttribute) as! AXUIElement? else { return nil }
        AXUIElementSetMessagingTimeout(focused, 0.3)
        return [boundsForSelectedRange(focused), boundsForSelectedMarkers(focused)]
            .compactMap { $0 }
            .map(flipped)
            .first(where: isPlausible)
    }

    private static func pointer() -> CGRect {
        let point = NSEvent.mouseLocation
        return CGRect(x: point.x, y: point.y - 18, width: 12, height: 18)
    }

    private static func boundsForSelectedRange(_ element: AXUIElement) -> CGRect? {
        guard let value = copy(element, kAXSelectedTextRangeAttribute) else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        if let rect = bounds(element, range), rect.height > 0 { return rect }
        guard range.length == 0, range.location > 0,
              let previous = bounds(element, CFRange(location: range.location - 1, length: 1))
        else { return nil }
        return CGRect(x: previous.maxX, y: previous.minY, width: 1, height: previous.height)
    }

    private static func bounds(_ element: AXUIElement, _ range: CFRange) -> CGRect? {
        var range = range
        guard let parameter = AXValueCreate(.cfRange, &range) else { return nil }
        return rect(element, kAXBoundsForRangeParameterizedAttribute, parameter)
    }

    private static func boundsForSelectedMarkers(_ element: AXUIElement) -> CGRect? {
        guard let markers = copy(element, "AXSelectedTextMarkerRange") else { return nil }
        return rect(element, "AXBoundsForTextMarkerRange", markers)
    }

    private static func rect(_ element: AXUIElement, _ attribute: String, _ parameter: CFTypeRef) -> CGRect? {
        var result: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, attribute as CFString, parameter, &result) == .success,
              let result, CFGetTypeID(result) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(result as! AXValue, .cgRect, &rect) ? rect : nil
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private static func flipped(_ rect: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func isPlausible(_ rect: CGRect) -> Bool {
        guard rect.height > 0, let screen = NSScreen.screens.first(where: { $0.frame.intersects(rect) })
        else { return false }
        return rect.height <= screen.frame.height / 2
    }
}
