// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "editor_flutter",
    platforms: [
        .macOS("10.15")
    ],
    products: [
        .library(name: "editor-flutter", targets: ["editor_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "editor_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ]
        )
    ]
)
