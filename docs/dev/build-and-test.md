<!-- SPDX-License-Identifier: BSD-2-Clause -->
# Building, testing and checking

Status: built

How to build Otorongo, run its tests, and run every other check: the FreeBSD jail and VM, the benches,
the smoke scripts, the reference checks, the goldens, and the tools that generate files. The rules these
tools enforce are in [engineering.md](engineering.md).

## 1. Quick reference

```sh
tools/dev test                          # every package, in dependency order (this host)
tools/dev test appkit shell             # some packages
tools/dev freebsd tools/dev test        # the same in the FreeBSD CI jail
tools/dev check                         # repository checks
tools/dev freebsd tools/dev bench       # frame benches, in the jail
tools/check-library-evolution.sh        # a kit survives a library update
tools/smoke/session.sh                  # a real session, end to end, headless
tools/fetch-references.sh               # the Mac OS X 10.2 reference screenshots, into ~/.cache
Packages/otorongo-devtools/.build/debug/otorongo-refcheck scene refcheck/scenes/<name>.plist
```

A change is green when `tools/dev test` passes on Linux **and** in the FreeBSD jail. FreeBSD compiles
code that Linux does not (`#if os(FreeBSD)`), and the two C libraries differ.

## 2. `tools/dev`

`tools/dev` is the developer driver. Package names may be given with or without the `otorongo-` prefix;
with none, a command covers every package. Packages are always handled in dependency order:

`otorongo-platform`, `otorongo-ipc`, `otorongo-services`, `otorongo-coregraphics`, `otorongo-text`,
`otorongo-appearance`, `otorongo-devtools`, `otorongo-windowserver`, `otorongo-appkit`,
`otorongo-samples`, `otorongo-shell`, `otorongo-apps`, `otorongo-integration`.

A new package is added to `ORDER` in the script.

| Command | What it does |
|---|---|
| `tools/dev list` | Prints the packages in dependency order. |
| `tools/dev build [package...]` | `swift build` in each package. The build also **fails on an unmarked use of unsafe code**: it greps the log for the compiler's "uses unsafe constructs but is not marked" warnings, which are only warnings in the modules that do not treat them as errors ([engineering.md §6](engineering.md)). It sees only the files compiled in that build, so a warm build proves nothing about files it did not touch. |
| `tools/dev test [package...]` | The checked build, then `swift test`, per package. Its full log shows both swift-testing's and XCTest's results; read the whole log, not one framework's summary. |
| `tools/dev clean [package...]` | Removes each package's `.build`. |
| `tools/dev check` | Repository checks: every tracked or new `*.swift`, `*.c`, `*.h`, `*.sh` and `tools/dev` has an `SPDX-License-Identifier:` line in its first three lines (`spikes/` and generated `*-protocol.[ch]` files are exempt); and no test source names a scratch file under a literal `/tmp` (`"/tmp/oto…"`, `"/tmp/ows…"`). Prints `check: ok`. |
| `tools/dev bench [package...]` | The bench lane (§4). |
| `tools/dev freebsd <command...>` | Syncs the tree into the FreeBSD CI jail with `rsync` (without `.build`, `.build-sdk`, `.git`, and the bench result files) and runs the command there in the tree's root as the jail's build user, with the toolchain on `PATH` (§3). |

`SWIFT` names the `swift` command to use (default `swift`).

Notes on building:

- Each package is its own SwiftPM root and compiles the kits below it into its own `.build`. There is no
  workspace-wide build.
- After files are added to a package, the first build of a package that depends on it can fail saying the
  new types are not in scope. Build again.
- On FreeBSD the toolchain is in `/usr/local/swift6/usr/local/bin`.
- Tests need the fonts `dejavu` and `noto-basic` installed; text renders differently without them.
- `swift build -c release` of the whole `otorongo-appkit` package fails (`wc-runloop-probe` uses
  `@testable import`). Build its products.

## 3. FreeBSD: the jail and the VM

### 3.1 The CI jail

`tools/dev freebsd <command>` uses a jail named `otorongo-ci` on a FreeBSD build host reached by ssh.

| Variable | Default | Meaning |
|---|---|---|
| `OTO_CI_HOST` | `abyss-build` | The ssh host (an alias in `~/.ssh/config`). |
| `OTO_CI_JAIL` | `otorongo-ci` | The jail. |
| `OTO_CI_USER` | `oto` | The build user in the jail. The tree is synced to its `~/otorongo`. |

The command runs through `doas jexec -U USER JAIL` in a plain `sh`, with `OTO_COMMIT` set to the commit
being measured (the jail has no repository).

The jail is reproducible with `tools/ci/make-jail.sh`, which runs **on the FreeBSD host** as a `wheel`
user with `doas`:

| Subcommand | What it does |
|---|---|
| `create` | Makes a ZFS dataset, extracts a pinned `base.txz` (checked against a SHA-256), installs the packages of `tools/ci/packages.txt`, makes the build user, starts the jail. |
| `start`, `stop`, `status` | Start an existing jail (after a host reboot), stop it, say whether it runs. |
| `destroy` | Stops it and destroys its dataset. |
| `lock` | Prints the installed versions of the CI packages, for `tools/ci/packages.lock`. |

Its settings: `OTO_JAIL` [`otorongo-ci`], `OTO_POOL` [`zroot`], `OTO_JAILS_DS` [`$OTO_POOL/jails`],
`OTO_RELEASE` [`15.1-RELEASE`], `OTO_BASE_SHA256`, `OTO_USER` [`oto`], `OTO_UID` [the invoking user's],
`OTO_PKGS` [`packages.txt` beside the script], `OTO_CACHE` [`~/.cache/otorongo-ci`].

`tools/ci/packages.txt` is the list of packages a FreeBSD build and test host needs (the toolchain
`swift6`, the kits' libraries, wlroots 0.20 and what it needs, fonts, and `foot`, `geany` and `xmessage`
as test clients). `packages.lock` records the versions installed. `kcalc` is not on the list: the Qt
smoke (`xwayland-qt.sh`) and the Qt part of `session.sh` are skipped until it is installed by hand.

Limits of the jail: it has one file system, no root for the build user, no seat and no display. So it
runs the package tests, the benches, the headless smokes, and the ports build without installing
anything ([packaging.md §3.1](packaging.md)). Only one user at a time may use `tools/dev freebsd`: the
sync deletes what the tree does not have.

### 3.2 The local VM

When the build host is unreachable, `tools/ci/vm/` runs the same checks in a local FreeBSD 15.1 amd64
virtual machine under QEMU and KVM (`tools/ci/vm/README.md`).

- Copy the scripts into a VM directory outside the repository, with an ssh key `id_ed25519` and a
  cloud-init NoCloud `seed.iso` that creates a wheel user with that key and passwordless `sudo` and
  touches `~/.cloud-init-done`.
- `provision-amd64.sh` fetches the official cloud image and checks it against `CHECKSUM.SHA512`, boots
  it, installs `tools/ci/packages.txt`, syncs the repository, and runs `tools/dev test` and
  `tools/check-library-evolution.sh`.
- `run-amd64.sh` boots the machine headless (`VM_CPUS`, `VM_RAM`, `VM_DIR`); `ssh-amd64.sh` runs a
  command in it.
- `cross-volume.sh` runs the one test that needs two file systems (`AcrossVolumesTests`: a folder moved
  between volumes), from the machine's UFS root to a tmpfs. The jail has one file system, so the test
  skips there. The script requires that the test passed and was not skipped.

**Power the VM off from inside the guest** (`shutdown -p now`; the scripts do). Killing QEMU loses guest
writes.

## 4. Benches

Benches are not tests: each needs seconds of frames to mean anything, and tests stay under a second
([engineering.md §9](engineering.md)). They measure the frame contract
([windowserver.md §3](../desktop/windowserver.md); the bounds are in its §3.4 and §6.5).

`tools/dev bench [package...]` runs, for each package that has a `tools/bench/<package>.sh`, a
**release** build of it (and of any package a `# bench-needs:` line in the script names) and then the
script on the build directory. The lane's budget is 30 s of bench time, not counting builds; going over
fails it. Results are appended to `bench/<host>-<date>.txt`, which is not committed.

| Script | Lane | What is gated |
|---|---|---|
| `tools/bench/otorongo-windowserver.sh` | C1 `bench-metronome` | at most 5 per mille missed flips; composite cost p99 under 2 ms |
| | C1 `headless` | the real wlroots path: at most 5 per mille missed |
| | `alloc` (`bench-alloc`) | the allocation probe's positive control, then 0 allocations on the scene path |
| | `alloc-serving` | a serving WindowServer with clients attached: 0 allocations by its own code (libwayland, wlroots and the renderer are reported, not gated) |
| | C2 | a healthy client (`oto-present`) beside hostile ones (`oto-adversary`: flood, hard, zombie, deaf, churn): at most 3 missed flips in 600 measured frames after 120 warm-up frames, the load arrived, the healthy client keeps the display's rate |
| | E0 to E5 (`oto-effectbench`) | the effect lanes at 240 Hz with effects on: idle, scale, genie, Exposé, sheet, menu. The hard limits are 40 per mille missed (the idle baseline itself drops a few frames at 240 Hz in a jail in a virtual machine) and composite cost p99 under 4000 µs; a regression shows in the 2-sigma gate on each lane's missed flips and cost. An effect in flight in at least 40 % of the measured frames. `OTO_EFFECT_FRAMES` sets the measured frames (default 192). |
| `tools/bench/otorongo-shell.sh` | C6, menu | the real menu bar in a real headless session at 60 Hz under C2's load: every press gives a sample, and the 99th percentile from press to the flip showing the menu is at most 2 frames |
| | C6, Dock | the real Dock with magnification on: ⌘-Tab and pointer motion over the tiles, each gated the same way |

Each bench is capped at a few seconds by its script.

**The 2-sigma gate** (`tools/bench/gate.sh`) stands beside the absolute limits. Each host keeps its own
history, `bench/<host>-history.txt` (`OTO_BENCH_HISTORY` names another file): one line a figure, `<commit>
<metric> <value>`. The gate looks at the last 30 values of a metric from committed trees (a commit ending
`-dirty` is recorded and not looked at) and, with fewer than 8, gates nothing. A value fails when it is
over mean + 2 × max(standard deviation, floor); only worse counts. Because a healthy run still fails now
and then, a bench reruns once when a value is over and fails only if the rerun is over too.

Run the benches in the jail (`tools/dev freebsd tools/dev bench`) or on a quiet, dedicated host, whenever
the WindowServer's frame path changes. A shared development machine gives noise. One lane by hand:

```sh
Packages/otorongo-windowserver/.build/release/oto-effectbench scale --hz 240 --frames 192 \
    --assert-missed-permille 5 --assert-cost-p99-us 4000
```

## 5. Smoke scripts

A smoke script runs real processes for seconds: a headless session with the real `loginwindow`,
WindowServer, `bootstrapd` and shell, driven by a virtual keyboard and pointer. They are run by hand and
on a new platform ([platforms.md §3.2](platforms.md)), not by `tools/dev test`.

### 5.1 The scripts

Each takes the tree as an optional argument and needs the packages it uses built first (debug, by
default). Each prints its verdict and exits non-zero on failure; one that lacks a program it needs says
"skipped".

| Script | What it proves |
|---|---|
| `session.sh` | A whole session: `loginwindow` starts `bootstrapd` and the WindowServer, then a sample application as a login item; keys reach it; its menus are found through `bootstrapd` and served over MenuWire; the menu bar hides an application and shows the clock; `lsd` starts on first look-up; the Finder draws the desktop and opens folders; the Dock starts an application through `lsd`; `open` starts a GTK application with a file; text is copied and pasted between a native and a GTK application both ways; GTK and Qt menus, notifications and portals where the programs are installed; Log Out ends the session. |
| `staged-session.sh [debug\|release]` | A session from a staged install started by `otorongo-session`: menu bar, Dock, Finder's desktop, and `lsd` finding the installed applications. `OTO_STAGED_PREFIX=DIR` uses an existing install. |
| `services.sh` | A Services round trip between two applications: a requestor chooses TextEdit's service, `lsd` starts TextEdit, and TextEdit gains a window. |
| `greeter.sh` | The login window: a wrong password does not start the session, the right one does. A fake authenticator by default; `OTO_GREETER_PASSWORD=SECRET` asks the system's PAM for the user running the script. |
| `lock.sh` | The screen lock: it covers the output, refuses a wrong password, unlocks on the right one. Fake authenticator. |
| `lock-trigger.sh` | What starts the lock: the system menu's Lock Screen, and the idle time from Screen Effects' setting. |
| `dockbounce.sh` | A click on a tile of an application that is not running makes it hop until the application is up; the Dock follows a preference change posted through `notifyd`. |
| `dockhide.sh` | The Dock's auto-hide: hidden with no exclusive zone, revealed by the pointer at the edge, hidden again after the delay; hiding turned off and on; a move to the left edge. |
| `effects.sh` | With effects on: minimise and restore run the scale effect for its duration; F9 opens Exposé, a click picks a window, Esc closes. Read from the WindowServer's trace. |
| `finder-watch.sh` | A folder made by another program appears in an open Finder window through the folder watcher, well before the 10 s fallback poll. |
| `hotcorner.sh` | Hot corners: a rest of 0.3 s in a corner starts the lock or Exposé as set; a shorter pass does nothing. |
| `activitymonitor.sh` | Activity Monitor and Preview run in a session and, left alone, stay up and use next to no CPU. |
| `systempreferences.sh` | System Preferences: a click on an icon shows its pane, Show All returns; idle, it uses next to no CPU. |
| `systemprofiler.sh` | System Profiler starts by its identifier through `lsd` from `Applications/Utilities`, fills both tabs, and idles. |
| `terminal.sh` | Terminal's emulator draws `vi` and `top` correctly on a pty (no window server). The programs differ on Linux and FreeBSD, so it runs on both. |
| `terminal-session.sh` | The real Terminal in a session: typed keys reach a shell through the seat, AppKit, the key encoder and the pty; ^D ends the shell and the window stays. |
| `textedit-files.sh` | TextEdit saves through the Save sheet and opens through the Open panel, typed with the virtual keyboard. |
| `samples.sh` | The three sample applications as `.app` bundles made by `otorongo-bundle`, started by `lsd`: a document type, Save and Undo over MenuWire, drawing, a Services provider. |
| `xwayland.sh` | Opt-in XWayland: on, an X client gets an Aqua frame and can be minimised; off, there is no Xwayland process, socket or log line. Needs `Xwayland` and `xmessage`. |
| `xwayland-qt.sh` | A Qt application's menus through XWayland: `kcalc` on Qt's xcb platform registers its menu, the bridge pairs it with its window and serves it as MenuWire. Needs `kcalc`. |
| `gtkchooser.sh` | A stock GTK 3 application's file chooser is answered by Otorongo's Open panel through the portal. Needs GTK 3 and a C compiler. |
| `gtktheme.sh` | A stock GTK 3 window wears the installed `Otorongo-Aqua` theme, icons and cursor. Needs GTK 3 and a C compiler. |
| `vt-session.sh [-u USER] [-v VT] [-k]` | As root on a machine with the package, seatd and a display: rc starts the session on a virtual terminal; a switch away and back keeps the compositor, its outputs and the menu bar. Run it from ssh. `-k` leaves the session running. |
| `sdk-client.sh SDKDIR` | A program compiled against the staged SDK's interfaces alone, linked and run ([packaging.md §1.4](packaging.md)). |

`lib-products.sh` (where each program is) and `lib-realsession.sh` (a headless session with the Finder
and, when asked, the Dock) are sourced by the scripts. `gtkchooser.c`, `gtkmenu.c` and `gtktheme.c` are
the GTK test programs, compiled by the scripts.

### 5.2 Where the programs come from

| Variable | Meaning |
|---|---|
| (none) | `Packages/<package>/.build/debug/<product>` of the tree. |
| `OTO_SCRATCH=DIR` | `DIR/<package>-build/debug/<product>`: a private `--scratch-path` per package. |
| `OTO_WS_BUILD`, `OTO_SHELL_BUILD`, `OTO_SVC_BUILD` (or `OTO_SERVICES_BUILD`), `OTO_APPS_BUILD`, `OTO_SAMPLES_BUILD` | A built package's directory, named outright. |
| `OTO_PREFIX=/usr/local` | The **installed** system: programs from `PREFIX/bin`, `PREFIX/libexec/otorongo`, and inside `PREFIX/Applications/*.app`; helpers from `OTO_SMOKE_TOOLS` (default `PREFIX/libexec/otorongo-smoke`). Nothing is read from a `.build` directory. |
| `OTO_BUNDLE`, `OTO_SERVICESSMOKE`, `OTO_FOREIGN` | One tool named outright (`otorongo-bundle`, `oto-servicessmoke`, a built `otorongo-foreign`). |

### 5.3 Against an installed system

```sh
sh tools/smoke/install-helpers.sh [-n] TREE [PREFIX]            # as the building user; needs write access to PREFIX
OTO_PREFIX=/usr/local sh tools/smoke/run-installed.sh [-o OUT] [NAME...]   # as the session's user, not root
```

`install-helpers.sh` builds, in release, the helpers that no package ships (`oto-vkeyboard`,
`oto-vpointer`, `oto-shellprobe`, `otomenu`, `oto-filechooser`, `oto-dockpost`, `oto-servicessmoke`,
`oto-terminalsmoke`, and the samples with their resource bundles) and copies them to
`PREFIX/libexec/otorongo-smoke`. `-n` takes them from release builds already made (a ports work
directory kept with `build-ports.sh -k`).

`run-installed.sh` runs the session smokes and then the foreign-application smokes one after the other
and prints one line each: pass, FAIL or skipped, with the time. Logs go to `OUT/NAME.log`. Each smoke has
a watchdog (`OTO_SMOKE_TIMEOUT` seconds, default 300). Programs of the install that outlive their smoke
are reported ("left running") and stopped; processes that ran before the smoke started (seatd) are left
alone.

### 5.4 Knobs

| Variable | Meaning |
|---|---|
| `OTO_SMOKE_DIR` | The scratch directory of a run. It must be short (Unix socket paths) and on disk. Defaults are under `/var/tmp`, or `/run/user/UID` where that exists. |
| `OTO_SMOKE_SLOW=N` | Every `sleep` lasts N times as long, which also stretches the poll loops; `oto_scale` multiplies frame counts and time limits. For an emulated CPU. |
| `OTO_SMOKE_WAIT`, `OTO_SMOKE_WINDOW_WAIT` | Seconds a script waits for the session or for a window, where it has such a wait. |
| `OTO_SMOKE_TIMEOUT` | The watchdog of `run-installed.sh`. |
| `OTO_SMOKE_KEEP=1` | Keep the scratch directory after a pass. |
| `OTO_SMOKE_DEBUG=1`, `OTO_SMOKE_TAIL=N`, `OTO_SMOKE_WLDEBUG=1` | More output: traces, more lines of a failed log, `WAYLAND_DEBUG` for the file chooser. |
| `OTO_SMOKE_SHOTS=DIR` | `textedit-files.sh` saves screenshots there with `grim`. |
| `OTO_SMOKE_STANDIN=1` | `gtkchooser.sh` answers with a script instead of the real panel. |
| `OTO_SMOKE_REQUIRE_GTK`, `OTO_SMOKE_REQUIRE_GDBUS`, `OTO_SMOKE_REQUIRE_QT` | `session.sh` fails instead of skipping when the GTK, notification or Qt part cannot run. On FreeBSD the GTK and notification parts are always required. |
| `OTO_STAGED_PREFIX`, `OTO_STAGE_HIDE_BUILD` | `staged-session.sh` ([packaging.md §3.3](packaging.md)). |
| `OTO_GREETER_PASSWORD` | `greeter.sh` with real PAM. |

A failed smoke may leave processes running; stop them by process id.

## 6. Reference checks

Every screen and part is checked against its Mac OS X 10.2 reference
([reference-screens.md](reference-screens.md)). The tool is `otorongo-refcheck`, built with `tools/dev
build devtools`; its commands, outputs and the scene recipe format are in
[refcheck/README.md](../../refcheck/README.md).

```sh
otorongo-refcheck compare <ref.png> <render.png> [options]
otorongo-refcheck part <name> --ref <ref-id> --crop x,y,w,h [--state a,b] [--size regular|small|mini]
otorongo-refcheck scene <recipe.plist>
otorongo-refcheck record <name> <compare|part|scene> ...     # as above, and write refcheck/<name>.md
otorongo-refcheck parts                                      # list the parts Appearance can draw
```

Exit status: 0 pass, 1 fail, 2 usage or error. Each run writes the reference, the render, a difference
image, a side-by-side image, an overlay and `report.md` to `refcheck/out/<name>/`, which is git-ignored.

| Variable | Meaning |
|---|---|
| `OTO_REFERENCE_DIR` | Where the reference images are (default `~/.cache/otorongo/reference/macosx102`). |
| `OTO_REF_CACHE` | Where `tools/fetch-references.sh` puts them (the same default). |
| `OTO_THEME_DIR` | A theme directory to read instead of the bundled Aqua. |
| `OTO_LIVESCENE`, `OTO_REFCHECK_APPS` | For live scenes (a real application under a headless WindowServer): the `oto-livescene` executable, and the directory of the scene applications. |

A difference is accepted only inside a recipe's `accepted` region that cites an existing part record.
Never accept one to get a PASS without a recorded part deviation.

## 7. Goldens and fixtures

Golden images guard against regressions after a part or screen has passed its reference check. A golden
test renders and compares with the committed PNG.

`OTO_GOLDEN_UPDATE=<group> swift test` rewrites one group from the current renders:

| Group | Package | What |
|---|---|---|
| `chrome`, `controls`, `containers`, `icons` | `otorongo-appearance` | the theme's parts (`AppearanceTests/Goldens/<group>/`) |
| `appkit` | `otorongo-appkit` | controls and the menu strip drawn by AppKit |
| `banner` | `otorongo-shell` | the notification banner |

`all` rewrites every Appearance group; use it only with a reason, because naming the group keeps an
unrelated change from being frozen by accident. Freeze a golden only after the part passes its reference
check.

Other fixtures:

- `OTO_WIRE_UPDATE=1` regenerates the wire-format fixtures of `OtoIPC` (`WireFixtureTests`), after a
  deliberate format change only: the fixtures define the format, and are shared with other
  implementations.
- `OTO_MENU_PNG=<file>` and `OTO_STRIP_PNG=<prefix>` keep a menu test's renders, to look at.
- `OTO_IT_STDERR=<file>` appends the standard error of the integration tests' helper processes to a
  file.
- The bidirectional-text tables and test fixtures are generated from the Unicode Character Database:
  `tools/unicode/gen-bidi-tables.py UCD_DIR > BidiData.swift`, and `tools/unicode/make-bidi-fixtures.py
  UCD_DIR OUT_DIR`, which samples Unicode's conformance files into fixtures small enough for tests.

Tests make scratch files and sockets under `$TMPDIR` through `Scratch.swift` in each test target (a
`$TMPDIR` longer than 60 bytes is passed over, because of the socket path limit).

## 8. Theme, icons and generated files

| Tool | What it makes |
|---|---|
| `tools/assemble-theme-docs.sh` | `Themes/Aqua/PARTS.md` and `METRICS.md` from `refcheck/parts-*.md` and `refcheck/metrics-*.md`. Edit the group files, then regenerate. |
| `tools/icons/build-icons.sh [TANGO_DIR]` | The icon draw lists in the theme's `icons/`, from the Tango Icon Library 0.8.90 (public domain) with `svg2dl`'s Aqua pass. `tools/icons/mapping.tsv` names each list's file and source. Edit the mapping or the Aqua pass, not the generated `icons/*.dl`. `SVG2DL` names a built `svg2dl`. |
| `tools/foreign/build-gtk-theme.sh OUTDIR` | The GTK 3 and 4 theme `Otorongo-Aqua` (CSS from `tools/foreign`, images drawn from Aqua's parts by `otorongo-foreign`) and the icon and Xcursor theme `Otorongo`. `OTO_FOREIGN` names a built `otorongo-foreign`; `OTO_THEME_DIR` a private Aqua copy. |
| `tools/foreign/install.sh PREFIX` | Installs those themes and an example `settings.ini` under a prefix (`/usr/local`, `~/.local`); `--stage DIR` only builds. |
| `tools/gen-protocols.sh` | The committed Wayland protocol code, from the XML in `Protocols/` with `wayland-scanner`: server headers and Otorongo's own interface tables in `CWlroots`, client code for the in-process test client (`CWaylandTestClient`) and the C test clients (`COtoTestProtocols`), the pasteboard server's client code (`CPasteboardWayland`), and AppKit's client code (`CWaylandProtocols`). Builds need no `wayland-scanner`. |
| `tools/docs/api-coverage.py` | The API coverage document, from the public declarations in the kits' sources (a line scanner, not the compiler's symbol graph). `--check` exits 1 when the file is stale. |
| `tools/screenshot-desktop.sh [OUT.png]` | A picture of the desktop: a real headless session with four applications open, captured by the WindowServer itself (`WindowServer … --capture FILE`). Build everything first. |
| `tools/survey/refpx.py` | Measures pixels in reference screenshots: one pixel, rows, columns, runs, periods, crops. A dependency-free PNG decoder; run with `python3 -I`. |
| `tools/fontstudy/` | The system-font study's tools: ink boxes of words in a reference (`inkwords.py`) and a SwiftPM probe. |
| `tools/make-*-app.sh BUILD_DIR APPLICATIONS_DIR` | Puts a built application into its `.app` bundle with `otorongo-bundle` ([packaging.md §3.3](packaging.md)). |

**The theme** is `Packages/otorongo-appearance/Sources/Appearance/Themes/Aqua` (`Theme.plist`,
`tokens/*.plist`, `parts/*.dl`, `icons/*.dl`, `Fonts/`). Set `OTO_THEME_DIR` to that directory, or to a
private copy, and every program that draws through Appearance reads it without a rebuild. When the
directory cannot be loaded, Appearance says so on standard error and uses the bundled Aqua.

**Protocols.** `Protocols/upstream` holds XML copied from wayland-protocols, `Protocols/wlr` from
wlr-protocols, `Protocols/clients` and `Protocols/appkit` the files the test clients and AppKit use, and
`Protocols/` itself Otorongo's own. Only permissively licensed XML is vendored, with its header kept
([engineering.md §2.2](engineering.md)).

**Scratch directories.** `tools/icons/build-icons.sh`, `tools/foreign/build-gtk-theme.sh`,
`tools/foreign/install.sh` and the two bench scripts put their scratch files under `${TMPDIR:-/tmp}`.
Set `TMPDIR` to a directory on disk before running them ([engineering.md §1](engineering.md)).

## 9. The SDK and library evolution

- `tools/build-sdk.sh` and `tools/stage-sdk.sh` build and stage the SDK; `tools/smoke/sdk-client.sh`
  checks it ([packaging.md §1.4](packaging.md)). What a program outside the repository does with the
  SDK is in [frameworks/overview.md §3.3](../frameworks/overview.md), and the stability rules in its §7.
- `tools/check-library-evolution.sh [workdir]` checks that a kit built with library evolution works as
  an installed library on this system:
  1. it builds `CoreGraphics` as a shared library with `-enable-library-evolution`, emitting only a
     `.swiftinterface`, into a framework-shaped directory;
  2. it builds a client against the interface alone and runs it;
  3. it rebuilds only the library with a different private stored layout for `CGContext`
     (`-D OTO_LAYOUT_PROBE`) and runs the *old* client again.

  It prints `library evolution: ok`. `SWIFTC` and `CC` name the compilers. Without a `workdir` argument
  it makes `oto-abi.*` under `$TMPDIR` (or `/var/tmp`) and leaves it there; remove it afterwards.
- The two-SDK test (the same sample source built with Apple's toolchain on a Mac and on Otorongo) is
  described in [samples/TWO-SDK.md](../../samples/TWO-SDK.md).

## 10. Environment variables

Variables a developer sets. Those of one tool are in its section above (§3.1, §5.2 to §5.4, §6, §7, §8);
these belong to the programs themselves.

| Variable | Read by | Meaning |
|---|---|---|
| `OTO_THEME_DIR` | Appearance | A theme directory to use instead of the bundled Aqua. |
| `OTO_APPKIT_BACKEND` | AppKit | `offscreen` or `wayland` forces the window backend; by default AppKit uses Wayland when a compositor answers and draws offscreen otherwise. |
| `OTO_APPKIT_OWN_WAIT=1` | AppKit | AppKit waits in `poll(2)` itself instead of in Foundation's run loop. Always so on FreeBSD; the variable turns it on elsewhere, for tests. |
| `OTO_RUNTIME_DIR` | OtoIPC | The directory of the session's sockets, instead of the one derived from `XDG_RUNTIME_DIR`. |
| `OTO_APPLICATION_DIRS` | `lsd`, Finder | The colon-separated folders searched for applications. |
| `OTO_AGENTS` | `otorongo-session` | The LaunchAgents directory given to `loginwindow`. |
| `OTO_PREFIX` | `otorongo-session`, the smokes | The install prefix. |
| `OTO_AUTOLOGIN`, `OTO_HEADLESS`, `OTO_RELOGIN` | `otorongo-session` | Log in at once; no display; show the login window again after a log out. |
| `OTO_XWAYLAND=1` | WindowServer | Start XWayland (off by default; also `--xwayland 1`). |
| `OTO_REDUCE_EFFECTS=1` | WindowServer, Dock | No window effects. |
| `OTO_MINIMIZE_EFFECT=genie\|scale` | WindowServer | The minimise effect. |
| `OTO_EXPOSE_KEYS` | WindowServer | The keys that open Exposé (default `F9`). |
| `OTO_MENUBAR_EXTRAS` | SystemUIServer | The menu extras' helper programs to start, as paths separated by `:`; empty starts none. Unset, the ones installed beside SystemUIServer start. |
| `OTO_FILECHOOSER` | `dbus-bridge` | The program that answers the file-chooser portal (default `oto-filechooser`). |
| `OTO_PAM_SERVICE` | login window, lock | The PAM service to ask ([packaging.md §2.2](packaging.md)). |
| `OTO_AUTH_SOCKET`, `OTO_SETTINGS_SOCKET` | `auth-helper`, `settings-helper` and their clients | The helpers' socket paths. |
| `OTO_WS_TRACE=1` | WindowServer | A line per window and effect event, with a millisecond clock, on standard error. |
| `OTO_MENUBAR_TRACE=1`, `OTO_DOCK_TRACE=1`, `OTO_LOCK_TRACE=1`, `OTO_BANNER_TRACE=1` | SystemUIServer, Dock, `oto-lock`, NotificationBanner | A line on standard output for each change of state. |
| `OTO_FINDER_TRACE=1`, `OTO_PREFS_TRACE`, `OTO_TEXTEDIT_TRACE`, `OTO_PROFILER_TRACE`, `OTO_TALLY_TRACE`, `OTO_SCRIBBLE_TRACE`, `OTO_TEXTTOOLS_TRACE` | Finder, System Preferences, TextEdit, System Profiler, the samples | The application's trace, which the smokes read. |
| `OTO_VENDORED_SYNTAX_DIR` | `otorongo-appkit`'s manifest | A local swift-syntax to use instead of the GitHub URL ([packaging.md §1.2](packaging.md)). |
| `OTO_COMMIT` | the benches | The commit a result is recorded under; `tools/dev` sets it. |

`OTO_BOOTSTRAP_FD` and `OTO_OPEN_FILES` are set by `loginwindow` and `lsd` for the processes they start,
not by a developer. `WLR_RENDERER`, `WLR_DRM_DEVICES`, `LIBSEAT_BACKEND` and `XDG_RUNTIME_DIR` are
wlroots', libseat's and the session's own ([platforms.md §2.2](platforms.md)).

A WindowServer run by hand needs a short `XDG_RUNTIME_DIR` (for example under `/run/user/$UID`), because
a Unix socket path is limited to about 104 bytes.
