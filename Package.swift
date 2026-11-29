// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeviceBatteryBar",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "DeviceBatteryBar", targets: ["DeviceBatteryBar"])
    ],
    targets: [
        .executableTarget(name: "DeviceBatteryBar"),
        .testTarget(name: "DeviceBatteryBarTests", dependencies: ["DeviceBatteryBar"])
    ]
)
