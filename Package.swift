// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BookRenameProgressLab",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "ProgressCore", targets: ["ProgressCore"])],
    targets: [
        .target(name: "ProgressCore"),
        .testTarget(name: "ProgressCoreTests", dependencies: ["ProgressCore"])
    ]
)