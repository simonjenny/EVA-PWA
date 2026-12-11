// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EVAKit",
    // macOS nur, damit `swift test` ohne Simulator läuft.
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [.library(name: "EVAKit", targets: ["EVAKit"])],
    targets: [
        .target(name: "EVAKit"),
        .testTarget(
            name: "EVAKitTests",
            dependencies: ["EVAKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
