// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AudiobookifyKit",
    platforms: [.iOS("26.0"), .macOS(.v14)],
    products: [.library(name: "AudiobookifyKit", targets: ["AudiobookifyKit"])],
    dependencies: [
        .package(url: "https://github.com/microsoft/onnxruntime-swift-package-manager",
                 exact: "1.19.2"),
        .package(url: "https://github.com/weichsel/ZIPFoundation", exact: "0.9.20"),
    ],
    targets: [
        .binaryTarget(name: "CEspeakNG", path: "Vendor/espeak-ng.xcframework"),
        .target(name: "CEspeakBridge", dependencies: ["CEspeakNG"]),
        .target(
            name: "AudiobookifyKit",
            dependencies: [
                "CEspeakBridge",
                .product(name: "onnxruntime", package: "onnxruntime-swift-package-manager"),
                "ZIPFoundation",
            ],
            resources: [.copy("Resources/espeak-ng-data")],
            swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "AudiobookifyKitTests",
            dependencies: ["AudiobookifyKit", "ZIPFoundation"],
            swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
