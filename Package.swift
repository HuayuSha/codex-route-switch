// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CodexRouteSwitch",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "CodexRouteSwitch", targets: ["CodexRouteSwitch"])
    ],
    targets: [
        .executableTarget(
            name: "CodexRouteSwitch",
            path: "Sources"
        )
    ]
)
