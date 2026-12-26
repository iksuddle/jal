// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Jal",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "jal_coreFFI", path: "Generated/jal_coreFFI"),
        .target(
            name: "JalCore",
            dependencies: ["jal_coreFFI"],
            path: "Generated/JalCore",
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.linkedLibrary("jal_core")]
        ),
        .executableTarget(name: "Jal", dependencies: ["JalCore"]),
        .executableTarget(name: "SearchBenchmark", dependencies: ["JalCore"], path: "Benchmarks"),
        .testTarget(name: "JalTests", dependencies: ["Jal"]),
    ]
)
