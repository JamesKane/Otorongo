// swift-tools-version:6.0
// SPDX-License-Identifier: BSD-2-Clause
// Experiment (docs/frameworks/text.md §7): is Foundation's NSAttributedString and UndoManager
// enough to carry AppKit's text system on both hosts?
import PackageDescription

let package = Package(
    name: "AttributedTextProbe",
    targets: [
        .executableTarget(name: "AttributedTextProbe"),
    ]
)
