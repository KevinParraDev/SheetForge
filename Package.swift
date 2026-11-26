// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SheetForge",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "SheetForge",
            path: "Sources/SheetForge"
        )
    ]
)
