// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MacSpace",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MacSpace",
            path: "Sources/MacSpace"
        )
    ]
)
