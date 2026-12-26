# otorongo-shell

See [docs/overview/architecture.md §6.1](../../docs/overview/architecture.md) for what this package is and what it may depend on, [docs/desktop/shell.md](../../docs/desktop/shell.md) for the menu bar, the Dock and the Finder, and [docs/desktop/session.md](../../docs/desktop/session.md) for `loginwindow`, the login window and the screen lock.

`MenuBarCore` is the menu bar's logic apart from what it draws:
an application's menus mirrored from MenuWire into `NSMenu`s, calls that never
wait, and tracking across the titles ([docs/desktop/shell.md §3](../../docs/desktop/shell.md)). It makes the shell depend on AppKit.
