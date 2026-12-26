# Otorongo

![Otorongo](./docs/images/panther.png)

**The Mac OS X 10.2 Jaguar desktop, rebuilt in Swift on FreeBSD and
Wayland.** It comes with a Cocoa-shaped SDK, and it is built to become the
framework layer of AbyssBSD's macOS personality.

Otorongo is its own project, under its own [licence](LICENSE) (BSD-2-Clause,
the Otorongo authors). It runs on:

- **FreeBSD 15** on amd64 and aarch64: the first system and the reference.
- **[AbyssBSD](https://github.com/JamesKane/AbyssBSD)**, which runs the same
  binaries, ships Otorongo as its desktop and builds its installer on
  Otorongo's kits.
- **Linux**, for development and the tests only.

Other BSDs are welcome: the kits (CoreGraphics, the text engine, AppKit) need
Swift 6, cairo, FreeType, HarfBuzz and Wayland; the desktop also needs
wlroots, seatd and libinput.

*Otorongo* is the Quechua word for the jaguar.

![The Otorongo desktop: the menu bar, the Dock and the Finder's desktop, with System Preferences, Terminal, Activity Monitor and TextEdit open](docs/images/desktop.png)

*A real session, captured by the WindowServer itself (`tools/screenshot-desktop.sh`): menu bar, Dock and Finder desktop, with System Preferences (General), Terminal, Activity Monitor and TextEdit open.*

Otorongo draws Jaguar's Aqua itself: `CoreGraphics` on cairo, a HarfBuzz text engine, and a theme of draw
lists whose every part is checked against Mac OS X 10.2 screenshots. Its AppKit is Jaguar's Cocoa in the modern
SDK's spellings, in Swift. Its WindowServer is a wlroots compositor in Swift; applications written for other
toolkits get server-drawn Aqua frames and put their menus in the menu bar. The session has a login window with
PAM, the menu bar, the Dock, the Finder, System Preferences, TextEdit, Terminal, Preview, Activity Monitor and
System Profiler. What is built, what is not and what comes next are in
[docs/overview/roadmap.md](docs/overview/roadmap.md).

## Working in the tree

```sh
tools/dev test                          # every package, in dependency order (Linux)
tools/dev freebsd tools/dev test        # the same in the otorongo-ci jail on abyss-build
tools/dev check                         # SPDX headers
tools/check-library-evolution.sh        # kits survive a library update (ABI check)
tools/fetch-references.sh               # the 10.2 reference screenshots, into ~/.cache
tools/dev bench                         # frame-time benchmarks (C1, C2, allocations); on a quiet or dedicated host
tools/gen-protocols.sh                  # regenerate Wayland protocol code from Protocols/
```

| Path | What |
|---|---|
| `Packages/otorongo-platform` | C shims and Swift wrappers: spawning, fd passing, peer credentials |
| `Packages/otorongo-ipc` | port-shaped IPC framing and the menu model |
| `Packages/otorongo-coregraphics` | **CoreGraphics** (Quartz 2D over a private cairo backend) |
| `Packages/otorongo-text` | the text engine (fonts, shaping, drawing) and the text-editing model |
| `Packages/otorongo-appearance` | Aqua as data: the draw-list runner and the bundled theme (`Sources/Appearance/Themes/Aqua`) |
| `Packages/otorongo-devtools` | `otorongo-refcheck` (reference checks) and `svg2dl` (SVG to draw lists) |
| `Packages/otorongo-appkit` | **AppKit** (Jaguar's Cocoa in the modern SDK's spellings), `WaylandClient`, `OtoRuntime` (`Selector`, `@Responder`) |
| `Packages/otorongo-services` | the session's services: `bootstrapd`, the pasteboard server, Launch Services, notifications, `dbus-bridge`, `defaults`, `open` |
| `Packages/otorongo-samples` | sample apps for the two-SDK test (`CurrencyConverter`) |
| `Packages/otorongo-integration` | tests only: real apps under a headless WindowServer, with virtual input |
| `Packages/otorongo-windowserver` | the **WindowServer** (wlroots compositor), its test clients and benches |
| `Packages/otorongo-shell` | `loginwindow` (the session leader), the greeter and the lock, `SystemUIServer` (the menu bar) and its extras, the Dock, the Finder |
| `Packages/otorongo-apps` | TextEdit, Terminal, Preview, Activity Monitor, System Profiler, System Preferences and its panes |
| `Protocols/` | Wayland protocol XML: upstream, wlr and Otorongo's own (`otorongo-shell-v1`) |
| `bench/` | benchmark results (not committed) |
| `Themes/Aqua` | generated `PARTS.md` (every part and its status) and `METRICS.md` (every measured figure) |
| `refcheck/` | reference records, scene recipes, survey notes, tolerances |
| `tools/` | `dev`, CI jail and VM scripts, reference fetch, icon rebuild, survey tools |
| `spikes/` | experiments that settled early questions (Objective-C interoperation, macros, linking) |

## Documents

[docs/README.md](docs/README.md) is the index. Where to start:

| Read | For |
|---|---|
| [docs/overview/vision.md](docs/overview/vision.md) | who it is for, the commitments, non-goals |
| [docs/overview/architecture.md](docs/overview/architecture.md) | processes, the framework stack, communication, packages |
| [docs/overview/roadmap.md](docs/overview/roadmap.md) | what is built, what comes next, open items |
| [docs/guide/user-guide.md](docs/guide/user-guide.md) | the desktop, for someone who used Jaguar |
| [docs/guide/coming-from-cocoa.md](docs/guide/coming-from-cocoa.md) | the frameworks, for a Mac developer |
| [docs/frameworks/](docs/frameworks/overview.md) | CoreGraphics, the text libraries, the appearance theme, AppKit, the generated API coverage |
| [docs/desktop/](docs/desktop/windowserver.md) | the WindowServer, the session, the shell, the applications, the services, foreign applications |
| [docs/dev/](docs/dev/engineering.md) | the rules for code, building and testing, reference screens, packaging, platforms |
| [docs/designs/macos-personality.md](docs/designs/macos-personality.md) | Otorongo's kits under AbyssBSD's macOS personality (designed, not built) |
| [docs/man/](docs/man/README.md) | the manual pages |
| [samples/TWO-SDK.md](samples/TWO-SDK.md) | building the sample against Apple's SDK on a Mac |
| [refcheck/README.md](refcheck/README.md) | how screens and parts are checked against the references |
