# Otorongo: notes for agents

A Mac OS X 10.2 Jaguar work-alike desktop in Swift on FreeBSD and Wayland.
**Resuming? Read [docs/README.md](docs/README.md) (the index and the rules for documents), then
[docs/overview/roadmap.md](docs/overview/roadmap.md).**
Otorongo is its own project. It runs on FreeBSD 15 and on AbyssBSD, and its
libraries and desktop are meant to be usable on other BSDs. It is also the
foundation for AbyssBSD's macOS personality. Start with
[README.md](README.md), then [docs/overview/architecture.md](docs/overview/architecture.md).

## Related trees (read-only from here)

Nothing in this repository may depend on a file outside it.

- `https://github.com/JamesKane/AbyssBSD/tree/7fd8e016698e/desktop`: ADE, the prior Jaguar-style desktop.
  Rust at HEAD; the Swift version is at commit `e329b0c2^`. See
  [docs/dev/engineering.md §2.3](docs/dev/engineering.md).
- AbyssBSD (`https://github.com/JamesKane/AbyssBSD`): one of the systems Otorongo runs on, and the
  user of its kits (the macOS personality, `docs/designs/darwin.md` there; the installer, `installer/`
  there). It holds this repository as a git submodule at `desktop/otorongo`, and builds its packages
  with its own `tools/swift-cross`. A change here reaches AbyssBSD when its submodule pointer moves;
  a change that breaks `otorongo-platform`, `otorongo-ipc` or the kits' API breaks its installer.
- AbyssBSD's Scoria is deferred indefinitely (`docs/designs/desktop-scoria.md` there). Do not design
  against it.

## Rules

[docs/overview/architecture.md §8](docs/overview/architecture.md) states the decisions that bind every part, as
rules with their reasons; [docs/dev/engineering.md](docs/dev/engineering.md) holds the rules for code. Follow them
until the owner changes them.

- BSD-2-Clause with SPDX headers; the copyright holder is "the Otorongo
  authors" ([LICENSE](LICENSE)). **Never consult GPL code** (Darling
  especially). MIT- and ISC-licensed sources may be used as BSD-licensed ones
  are: a file derived from one carries that licence's SPDX identifier and
  keeps the original copyright notice, with the Otorongo authors after it. An LGPL library
  may be used only if it is linked dynamically, never vendored; that includes GNUstep's
  Foundation. Do not consult GNUstep's sources for our own code. **The only licences rejected are
  the GPL (every version that is not the LGPL) and others that bind the combined work**: Apache-2.0,
  MPL and Apple's APSL-2.0 sources may be used, each file staying under its own licence
  ([docs/dev/engineering.md §2](docs/dev/engineering.md)).
- amd64 and aarch64 only. Swift 6.4 from FreeBSD's `swift6` package
  (`/usr/local/swift6/usr/local/bin`); swift-testing for new tests.
- FreeBSD 15 is the first system and the reference; AbyssBSD runs the same
  binaries. What only one system has (virtual terminals, `rc.d`, device
  names) stays behind `otorongo-platform` or in the shell's own code for it,
  never in a kit.
- Every dependency is listed in [LICENSES.md](LICENSES.md) before it is added.
- Temporary files go on disk, under `.build` or `~/.cache`, not in `/tmp`.
- Public framework API is ObjC-ready ([docs/frameworks/overview.md §6](docs/frameworks/overview.md)).
- Several packages under `Packages/`. Kits (CoreGraphics, text, AppKit, …)
  depend only downward and never on the shell, services or WindowServer
  ([docs/overview/architecture.md §6](docs/overview/architecture.md)).
- Standard Wayland protocols first ([docs/desktop/windowserver.md](docs/desktop/windowserver.md)).
- No message bus, no `dbus-daemon` ([docs/desktop/services.md](docs/desktop/services.md)).
- **Every screen is verified against the Guidebook Gallery Mac OS X 10.2
  references** before it is done ([docs/dev/reference-screens.md](docs/dev/reference-screens.md)).
  ADE's look is not a reference. Never commit the reference images.
- Parse wire and file formats as bytes, never `String`/`Character`.
- Green means green on Linux **and** on FreeBSD.
- **Tests run in fractions of a second.** No test may take a second or
  more; no stress or race tests. Argue properties like fork safety in
  comments instead (`COtoPlatform/oto_spawn.c`).
- **Documents describe what is built or designed, in the present tense, with no history**: no phase
  plans, progress notes, dated sections, reviews or run records ([docs/README.md](docs/README.md)). When
  code changes, change its document in the same commit; cite documents from code as
  `docs/<dir>/<file>.md §N`, and never renumber a section.
- Ask before pushing anything.

## Working practices

- **CI:** `tools/dev freebsd <cmd>` syncs the tree into the `otorongo-ci` jail
  on `abyss-build` (the alias in `~/.ssh/config` holds its current address). The
  jail is reproducible with `tools/ci/make-jail.sh`. If the host is down,
  `tools/ci/vm/` runs the same checks in a local FreeBSD VM. Power that VM
  off from inside the guest: killing QEMU loses writes.
- **Theme work:** the theme is `Packages/otorongo-appearance/Sources/Appearance/Themes/Aqua`
  (`Theme.plist`, `tokens/*.plist`, `parts/*.dl`, `icons/*.dl`, `Fonts/`).
  Set `OTO_THEME_DIR` to that directory, or to a private copy, so tools read
  it without a rebuild.
- **Reference checks:** `Packages/otorongo-devtools/.build/debug/otorongo-refcheck`
  (`refcheck/README.md`). A difference is only accepted inside a recipe's
  `accepted` region that cites an existing part record; never accept to get a
  PASS without a recorded part deviation.
- **Goldens:** `OTO_GOLDEN_UPDATE=<group>` rewrites one group
  (`chrome`, `controls`, `containers`, `icons`, `appkit`, `banner`); never `all` without reason.
  Freeze goldens only after the part passes its reference check.
- **Generated docs:** `Themes/Aqua/PARTS.md` and `METRICS.md` come from
  `refcheck/parts-*.md` and `metrics-*.md` via `tools/assemble-theme-docs.sh`.
- **Icons** are rebuilt from Tango 0.8.90 (public domain) by
  `tools/icons/build-icons.sh`; edit the mapping or the Aqua pass, not the
  generated `icons/*.dl`.
- **Benchmarks:** `tools/dev bench` runs the frame-contract benches (C1,
  C2, allocations) in release builds, at most 30 s; run it in the jail
  whenever the WindowServer's frame path changes, not on the Linux
  development box, which other work shares. Benches are
  not tests: tests stay under a second each.
- **Wayland protocols:** XML lives in `Protocols/`; `tools/gen-protocols.sh`
  regenerates the committed code. Only permissively licensed XML is
  vendored. Where an interface's own XML is not permissively licensed
  (`gtk-shell1`, `org-kde-appmenu`), the XML here is our own BSD-2 description of
  the interface's facts, copying none of the original's text
  (docs/dev/engineering.md §2.2). KDE's server-decoration needs no XML here:
  wlroots implements it.
- **Sockets:** Unix socket paths are limited to about 108 bytes, so run
  WindowServer experiments with a short `XDG_RUNTIME_DIR` (for example
  under `/run/user/$UID/`), not the scratchpad.
- **The jail is shared:** only one agent at a time may use
  `tools/dev freebsd`; parallel forks stay on Linux.
- **Parallel agents:** give each one its own files (one draw-list file and
  one `tokens/*.plist`), a private theme copy and a private `--scratch-path`.
