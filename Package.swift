// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "bruklin",
    platforms: [.macOS(.v11)],
    products: [
        .executable(name: "bruklin", targets: ["Bruklin"]),
    ],
    targets: [
        // Foundation-only logic: parsing, the sudoers rule, and the on/off state machine.
        .target(name: "BruklinCore"),
        // The AppKit menu bar UI. Kept thin; everything testable lives in BruklinCore.
        .executableTarget(name: "Bruklin", dependencies: ["BruklinCore"]),
        .testTarget(
            name: "BruklinCoreTests",
            dependencies: ["BruklinCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
