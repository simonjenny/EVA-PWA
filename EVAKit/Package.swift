// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EVAKit",
    // macOS nur, damit `swift test` ohne Simulator läuft.
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [
        .library(name: "EVAKit", targets: ["EVAKit"]),
        .library(name: "EVAUI", targets: ["EVAUI"]),
    ],
    targets: [
        .target(name: "EVAKit"),
        .target(name: "EVAUI", dependencies: ["EVAKit"]),
        .testTarget(
            name: "EVAKitTests",
            dependencies: ["EVAKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
