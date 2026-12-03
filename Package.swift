// swift-tools-version: 5.9
import PackageDescription

// The menu-bar app is macOS-only. On Linux the manifest builds IslandCore and
// its tests so the parser, diff detector, and approval handler can be verified
// without AppKit. On a Mac the package requires macOS 13.
#if os(Linux)
let package = Package(
    name: "AgentIsland",
    products: [
        .library(name: "IslandCore", targets: ["IslandCore"])
    ],
    targets: [
        .target(name: "IslandCore"),
        .testTarget(name: "IslandCoreTests", dependencies: ["IslandCore"])
    ]
)
#else
let package = Package(
    name: "AgentIsland",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "AgentIsland", targets: ["AgentIsland"])
    ],
    targets: [
        .target(name: "IslandCore"),
        .executableTarget(
            name: "AgentIsland",
            dependencies: ["IslandCore"],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(name: "IslandCoreTests", dependencies: ["IslandCore"])
    ]
)
#endif
