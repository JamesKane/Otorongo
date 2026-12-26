// SPDX-License-Identifier: BSD-2-Clause
//
// Currency Converter: a small Jaguar-era Cocoa app, written for Otorongo's
// two-SDK test (docs/frameworks/overview.md §4.3, samples/TWO-SDK.md). The same files build
// against Otorongo's AppKit and Apple's.

import AppKit

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
