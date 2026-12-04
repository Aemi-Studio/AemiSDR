// swift-tools-version:6.3

import PackageDescription

private let swiftSettings: [SwiftSetting] = [
    .strictMemorySafety(),
    .enableExperimentalFeature("StrictConcurrency"),
    .swiftLanguageMode(.v6),
]

private let package = Package(
    name: "AemiFX",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(
            name: "AemiFX",
            targets: ["AemiFX"]
        ),
        /// Deprecated compatibility product re-exporting `AemiFX`. Scheduled for removal after 2027-05-30.
        .library(
            name: "AemiSDR",
            targets: ["AemiSDR"]
        ),
    ],
    dependencies: [
        .package(
            url: "https://github.com/g-cqd/Aemi.git",
            revision: "1970ae1670d6f314255cbcb11ad9ce7333ae0e2e"
        ),
        .package(
            url: "https://github.com/g-cqd/Obfuscation.git",
            revision: "f4a5e98e40a09e405af26114c530188571d13937"
        ),
        .package(
            url: "https://github.com/g-cqd/Abysm.git",
            revision: "ce933ee0c3d09bd5258a9b73e3deff5f28093fa2"
        ),
    ],
    targets: [
        // Main library target
        .target(
            name: "AemiFX",
            dependencies: [
                .product(name: "Obfuscation", package: "Obfuscation"),
                .product(name: "Abysm", package: "Abysm"),
            ],
            // The shader plugin compiles these into per-destination metallibs;
            // leaving them in the sources would also compile them natively
            // into a redundant default.metallib (and trips a Swift Build
            // planner warning about the bundle's executable directory).
            exclude: [
                "Shaders"
            ],
            swiftSettings: swiftSettings,
            plugins: [
                .plugin(name: "MetalShaderBuildPlugin")
            ]
        ),

        // Deprecated compatibility shim re-exporting AemiFX until 2027-05-30.
        .target(
            name: "AemiSDR",
            dependencies: ["AemiFX"],
            swiftSettings: swiftSettings
        ),

        // Executable tool invoked by the shader plugin to run xcrun metal/metallib.
        // The plugin handles file discovery/scheduling; this tool does the compilation.
        .executableTarget(
            name: "MetalCompilerTool",
            dependencies: ["MetalCompilerCore"]
        ),

        // The tool's logic, as a library so it can be tested (a pipe-draining regression, the deployment floor,
        // output confinement). macOS only; empty elsewhere.
        .target(
            name: "MetalCompilerCore",
            swiftSettings: swiftSettings
        ),

        // Build tool plugin that discovers `.metal` sources and schedules compiler invocations.
        .plugin(
            name: "MetalShaderBuildPlugin",
            capability: .buildTool(),
            dependencies: [
                .target(name: "MetalCompilerTool")
            ]
        ),

        .testTarget(
            name: "MetalCompilerCoreTests",
            dependencies: ["MetalCompilerCore"],
            swiftSettings: swiftSettings
        ),

        // Tests
        .testTarget(
            name: "AemiFXTests",
            dependencies: ["AemiFX", "AemiSDR", .product(name: "AemiTestKit", package: "Aemi")],
            swiftSettings: swiftSettings
        ),
    ]
)
