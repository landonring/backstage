// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MenuBarIconHider",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "MenuBarIconHider",
            path: "Sources/MenuBarIconHider"
        )
    ]
)
