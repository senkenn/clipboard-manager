import ApplicationServices

enum AccessibilityPermission {
    static var isGranted: Bool { check(prompt: false) }

    static func request() { _ = check(prompt: true) }

    private static func check(prompt: Bool) -> Bool {
        AXIsProcessTrustedWithOptions([
            kAXTrustedCheckOptionPrompt.takeUnretainedValue(): prompt,
            kAXTrustedCheckOptionTargetBundleIdentifier: kAXTrustedCheckTargetAllApplications,
        ] as CFDictionary)
    }
}
