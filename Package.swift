// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Perch",
    platforms: [.macOS("15.0")],
    products: [.executable(name: "Perch", targets: ["Perch"])],
    targets: [
        .executableTarget(name: "Perch", path: "Sources/Perch"),
        .testTarget(name: "PerchTests", dependencies: ["Perch"], path: "Tests/PerchTests"),
        .testTarget(name: "PerchIntegrationTests", dependencies: ["Perch"], path: "Tests/PerchIntegrationTests")
    ]
)
