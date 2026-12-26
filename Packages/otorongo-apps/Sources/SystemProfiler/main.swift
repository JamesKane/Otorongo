// SPDX-License-Identifier: BSD-2-Clause
//
// System Profiler (docs/desktop/applications.md §6): Jaguar's Apple System Profiler, opened by
// About This Computer's More Info…. Everything it does is in
// SystemProfilerCore, which its tests run.

import SystemProfilerCore
import AppKit

let delegate = SystemProfilerAppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
