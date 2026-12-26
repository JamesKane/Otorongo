// SPDX-License-Identifier: BSD-2-Clause
//
// Preview (docs/desktop/applications.md §4): Jaguar's picture viewer, for PNG, JPEG, GIF and TIFF
// (PDF is not read: docs/desktop/applications.md §4.1). Everything it does is in PreviewCore.

import AppKit
import PreviewCore

let delegate = PreviewAppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
