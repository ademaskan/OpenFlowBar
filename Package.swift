// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenFlowBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "OpenFlowCore", targets: ["OpenFlowCore"]),
        .executable(name: "OpenFlowBar", targets: ["OpenFlowBar"])
    ],
    targets: [
        .target(
            name: "OpenFlowCore",
            path: "Sources/OpenFlowCore"
        ),
        .executableTarget(
            name: "OpenFlowBar",
            dependencies: ["OpenFlowCore"],
            path: "Sources/OpenFlowBar",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Carbon"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "OpenFlowCoreTests",
            dependencies: ["OpenFlowCore"],
            path: "Tests/OpenFlowCoreTests"
        )
    ]
)
