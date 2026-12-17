// swift-tools-version:5.9
// KiCadKit: the KiCad file reader and checks (Foundation only, so it also builds and tests on Linux).
// The Inspector app (Inspector.xcodeproj) uses it as a local package.
import PackageDescription

let package = Package(
    name: "KiCadKit",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "KiCadKit", targets: ["KiCadKit"]),
        .executable(name: "kicad-inspect", targets: ["kicad-inspect"]),
    ],
    targets: [
        .target(name: "KiCadKit", resources: [.copy("Profiles")]),
        .executableTarget(name: "kicad-inspect", dependencies: ["KiCadKit"]),
        .testTarget(
            name: "KiCadKitTests",
            dependencies: ["KiCadKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
