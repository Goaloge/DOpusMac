// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DOpusMac",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "DOpusMac", path: "Sources/DOpusMac")
    ]
)
