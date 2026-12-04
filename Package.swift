// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MT760Control",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MT760Protocol", targets: ["MT760Protocol"]),
        .executable(name: "MT760Control", targets: ["MT760Control"]),
    ],
    targets: [
        .target(name: "MT760Protocol"),
        .executableTarget(name: "MT760Control", dependencies: ["MT760Protocol"]),
        .testTarget(name: "MT760ProtocolTests", dependencies: ["MT760Protocol"]),
        .testTarget(name: "MT760ControlTests", dependencies: ["MT760Control"]),
    ]
)
