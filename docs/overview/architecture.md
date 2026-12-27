<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Otorongo: architecture

Status: partly built

Read [vision](vision.md) first. Sections 1 to 7 describe what is built, except where a row or sentence says
"not built". Section 8 states the rules the architecture rests on. Section 9 lists what is open.

## 1. The picture

```
 ┌───────────────────────────── a user session ─────────────────────────────┐
 │                                                                           │
 │  Otorongo apps (ELF, Swift)            Foreign apps (ELF, GTK/Qt/X11)     │
 │  Finder · Dock · SystemUIServer ·      Firefox · GIMP · LibreOffice ·     │
 │  TextEdit · Terminal · Preview ·       Inkscape · mpv · ...               │
 │  System Preferences · 3rd-party .app        │            │                │
 │        │                                    │      D-Bus (menus, portal,  │
 │  ┌─────▼───────────── frameworks ───────┐   │       notifications)        │
 │  │ AppKit  (views, responders, controls,│   │     ┌──────▼──────────┐     │
 │  │          windows, menus, documents)  │   │     │ dbus-bridge      │    │
 │  │ Appearance (theme data → Aqua)       │   │     │ (a bridge, not   │    │
 │  │ Text (layout, editing, undo, RTF)    │   │     │  a bus)          │    │
 │  │ CoreGraphics (Quartz 2D API)         │   │     └──────┬──────────┘     │
 │  │ OtoIPC, OtoPlatform                  │   │            │                │
 │  │ WaylandClient (internal)             │   │            │                │
 │  └──┬─────────────────────────┬─────────┘   │            │                │
 │     │ Wayland                 │ service IPC │            │ service IPC    │
 │  ┌──▼───────────────────────┐ │  ┌──────────▼────────────▼─────────────┐  │
 │  │ WindowServer             │ │  │ services: bootstrapd · pbs ·        │  │
 │  │ (wlroots, Swift)         │◄┼──┤ notifyd · lsd · menus (one service  │  │
 │  │ composition, Aqua frames │ │  │ per application)                    │  │
 │  │ for foreign windows,     │ └─►│                                     │  │
 │  │ input, outputs, shadows  │    └─────────────────────────────────────┘  │
 │  └──┬───────────────────────┘                                             │
 │     │ loginwindow supervises everything above (session leader)            │
 └─────┼─────────────────────────────────────────────────────────────────────┘
       │ DRM/KMS · libinput · seatd · PAM · vt(4)
 ┌─────▼──────────── FreeBSD 15  (or AbyssBSD, same binaries) ─────────────┐
 └──────────────────────────────────────────────────────────────────────────┘
```

Four kinds of thing are drawn here: **frameworks** (libraries in the application's process, called *kits*),
**services** (per-session daemons reached by name), the **WindowServer** (the compositor), and **applications**,
which include the shell. The toolkit is a real library, and every application, the Finder and the Dock included, is
an ordinary client of it.

## 2. Process model

A *session component* is a process `loginwindow` starts and supervises. A *privileged* component is handed a
connection to the WindowServer's second socket (§4).

| Process | Package | Role | Jaguar analogue | Document |
|---|---|---|---|---|
| `loginwindow` | shell | Shows the login window (through `oto-greeter`), then is the session leader: starts and restarts the session's components, hands out privileged connections and service grants, owns Log Out, Restart and Shut Down | `loginwindow` | [session](../desktop/session.md) |
| `oto-greeter` | shell | The login window's panel: name, password, PAM through `auth-helper` | the login window | [session](../desktop/session.md) |
| `oto-lock` | shell | The screen lock's prompt, an `ext-session-lock` client, started on request | the screen saver's password panel | [session](../desktop/session.md) |
| `WindowServer` | windowserver | Wayland compositor: outputs, input, composition, server-drawn Aqua frames for foreign windows, shadows, window layering, effects and Exposé, the privileged shell protocols, opt-in XWayland | WindowServer (Quartz Compositor) | [WindowServer](../desktop/windowserver.md) |
| `bootstrapd` | services | Per-session name registry: a name goes in, a connection comes out; starts services on demand | the `mach_init` bootstrap server | [services](../desktop/services.md) |
| `pbs` | services | Pasteboard server; reaches foreign applications' copies through `ext-data-control` | `pbs` | [services](../desktop/services.md) |
| `notifyd` | services | Distributed notifications (`NSDistributedNotificationCenter`) | `notifyd` | [services](../desktop/services.md) |
| `lsd` | services | Launch Services: indexes `.app` bundles and `.desktop` entries, document types and Services; launches applications and answers "open this" | Launch Services | [services](../desktop/services.md) |
| `dbus-bridge` | services | Answers *only* for Otorongo's own services over the D-Bus wire: GTK and Qt menus, desktop portals, notifications | none | [foreign applications](../desktop/foreign-apps.md) |
| `settings-helper` | services | Root daemon outside the session: carries out typed plans from System Preferences for administrators | Authorization Services helpers | [services](../desktop/services.md) |
| `auth-helper` | services | Root daemon outside the session: asks PAM for the greeter and the lock, because an ordinary user cannot read the password database | none | [services](../desktop/services.md) |
| `SystemUIServer` | shell | The menu bar: the system menu, the front application's menus, and the menu extras on the right | SystemUIServer and the menu bar | [shell](../desktop/shell.md) |
| `oto-menuextra-clock`, `oto-menuextra-volume` | shell | Menu extras: each sends its title, image and menu to `SystemUIServer`, which draws them | menu extras | [shell](../desktop/shell.md) |
| `Dock` | shell | The Dock, minimised windows, application switching, the Force Quit window | Dock | [shell](../desktop/shell.md) |
| `Finder` | shell | Desktop icons and background, file browsing, the Trash | Finder | [shell](../desktop/shell.md) |
| `NotificationBanner` | shell | Draws foreign applications' notifications as banners | none | [foreign applications](../desktop/foreign-apps.md) |
| `oto-filechooser` | shell | The Open and Save panel a foreign application gets through the portal | none | [foreign applications](../desktop/foreign-apps.md) |
| System Preferences, TextEdit, Terminal, Preview, Activity Monitor, System Profiler | apps | Bundled applications | the same | [applications](../desktop/applications.md) |

Command-line programs: `open`, `defaults`, `otorongo-bundle` (makes a `.app` from a SwiftPM build), `otomenu`
(reads and drives an application's menus), `otorongo-session` (the installed launcher script for `loginwindow`).
Their manual pages are in `docs/man/`.

Not built: a helper that mounts volumes, and menu extras for battery, network, displays and eject.

The names are working names ([vision §9](vision.md)).

## 3. Framework stack

Bottom to top. Each layer imports only layers below it. Details are in
[frameworks](../frameworks/overview.md).

| Layer | Modules | For applications? | Notes |
|---|---|---|---|
| 0. Platform | `OtoPlatform` over the C target `COtoPlatform` | no (SPI) | The one `fork`/`exec` path (`Spawn`), descriptor passing, peer credentials, sealed shared memory, PAM, virtual terminals. Everything that differs between FreeBSD, AbyssBSD and Linux is here. |
| 1. IPC | `OtoIPC` | no (SPI) | Message framing over `SOCK_SEQPACKET`, the bootstrap client, and the wire types of every service: menus, pasteboard, notifications, Launch Services, Services, settings plans. |
| 2. Graphics | `CoreGraphics` | yes | The Quartz 2D API over a private cairo backend; image decoding (PNG, JPEG, GIF, TIFF). Geometry types come from Foundation. See [CoreGraphics](../frameworks/coregraphics.md). |
| 3. Text | `OtoText` (fonts, shaping, line breaking, bidirectional text), `OtoTextModel` (editing), `OtoUndo` (`UndoManager`), `OtoAttributes`, `OtoRTF` | `UndoManager` yes; the engine is SPI | HarfBuzz, FreeType and fontconfig. The public face of text is AppKit's text classes. See [text](../frameworks/text.md). |
| 4. Appearance | `Appearance` | no (SPI) | Theme tokens and draw lists; paints control *parts*, not controls. AppKit and the WindowServer both draw from it. See [appearance](../frameworks/appearance.md). |
| 5. Window-server client | `WaylandClient` | no (SPI) | Registry, xdg-shell, layer shell, buffers, input, data device, text input, Otorongo's protocols when the compositor offers them. |
| 6. AppKit | `AppKit`, with `OtoRuntime` (`Selector`, action tables, the `@Responder` macro) | yes | See [AppKit](../frameworks/appkit.md). |

Core services (run loop, property lists, user defaults, bundles, notification centre) are the toolchain's
Foundation, used as shipped: Otorongo changes no Foundation code. Where Foundation lacks a class (`UndoManager`),
a kit supplies it under the same name.

Applications import `AppKit`, and `CoreGraphics` if they draw, and nothing marked SPI.

Not built: `QuartzCore` (a display link over presentation feedback) and a `CoreText` face of the text engine. Both
are designed for [the macOS personality](../designs/macos-personality.md).

## 4. Communication paths

| From, to | Transport | Format |
|---|---|---|
| Any client ↔ WindowServer | Wayland, socket `wayland-0` | Standard protocols, plus Otorongo's optional extensions: `otorongo-menu-v1`, `otorongo-window-v1` (sheets, drawers), `otorongo-application-v1` (hide, activate), `otorongo-workspace-v1` |
| Shell ↔ WindowServer (privileged) | Wayland on a second socket, `wayland-privileged`, mode 0600. `loginwindow` connects and passes the connection to a privileged component as descriptor 3. The WindowServer keeps only connections made by its parent or itself, checked by peer credentials. | `otorongo-shell-v1`, layer shell, screen copy, foreign-toplevel management, output management, session lock, data control |
| Application ↔ service | Unix `SOCK_SEQPACKET`. The client asks `bootstrapd` for a name and gets a connected descriptor; `bootstrapd` gives the service the client's credentials. | One message per record, typed fields, at most 64 KiB; descriptors by `SCM_RIGHTS`; larger payloads as sealed shared memory. Hand-written typed codecs, one file per service in `OtoIPC`. |
| Menu bar ↔ an application's menus | As above. The application registers `menus.<bundle id>.<pid>`; the bar learns the address of the front application from the WindowServer (`otorongo-shell-v1`). | MenuWire |
| Foreign application ↔ Otorongo | The D-Bus wire protocol to `dbus-bridge`; Wayland to the WindowServer (`gtk_shell1`, KDE's appmenu and server-decoration protocols) | `org.gtk.Menus`, `com.canonical.dbusmenu`, `org.freedesktop.portal.*`, `org.freedesktop.Notifications` |
| System Preferences → `settings-helper`; greeter and lock → `auth-helper` | Unix sockets under `/var/run/otorongo/` | Typed plans and requests, as bytes with a version; never a command string |
| Persistent state | Files | `<domain>.plist` in `$XDG_CONFIG_HOME` (`~/.config`), read and written by Foundation's `UserDefaults` and by `defaults(1)` |

No path in this table is a bus. `bootstrapd` hands out connections and then steps aside; it never routes messages
(§8.5). Without `bootstrapd` (a nested run, a test, another compositor), a service listens on
`$XDG_RUNTIME_DIR/otorongo/<name>.sock` and clients connect there.

## 5. File system layout

Mac-shaped where users and developers see it, FreeBSD-shaped (`hier(7)`, ports) where the system manages it.
`PREFIX` is `/usr/local`. The layout is what `tools/stage-install.sh` stages and the ports package
([packaging](../dev/packaging.md)).

| Path | Contents |
|---|---|
| `PREFIX/bin/` | `loginwindow`, `WindowServer`, `open`, `defaults`, `otorongo-bundle`, `otorongo-session` |
| `PREFIX/lib/otorongo/` | The kits as shared libraries, one copy for every program, registered with `ldconfig` |
| `PREFIX/libexec/otorongo/` | The session's components and services, and the resource bundles (theme, fonts) they read |
| `PREFIX/share/otorongo/LaunchAgents/` | Property lists of services started on demand |
| `PREFIX/Applications/` | `.app` bundles. The Finder presents this directory as the top-level Applications. |
| `PREFIX/etc/rc.d/`, `PREFIX/etc/pam.d/otorongo` | The session's and the helpers' `rc.d` scripts; the PAM service |
| `~/Applications` | A user's own `.app` bundles |
| `$XDG_CONFIG_HOME/<domain>.plist` | Preferences, one property list per domain |
| `$XDG_RUNTIME_DIR/otorongo/` | Sockets `wayland-0`, `wayland-privileged`, `bootstrap.sock`; the file `x-display` when XWayland is on |
| `/var/run/otorongo/` | Sockets of `settings-helper` and `auth-helper` |

`lsd` searches `~/Applications`, `/usr/local/Applications`, `/Applications` and `/System/Applications`, and the XDG
data directories for `.desktop` entries; `OTO_APPLICATION_DIRS` overrides the first list. `/Applications` is an
optional symbolic link a site may add; nothing ships or assumes it.

`loginwindow` finds the components in `libexec/otorongo` beside the `bin` it is started from. A development tree
runs from `.build/` through environment overrides ([build and test](../dev/build-and-test.md)).

The Finder shows a Mac-like root (`Applications`, `Library`, `System`, `Users`) as a *presentation* over the real
tree: `/home` appears as Users. Nothing is moved or bind-mounted ([shell](../desktop/shell.md)).

A native bundle's executable is `Contents/FreeBSD/<CFBundleExecutable>` (`Contents/Linux` on a development host),
because from there the toolchain's `Bundle.main` finds the bundle's `Info.plist` and resources
([services](../desktop/services.md)).

## 6. Packages, build and repository shape

Otorongo is **several SwiftPM packages, not one**. The kits are packages of their own, so that:

- a third-party application depends only on the kits it uses;
- the macOS personality can rebuild exactly the kits as Mach-O, without the shell;
- the boundary between a kit and its users is visible in the source.

### 6.1 The packages

All are under `Packages/`. "Depends on" lists package dependencies; system libraries are named in the notes.

| Package | Products | Depends on | Kind |
|---|---|---|---|
| `otorongo-platform` | `OtoPlatform` | none | support library (SPI) |
| `otorongo-ipc` | `OtoIPC` | platform | support library (SPI) |
| `otorongo-coregraphics` | **`CoreGraphics`** (cairo, libjpeg-turbo) | none | **kit** |
| `otorongo-text` | `OtoTextKit`: `OtoText`, `OtoTextModel`, `OtoUndo`, `OtoAttributes`, `OtoRTF` (FreeType, HarfBuzz, fontconfig) | coregraphics | **kit** (engine SPI) |
| `otorongo-appearance` | `Appearance` with the Aqua theme as resources; `ForeignTheme` (the GTK, icon and cursor theme generator's library) | coregraphics, text | support library (SPI), used by AppKit *and* the WindowServer |
| `otorongo-appkit` | `OtoAppKit`: **`AppKit`**, `OtoRuntime`, `WaylandClient`; the macro `AppKitMacros` (libwayland-client, xkbcommon) | platform, ipc, coregraphics, text, appearance; swift-syntax for the macro only | **kit** |
| `otorongo-windowserver` | `WindowServer`; the library `WindowServerCore`; test clients and benches (`oto-present`, `oto-adversary`, `oto-vpointer`, `oto-vkeyboard`, `oto-livescene`, `oto-effectbench`, ...) (wlroots 0.20, libwayland-server, pixman, xkbcommon, xcb) | platform, ipc, coregraphics, text, appearance | system |
| `otorongo-services` | `bootstrapd`, `lsd`, `pbs`, `notifyd`, `dbus-bridge`, `settings-helper`, `auth-helper`, `open`, `otomenu` | platform, ipc | system |
| `otorongo-shell` | `loginwindow`, `SystemUIServer`, `Dock`, `Finder`, `NotificationBanner`, `oto-greeter`, `oto-lock`, `oto-filechooser`, the menu extras | platform, ipc, coregraphics, text, appearance, appkit | system applications |
| `otorongo-apps` | `TextEdit`, `Terminal`, `Preview`, `ActivityMonitor`, `SystemPreferences` and its panes (`PrefPaneKit`, `SystemPreferencesPanes`), `SystemProfiler` | platform, ipc, coregraphics, text, appearance, appkit | bundled applications |
| `otorongo-devtools` | `otorongo-refcheck`, `svg2dl`, `otorongo-bundle` and its SwiftPM plugin, `defaults`, `otorongo-foreign` | coregraphics, text, appearance | tools |
| `otorongo-samples` | `CurrencyConverter`, `Tally`, `Scribble`, `TextTools`, built against the public API only | appkit, coregraphics, text | samples |
| `otorongo-integration` | tests only: real applications under a headless WindowServer run as a process | the kits, ipc, platform, services | tests |

Not built: `otorongo-quartzcore` (§3).

Rules:

- **Kits depend only downward**: platform → ipc → CoreGraphics → text → appearance → AppKit. A kit never imports
  the WindowServer, the services, the shell or the applications, so the personality can take the kits alone.
- **The WindowServer does not depend on AppKit.** It shares `Appearance` (for the frames of foreign windows) and
  `OtoIPC`. Tests that need both live in `otorongo-integration`, which runs the WindowServer as a process.
- **What is not for applications is SPI.** `OtoPlatform`, `OtoIPC`, `OtoText`, `Appearance` and `WaylandClient` are
  public products so that sibling packages can use them, and their declarations are marked `@_spi(Otorongo)`.
  Cross-package internals use SPI instead of `internal`.
- **Each kit product is a dynamic library**, and products that share targets are one product (`OtoTextKit`,
  `OtoAppKit`): two products that each carried a copy of a class would make two types of it. An installed system
  has one set of kit libraries in `PREFIX/lib/otorongo`.
- **Kits are built with library evolution** (`-enable-library-evolution`), so that an application built against
  one version of a kit keeps running when the kit is updated. Hot paths stay inside one kit; a type is `@frozen`
  only where its layout is truly fixed (geometry, closed enumerations). The SDK ships `.swiftinterface` files
  ([packaging](../dev/packaging.md)).
- A kit's major version changes only for a source-breaking or ABI-breaking change.

### 6.2 One repository

All packages live in this repository, under `Packages/<name>/`, each with its own `Package.swift`, and refer to one
another by **path** dependencies. That keeps a change across kits atomic. There is no root `Package.swift`;
`tools/dev build|test [package…]` builds them in dependency order. A kit whose API has settled can move to its own
repository by switching its dependents from `path:` to `url:` and a version, with no source change.

AbyssBSD holds this repository as a git submodule and builds its installer on `otorongo-platform`, `otorongo-ipc`
and the kits. A change that breaks their API breaks that installer.

### 6.3 Build, test, ship

- Toolchain: Swift 6.4 from FreeBSD's `swift6` package. The only dependency fetched by SwiftPM is swift-syntax,
  for the macro; a ports build takes it from a vendored copy (`OTO_VENDORED_SYNTAX_DIR`).
- Resources are found through `Bundle`, never relative to `.build/`.
- Tests use swift-testing and each runs in a fraction of a second. Benchmarks and real-session smoke scripts are
  separate lanes. A change is green only when it is green on Linux and on FreeBSD
  ([build and test](../dev/build-and-test.md)).
- Golden images are frozen only after the part passes its reference check
  ([reference screens](../dev/reference-screens.md)).
- Packaging is a ports overlay in `ports/`, built from one source tree: `x11/otorongo` (the desktop, its
  applications and the kit libraries), `devel/otorongo-devel` (the SDK and `otorongo-bundle`),
  `x11/otorongo-foreign` (the Firefox policy and the GTK, icon and cursor themes) and `lang/swift-runtime` (the
  Swift runtime libraries without the toolchain). It is not one port per package, because a SwiftPM path dependency
  compiles its dependencies from source, so each port would rebuild everything below it
  ([packaging](../dev/packaging.md)).
- Documents for the people who use and build on Otorongo: the [user guide](../guide/user-guide.md),
  [coming from Cocoa](../guide/coming-from-cocoa.md), the API coverage table generated by
  `tools/docs/api-coverage.py`, and the manual pages in `docs/man/`.

## 7. Cross-cutting rules

1. **Bytes, not Characters, for wire and file formats.** A parser that reads a byte format as `String` sees
   graphemes: CRLF is one `Character`, and `hasPrefix` compares by `Character`. Formats are parsed as `[UInt8]`,
   and only decoded text becomes `String`.
2. **No allocation on the frame path** of the WindowServer's own code. An allocation counter with a positive
   control enforces it in the benchmark lane. libwayland, pixman and wlroots allocate by design and are reported,
   not gated.
3. **Listener lifetimes.** Every Wayland listener structure outlives the object it listens to, and every event at
   the bound version has a handler ([WindowServer](../desktop/windowserver.md)).
4. **Feature probing.** Every protocol, DRM capability and version is probed at run time, and a bound version is
   capped against one table (`WaylandClient`'s `Display.versionCaps`).
5. **No silent stubs.** An API that is not implemented is absent, so that code using it does not compile. Something
   a kit accepts and cannot honour says so once per process on standard error and then does the nearest documented
   thing (`Unsupported.note`, in `CoreGraphics`, shared by the kits above it).
6. **One `fork`/`exec` path** (`Spawn`, in `COtoPlatform/oto_spawn.c`). After a fork the child calls only
   async-signal-safe functions and nothing in a library for the first time: on FreeBSD even a first `write` can
   block the child on the run-time linker's lock.
7. **Untrusted input does not take the session down.** Parsers of files and of other processes' messages have
   length and nesting limits and fail with an error. A peer is never trusted for its identity: credentials come
   from the kernel.
8. **Privilege is checked by credentials, not by file mode.** A socket of mode 0600 stops only other users; the
   privileged Wayland socket, the root helpers and `bootstrapd`'s system names each check who is on the other end.
9. **Tests run in fractions of a second.** No test takes a second, and there are no stress or race tests;
   properties such as fork safety are argued in comments ([engineering](../dev/engineering.md)).
10. **System differences stay behind `otorongo-platform`** or in the shell's code for that system, never in a kit:
    virtual terminals, `rc.d`, device names.

## 8. Decisions the architecture rests on

Each is a rule with its reason. The document named treats it in depth.

### 8.1 Swift, on amd64 and aarch64 only

Otorongo is written in Swift, with C shims only where Swift cannot express something, and supports amd64 and
aarch64. The reason is the audience (Mac developers) and the personality, whose runtime hosts Swift and targets the
same two instruction sets. See [vision §8](vision.md).

### 8.2 BSD-2-Clause and clean provenance

All code is BSD-2-Clause with SPDX headers. GPL code is never consulted. Apple's public documentation is the
reference for API; a protocol's facts may be read to write Otorongo's own description of it. Every dependency is
recorded in `LICENSES.md` before it is added. The reason is that AbyssBSD and other BSDs must be able to adopt the
code. See [engineering](../dev/engineering.md).

### 8.3 The framework API is class-based and selector-shaped

Public framework classes descend from Foundation's `NSObject`, use Apple's names in the modern SDK's Swift
spellings, and work by named `Selector` (target-action, delegates, the responder chain, validation). Public API
avoids what Objective-C cannot express. The reason is that Mach-O programs reach the same classes through the
Objective-C runtime by those names and selectors, and that the Swift source is the description from which AppKit
is written in Objective-C. See [frameworks](../frameworks/overview.md), [the macOS
personality](../designs/macos-personality.md) and [Objective-C](../designs/objective-c.md).

### 8.4 Standard Wayland protocols first

Everything AppKit needs to work correctly uses standard protocols only, and AppKit draws its Aqua window frame
itself (client-side). The WindowServer draws Aqua frames only for foreign windows that ask for a server-side
frame. Otorongo's own protocols are probed enhancements: without `otorongo-menu-v1` an application's menus are a
strip inside its window, without `otorongo-window-v1` a sheet is a centred modal panel, without
`otorongo-application-v1` hiding an application only takes its windows down. Shell-only protocols are offered only
on the privileged socket. The reason is that Otorongo applications, and later the personality's, must look right
under any compositor. See [WindowServer](../desktop/windowserver.md).

### 8.5 No message bus

Services are found through `bootstrapd`: look up a name, get a connected descriptor, then talk directly.
`bootstrapd` never routes. Distributed notifications are a service (`notifyd`), not a broadcast medium. D-Bus
exists only as `dbus-bridge`, which answers for Otorongo's own services and never connects one application to
another. The reason: a session bus is ambient authority and a party line, and a name registry maps one-to-one onto
Mach bootstrap and send rights in the personality. A foreign application that needs a real bus to talk to another
application loses that feature. See [services](../desktop/services.md).

### 8.6 Real `.app` bundles and property-list preferences

Every application is a `.app` bundle with `Contents/Info.plist` and the standard `CFBundle*`, `LS*` and `NS*` keys,
plus `OTO*` keys for facts of Otorongo's own. Preferences are `UserDefaults` domains, one property list per domain,
with `defaults(1)` to read and write them. An application known only by a `.desktop` entry is indexed by `lsd` as
if it were a bundle, and nothing of it goes through a shell. The reason is that Mac developers expect these, and
that Launch Services can then index native, foreign and Mach-O applications in one way. See
[services](../desktop/services.md).

### 8.7 Several packages

§6.

### 8.8 Install layout

Applications install in `/usr/local/Applications`, inside the ports `PREFIX`, so that packages need no directory at
the root of the file system; the Finder presents it as the top-level Applications. The rest follows `hier(7)`
(§5). See [packaging](../dev/packaging.md).

### 8.9 Working names

User-visible names are working names kept in one table, so that a rename is mechanical. See
[vision §9](vision.md).

## 9. Open items

- No kit is installed as a `.framework` bundle; the kits are shared libraries in `PREFIX/lib/otorongo`, and the
  SDK is a directory of interfaces and module maps ([packaging](../dev/packaging.md)).
- Service codecs are written by hand. An interface description language that generates them (the role `mig` has on
  a Mac) is not built.
- No parser runs in a sandbox. Capsicum is not used.
- The library-evolution check (`tools/check-library-evolution.sh`) exercises `CoreGraphics` only. AppKit's emitted
  interface is built with `-no-verify-emitted-module-interface`, because the verifier cannot see AppKit's C
  modules from SwiftPM; `tools/smoke/sdk-client.sh` checks that a client builds from the shipped interfaces.
- `.desktop` entries are indexed in memory by `lsd`; no `.app` bundle is written to disk for them.
- Preferences are stored where the toolchain's Foundation puts them (`$XDG_CONFIG_HOME`). Presenting that folder
  as `~/Library/Preferences` in the Finder is not built.
- Launch agents are read from the directory `loginwindow` is given (`--agents`); the default in code,
  `/usr/local/Otorongo/System/Library/LaunchAgents`, is not a directory the packages install.
