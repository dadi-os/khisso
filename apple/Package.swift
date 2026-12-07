// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DadiTunnel",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [
        .library(name: "DadiTunnel", targets: ["DadiTunnel"]),
        .library(name: "DadiTunnelCore", targets: ["DadiTunnelCore"]),
    ],
    targets: [
        .binaryTarget(name: "Dadi", path: "../build/Dadi.xcframework"),
        // What the app and the extension agree on, with no Go node: the VPN profile, its handoff and the tunnel's network
        // settings. It builds and tests on the Mac.
        .target(name: "DadiTunnelCore"),
        .target(
            name: "DadiTunnel",
            dependencies: [.target(name: "Dadi", condition: .when(platforms: [.iOS])), "DadiTunnelCore"],
            linkerSettings: [.linkedLibrary("resolv")]
        ),
        .testTarget(name: "DadiTunnelCoreTests", dependencies: ["DadiTunnelCore"]),
    ]
)
