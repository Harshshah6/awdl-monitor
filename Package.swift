// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AWDLMonitor",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "AWDLMonitorCore",
            targets: ["AWDLMonitorCore"]
        ),
        .executable(
            name: "AWDLMonitor",
            targets: ["AWDLMonitor"]
        )
    ],
    targets: [
        .target(
            name: "AWDLMonitorCore",
            dependencies: [],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("CoreWLAN"),
                .linkedFramework("IOKit"),
                .linkedFramework("Network"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("IOBluetooth")
            ]
        ),
        .executableTarget(
            name: "AWDLMonitor",
            dependencies: ["AWDLMonitorCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "AWDLMonitorCoreTests",
            dependencies: ["AWDLMonitorCore"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
