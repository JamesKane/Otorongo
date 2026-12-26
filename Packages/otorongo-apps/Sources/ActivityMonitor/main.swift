// SPDX-License-Identifier: BSD-2-Clause
//
// Activity Monitor (docs/desktop/applications.md §5): Jaguar's Process Listing. Everything it does
// is in ActivityMonitorCore, which its tests run.

import ActivityMonitorCore
import AppKit

let delegate = ActivityMonitorAppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
