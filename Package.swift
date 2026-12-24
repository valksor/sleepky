// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sleepky",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Sleepky"),
        .testTarget(name: "SleepkyTests", dependencies: ["Sleepky"]),
    ]
)
