// swift-tools-version:6.0
// SPDX-License-Identifier: BSD-2-Clause
// Experiment (docs/dev/engineering.md §3.3): what the toolchain's Foundation gives Otorongo on FreeBSD.
import PackageDescription

let package = Package(
    name: "FoundationProbe",
    targets: [
        .executableTarget(name: "FoundationProbe"),
    ]
)
