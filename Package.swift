// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OldScanner",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "OldScanner",
            path: "Sources/OldScanner"
        )
    ]
)
