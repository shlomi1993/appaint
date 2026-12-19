// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AppaintCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AppaintCore", targets: ["AppaintCore"])
    ],
    targets: [
        .target(name: "AppaintCore"),
        .testTarget(
            name: "AppaintCoreTests",
            dependencies: ["AppaintCore"],
            resources: [.copy("Golden")]
        ),
    ]
)
