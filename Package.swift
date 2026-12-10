// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "eMBS",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "eMBS")
    ]
)
