// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Kymiq",
    platforms: [
        // Core Audio Process Taps (CATapDescription) require macOS 14.2+
        .macOS("14.2")
    ],
    products: [
        .executable(name: "Kymiq", targets: ["Kymiq"])
    ],
    targets: [
        // Pure, platform-agnostic EQ model: bands, profiles, biquad math, AutoEQ parser.
        .target(name: "EQModel"),

        // Real-time audio: Core Audio process tap, aggregate device, DSP kernel.
        .target(name: "AudioCore", dependencies: ["EQModel"]),

        // JSON persistence of custom profiles and app settings.
        .target(name: "Persistence", dependencies: ["EQModel"]),

        // SwiftUI menu bar app.
        .executableTarget(
            name: "Kymiq",
            dependencies: ["EQModel", "AudioCore", "Persistence"],
            path: "Sources/App"
        ),

        .testTarget(name: "EQModelTests", dependencies: ["EQModel"]),
        .testTarget(name: "AudioCoreTests", dependencies: ["AudioCore", "EQModel"]),
        .testTarget(name: "PersistenceTests", dependencies: ["Persistence", "EQModel"])
    ]
)
