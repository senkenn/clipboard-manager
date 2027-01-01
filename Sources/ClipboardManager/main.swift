import AppKit
import ServiceManagement

if CommandLine.arguments.contains("--register-login-item") {
    try SMAppService.mainApp.register()
    exit(0)
}
if CommandLine.arguments.contains("--unregister-login-item") {
    try SMAppService.mainApp.unregister()
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
