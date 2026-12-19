// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "pure_editor",
    platforms: [
        .macOS("10.15")
    ],
    products: [
        .library(name: "pure-editor", targets: ["pure_editor"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "pure_editor",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ]
        )
    ]
)
