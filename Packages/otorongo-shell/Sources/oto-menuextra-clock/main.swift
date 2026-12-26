// SPDX-License-Identifier: BSD-2-Clause
//
// The clock menu extra: SystemUIServer starts it (docs/desktop/shell.md §3.7).

import MenuExtras

var clock = ClockExtra()
runHelper("oto-menuextra-clock", &clock)
