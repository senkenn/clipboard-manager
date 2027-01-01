// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClipboardManager",
    platforms: [.macOS("27.3")],
    targets: [
        .target(name: "ClipboardCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "ClipboardManager", dependencies: ["ClipboardCore"]),
        .testTarget(name: "ClipboardCoreTests", dependencies: ["ClipboardCore"]),
    ]
)
