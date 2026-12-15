// swift-tools-version:5.9
import PackageDescription

var products: [Product] = [
    .library(name: "KiCadKit", targets: ["KiCadKit"]),
    .executable(name: "kicad-inspect", targets: ["kicad-inspect"]),
]
var targets: [Target] = [
    .target(name: "KiCadKit", resources: [.copy("Profiles")]),
    .executableTarget(name: "kicad-inspect", dependencies: ["KiCadKit"]),
    .testTarget(
        name: "KiCadKitTests",
        dependencies: ["KiCadKit"],
        resources: [.copy("Fixtures")]
    ),
]

#if os(macOS)
// The SwiftUI app only builds on macOS. Run it with `swift run Inspector [board.kicad_pcb]`
// or open Package.swift in Xcode and run the Inspector scheme.
products.append(.executable(name: "Inspector", targets: ["Inspector"]))
targets.append(.executableTarget(name: "Inspector", dependencies: ["KiCadKit"], resources: [.copy("Resources/AppIcon.png"), .copy("Resources/Placeholder.jpg"), .copy("Resources/About"), .copy("Resources/Fonts"), .copy("Resources/Badges")]))
#endif

let package = Package(
    name: "Inspector",
    platforms: [.macOS(.v13)],
    products: products,
    targets: targets
)
