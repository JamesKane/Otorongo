// swift-tools-version:6.0
// SPDX-License-Identifier: BSD-2-Clause
// A measuring tool for the system-font choice (docs/frameworks/text.md §10.3).
import PackageDescription

let package = Package(
    name: "fontstudy",
    dependencies: [
        .package(path: "../../Packages/otorongo-text"),
        .package(path: "../../Packages/otorongo-coregraphics"),
    ],
    targets: [
        .executableTarget(name: "fontstudy", dependencies: [
            .product(name: "OtoText", package: "otorongo-text"),
            .product(name: "CoreGraphics", package: "otorongo-coregraphics"),
        ]),
    ]
)
