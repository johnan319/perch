// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LiveDoc",
    platforms: [.macOS("15.0")],
    products: [.executable(name: "LiveDoc", targets: ["LiveDoc"])],
    targets: [
        .executableTarget(name: "LiveDoc", path: "Sources/LiveDoc"),
        .testTarget(name: "LiveDocTests", dependencies: ["LiveDoc"], path: "Tests/LiveDocTests")
    ]
)
