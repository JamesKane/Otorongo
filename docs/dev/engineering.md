<!-- SPDX-License-Identifier: BSD-2-Clause -->
# Engineering: the rules for code in this repository

Status: reference

These rules bind every change. How to build, test and check is in
[build-and-test.md](build-and-test.md); what the frameworks' public API looks like is in
[frameworks/overview.md](../frameworks/overview.md).

## 1. Language and toolchain

- Otorongo is written in **Swift 6.4**, with C for shims over system libraries and for the code that runs
  between `fork` and `exec` (§8). The Swift language mode is 6 (strict concurrency).
- Supported instruction sets are **amd64 and aarch64**. Nothing in the tree is specific to one, and
  nothing may become so without a reason stated beside it.
- **FreeBSD 15 is the first system and the reference.** AbyssBSD runs the same binaries. Linux is a
  development host: everything builds and the tests run there. "Green" means green on Linux **and** on
  FreeBSD ([build-and-test.md §1](build-and-test.md)).
- On FreeBSD amd64 the toolchain is the `swift6` package, installed in
  `/usr/local/swift6/usr/local/bin`. FreeBSD has no `swift6` package for aarch64; aarch64 binaries are
  cross-built ([packaging.md §3.4](packaging.md)).
- SwiftPM's default build system on FreeBSD is Swift Build, which puts products in
  `.build/out/Products/<Config>-freebsd-<arch>/`, not `.build/debug`. No code may find a resource by
  path arithmetic from the build directory (§3.5).
- What only one system has (virtual terminals, `rc.d`, device names) stays behind `otorongo-platform`,
  or in the shell's own code for it. It is never in a kit.
- Temporary files go on disk, under `.build`, `~/.cache` or `/var/tmp`, never under a literal `/tmp`
  (it is memory on the development host). Tests use `$TMPDIR` (§9).

## 2. Licence and provenance

### 2.1 The licence

- Otorongo's code is **BSD-2-Clause**. The copyright holder is "the Otorongo authors" (`LICENSE`).
- Every source file (`*.swift`, `*.c`, `*.h`, `*.sh`) carries an `SPDX-License-Identifier:` line in its
  first three lines; `tools/dev check` enforces it. Generated protocol code is licensed as its XML.
- A file derived from an MIT- or ISC-licensed source carries that licence's SPDX identifier and keeps
  the original copyright notice, with the Otorongo authors after it. MIT and ISC sources may be used as
  BSD-licensed ones are.
- No Apple artwork, fonts or screenshots are shipped. The reference screenshots are never committed
  ([reference-screens.md §3](reference-screens.md)).

### 2.2 What may be consulted

| Source | Rule |
|---|---|
| GPL code, Darling in particular, and GPL compositors | **Never consulted.** |
| GNUstep's sources (LGPL; its tools, examples and configuration are GPL) | Not consulted for code of our own. Compiling against its installed headers is using it, and is allowed (below). |
| Apple's APSL-2.0 sources (CoreFoundation, objc4 and the like) | Allowed. The APSL binds its own files and not the work around them. A file taken from them stays under the APSL, in a directory of its own kind, with no text of ours in it. |
| Apple's public documentation; the shape of the public API as published (class, method and constant names, declared behaviour) | Allowed. |
| Cocotron (MIT), BSD-, MIT-, ISC- and Apache-2.0-licensed code | Allowed, with attribution as in §2.1. |
| ADE, the earlier desktop by the same author | Allowed (§2.3). |

**An LGPL library may be used only if it is linked dynamically.** No LGPL source or object file goes
into this repository or into one of our binaries: never static, never vendored. cairo is used under its
MPL-1.1 option. GNUstep's Foundation (`gnustep-base`) may be linked this way, built without `libbfd`
(with it the whole library becomes GPL); nothing of ours links, copies from or ships its GPL tools.
`libobjc2`, the Objective-C runtime from the same project, is MIT and may be used. Neither is used yet.
Each library one of them brings along is checked and listed in [LICENSES.md](../../LICENSES.md) before
it is added.

**A protocol is an interface, and an interface cannot be restricted by a licence.** A protocol
description under a copyleft licence (GTK's `gtk-shell.xml`, KDE's application-menu protocol) may be
read for **the facts of the interface** only: the names of interfaces, requests, events and
enumerations, their order, versions, argument types and values. Otorongo then writes **its own protocol
file** from those facts, BSD-2-Clause, with only what it needs. None of the original's comments,
descriptions or other prose is copied, and the original is not vendored. `Protocols/gtk-shell1.xml` and
`Protocols/org-kde-appmenu.xml` are such files. The same holds for D-Bus interfaces (the notification
and menu interfaces `dbus-bridge` speaks): the interface is implemented from its published description,
and no one's code is read.

Other protocol XML is vendored only when permissively licensed, with its header kept: wayland-protocols
and wlr-protocols files under `Protocols/upstream`, `Protocols/wlr`, `Protocols/clients` and
`Protocols/appkit`. Otorongo's own protocols (`Protocols/otorongo-*-v1.xml`) are MIT, like the Wayland
protocols they sit beside.

### 2.3 Code taken from ADE

ADE is the earlier Jaguar-style desktop by the same author, in AbyssBSD's repository
(`https://github.com/JamesKane/AbyssBSD`). Its Swift version is the tree at commit `e329b0c2^`
(`desktop/` there; the Qt menu code is at `894c55a9^`). Its owner relicensed the imported Swift code
BSD-2-Clause; its protocol XML is MIT and keeps its MIT header. A file taken from it says so in its
header, with the source path.

| ADE module | In Otorongo | What changed |
|---|---|---|
| `cplatform`, `cproc`, `spawn` | `otorongo-platform` (`COtoPlatform`, `OtoPlatform`) | Every fork is in C, made with `_Fork`; every child resets signals by raw system call. Spawn-as-user and run-and-wait are gone (§8). |
| `currentipc` | `otorongo-ipc` (`OtoIPC`) | The framing is kept; the transport is `SOCK_SEQPACKET`, where a truncated record closes the connection. |
| `menumodel`, `menuwire`, `abyss-menu-v1.xml` | `OtoIPC` (the menu model and MenuWire), `Protocols/otorongo-menu-v1.xml` | Renamed; the wire format is kept, its fixtures regenerated. |
| `textmodel` | `otorongo-text` (`OtoTextModel`) | As it was, with its tests and the cross-language fixtures. |
| `ctext`, `aquadraw/Text.swift` | `otorongo-text` (`COtoText`, `OtoText`) | Font objects in place of a global face chain. Two FreeType faces per font, fallback by coverage (§10.1). |
| `aquadraw` (draw-list parser, theme loader, legibility, OKLCH mixing) | `otorongo-appearance` | The parser and the colour mixing are kept. The runner is written over `CoreGraphics`; the schema is named tokens in property lists. |
| `svgimport`, `svg2dl` | `otorongo-devtools` (`SVGImport`, `svg2dl`) | Extended for Inkscape SVGs, with an Aqua pass. |
| `surface`, `cwayland` | `otorongo-appkit` (`WaylandClient`, `CWaylandProtocols`) | One listener per type, not per object; no poll loop of its own (the connection is a source on the main run loop). |
| `undertow`, `undertowbin`, `cwlroots` (a subset) and its test clients | `otorongo-windowserver` (`WindowServerCore`, `CWlroots`, `oto-present`, `oto-adversary`, `oto-vkeyboard`, `oto-vpointer`, `oto-lockclient`) | Backend, seat, scene, frame clock, layer shell, session lock and the standard protocols, adapted. |
| `anchor` | `otorongo-shell` (`LoginWindowCore`) | The supervision rules and the use of process descriptors; not its plan format. |
| `dbusmenus`, `dbus`, `dbusbridge` | `otorongo-services` (`DBusWire`, `DBusBridgeCore`) | Adapted, with the reader defects below corrected. |
| `terminal` | `otorongo-apps` (`TerminalEngine`) | The terminal parser, screen, selection and key encoding. The user interface is AppKit's. |

**Not taken:** ADE's look. Its draw lists' values (geometry, gradients, colours), its theme, its icons
and its golden images are not in Otorongo: every part is drawn from measurements of the Mac OS X 10.2
references ([reference-screens.md](reference-screens.md)), and the icons are built from the Tango Icon
Library. ADE's toolkit and applications (`aqua`) are not taken either: they have no view, responder or
control hierarchy. Its blur and noise C code is replaced by `CGBackend`. Its agent, jail and installer
code is outside Otorongo's scope.

**Defects of the ADE code that must not return.** Code adapted from ADE is checked against this list:

- A file with CRLF line ends read as one line (configuration and settings readers).
- A D-Bus reader hung or crashed by a peer; a bridge failing every descriptor.
- A menu service blocking on a stalled subscriber; a retitled command losing a field.
- A prefix compared by `Character` instead of by bytes (§5).
- A compositor forgetting the place of a window that closed itself.
- A trap on a size read from the wire.
- Find Previous missing a match at the end of the text.
- A call that allocates (`strdup`) between `fork` and `exec` (§8).

### 2.4 Dependencies

`LICENSES.md` is the dependency register. **Every dependency is listed there before it is added**, with
its licence, who uses it and how it is linked. Dependencies are permissive or weak-copyleft system
libraries, linked dynamically. The only SwiftPM dependency fetched from outside the repository is
swift-syntax, for AppKit's macros at build time; the ports vendor it
([packaging.md §1.2](packaging.md)).

Picture formats need no further library: PNG goes through cairo, JPEG through libjpeg-turbo, and GIF
and TIFF are read by Otorongo's own code from the formats' published layouts.

## 3. Packages and dependencies

### 3.1 Several packages, one direction

The code is several SwiftPM packages under `Packages/`
([architecture.md §6.1](../overview/architecture.md)). Their order is the list in
[build-and-test.md §2](build-and-test.md).

- A kit (`otorongo-platform`, `otorongo-ipc`, `otorongo-coregraphics`, `otorongo-text`,
  `otorongo-appearance`, `otorongo-appkit`) depends only on kits below it. A kit never depends on the
  shell, the services or the WindowServer.
- Dependencies between packages are `path:` dependencies. Nothing in the repository may depend on a
  file outside it.
- A system library reaches Swift through a `.systemLibrary` target with `pkgConfig:`. Only such a
  target can carry pkg-config flags, and targets that depend on it inherit them.
- AbyssBSD's installer is built on `otorongo-platform`, `otorongo-ipc` and the kits. A change that
  breaks their API breaks it.

### 3.2 Kit products are dynamic libraries

Every kit's library product is `type: .dynamic`. Targets that would otherwise be shared by two products
are in one product (`OtoTextKit` for the text targets, `OtoAppKit` for AppKit, `OtoRuntime` and
`WaylandClient`), because each product that contains a target carries its own copy of it, and two
copies of a class are two types at run time. A program names every kit product whose symbols it uses;
the linker does not look through a library's own dependencies.

### 3.3 Foundation

The toolchain's stock Foundation is used as it is. There is no patched or shadow Foundation.

| Used from Foundation | Note |
|---|---|
| `NSObject` | The root class of the frameworks' classes. |
| `CGFloat`, `CGPoint`, `CGSize`, `CGRect` | Foundation defines them on these systems; `CoreGraphics` re-exports them and does not redefine them. |
| Property lists (XML and binary), `PropertyListEncoder` | Complete. |
| `Bundle` | Bundles with `Info.plist`, resources and `.lproj` localisation work. |
| `UserDefaults` | Stores a domain as `<domain>.plist` in the XDG configuration home (`~/.config`). That folder is the preferences folder: there is no `~/Library/Preferences`, and the `defaults` command reads the same files ([services.md §7](../desktop/services.md)). `XDG_CONFIG_HOME` is not redirected, because that would move every foreign application's configuration too. |
| `FileManager`, `Process`, `NotificationCenter` | Work. |
| `RunLoop`, `Timer`, `DispatchSource` | One main run loop serves everything (§7). |

| Absent from this Foundation | Otorongo's own |
|---|---|
| `FileManager.trashItem` | The Finder implements the Trash. |
| `DistributedNotificationCenter` | Provided over `notifyd`. |
| `UndoManager` | `OtoUndo` in `otorongo-text`. |
| Attribute values that are not Foundation types in `NSAttributedString` | `OtoAttributes` in `otorongo-text` ([text.md §7](../frameworks/text.md)). |
| `CFFileDescriptor` | Descriptors enter the run loop as dispatch read sources. |

### 3.4 How programs link

Programs link the Swift runtime and Foundation **dynamically**. A static link works only with the
Foundation static libraries named by hand, and gives a 93 MB Dock where the dynamic one is 21 MB; with
about 25 programs that is over 2 GB. The runtime's shared libraries (about 85 MB, once) are the
`swift-runtime` package, and the kits are shared libraries in `lib/otorongo`
([packaging.md §1.3](packaging.md)). An installed program names no path into the toolchain.

### 3.5 Resources

Resources (the theme, the fonts) are found through `Bundle`, never by a path relative to the build
directory. SwiftPM names a resource bundle `NAME.bundle` on FreeBSD and `NAME.resources` on Linux and in
a cross build; code that looks for one accepts both. SwiftPM's generated accessor falls back to the
absolute path of the build directory, so a missing resource can go unnoticed on the machine that built
the program: check an install with the build tree absent ([packaging.md §3.3](packaging.md)).

## 4. API shape, in brief

The detail is in [frameworks/overview.md §6 to §8](../frameworks/overview.md).

- Public framework API is **Objective-C-ready**: classes descend from `NSObject`, and names are the
  modern SDK's spellings of the Mac OS X 10.2 API, so that the same source builds against Apple's SDK.
- AppKit's enumerations and option sets are declared in C (`CAppKit`), so they import as they do on a
  Mac.
- Actions are `@IBAction` methods named by `Selector("name:")`; a class with actions carries
  `@Responder`, which builds its action table. There is no `#selector` without Objective-C.
- A method that subclasses or conformers must be able to override is declared in the class or the
  protocol body (§10.1).
- Standard Wayland protocols come first; Otorongo's own protocols cover only what they lack. There is no
  message bus: services speak port-shaped IPC over Unix sockets found through `bootstrapd`.

## 5. Formats are parsed as bytes

Wire formats and file formats are parsed as **bytes** (`UInt8`), never as `String` or `Character`.
Swift's `String` compares by Unicode canonical equivalence and iterates by grapheme, so two different
byte sequences can be equal, a CRLF is one `Character`, and invalid UTF-8 is replaced.

- Names on the wire are told apart by their bytes. Two spellings of the same accented letter are two
  names; an invalid sequence is itself.
- A service name is bytes from `[A-Za-z0-9._-]`, checked as bytes, so it is also a safe file name.
- The shared wire fixtures define a format. A change that refuses something the fixtures allow (a
  non-ASCII name, an empty name) changes the format and is wrong.
- A size read from the wire is checked before it is used; an oversized length is an error, never a
  wrap or a trap. No untrusted input may cause a trap.

## 6. Unsafe code

### 6.1 Strict memory safety

Strict memory safety (`.strictMemorySafety()`) is on for the Swift targets of every package whose tools
version has the setting (6.2). Every use of an unsafe construct is marked with the `unsafe` keyword.

- In most targets an unmarked use is a **build error** (`.treatWarning("StrictMemorySafety", as:
  .error)`).
- In five modules it is a warning that `tools/dev build` turns into a failure by reading the log:
  `WindowServerCore`, `WaylandClient`, `CoreGraphics`, `OtoText` and `PasteboardCore`.
- `otorongo-appearance` and `otorongo-devtools` are at tools version 6.0 and are not checked.
- Test targets are not checked.
- Both checks see only files compiled in that build. After a change that touches unsafe code, run the
  FreeBSD build too: it compiles `#if os(FreeBSD)` code that Linux does not.

### 6.2 `@safe` and `@unsafe` on types

A type that stores a pointer or another unsafe type is marked.

- `@safe` says that *using the type* cannot cause memory unsafety. It does not hide the type's unsafe
  members: a property of pointer type stays unsafe-typed, so each read or dereference of it still needs
  an `unsafe` marker. A type is `@safe` when it either owns what it holds (frees it in `deinit` or
  `destroy`, with indices checked), or only stores pointers that cannot be used without an `unsafe`
  expression.
- `@unsafe` is for a type whose *safe-looking* use could break memory: a value carrying a pointer it
  does not own and cannot keep alive. Its users must write `unsafe`.
- Do not mark a plain value that merely carries a pointer field `@unsafe`: that forces `unsafe` markers
  onto its safe fields for no gain, because the pointer member is flagged anyway.
- Each marking carries a comment with the invariant that justifies it.
- No type may be left with the compiler's "has storage involving unsafe types" warning.

A marking is a claim about the type's storage, initialiser and `deinit`. A lifetime defect in a
listener-owning class is a defect of that class, not of its marking.

### 6.3 Where unsafe code is, and why

| Package | Modules | Why |
|---|---|---|
| `otorongo-platform` | `OtoPlatform` over `COtoPlatform` | System calls: spawning, descriptor passing, peer credentials, sealed memory, PAM. |
| `otorongo-ipc` | `OtoIPC` | Socket calls and buffers. |
| `otorongo-coregraphics` | `CoreGraphics` | cairo, pixman and libjpeg handles; pixel memory. |
| `otorongo-text` | `OtoText` | FreeType, HarfBuzz and fontconfig through `COtoText`. |
| `otorongo-appkit` | `WaylandClient`, and AppKit where it touches pixels and descriptors | libwayland-client proxies and listeners, shared-memory buffers, xkbcommon. |
| `otorongo-services` | `PasteboardCore`, and the daemons' socket code | A Wayland client for the clipboard; sockets. |
| `otorongo-windowserver` | `WindowServerCore` | wlroots and libwayland-server objects, listeners, textures. By far the most markers. |
| `otorongo-shell`, `otorongo-apps` | descriptor and pty code | System calls. |

The types that store unsafe values, by the invariant that makes them `@safe`:

| Invariant | Types |
|---|---|
| Wraps Wayland client objects it creates and destroys itself; pointer members are unsafe-typed | `WaylandClient`: `Clipboard`, `Display`, `OutputInfo`, `LayerWindow`, `Popup`, `LockWindow`, `SessionLock`, `ShellClient`, `TextInput`, `Window`, `Surface`, `WorkspaceListing` |
| Owns one resource, released exactly once | `ActivationRequest` (activation token), `OutgoingDrag` (data source), `KeyboardState` (xkb context, keymap, states), `ShmBuffer` (mapping and `wl_buffer`), `Listeners` (listener tables), `CairoPattern`, `CairoSurface` (noncopyable), `CGContext` (cairo context and its own pixel storage), `Font` (font handle), `PasteboardServer` |
| A value of plain fields and an unsafe-typed pointer valid for a bounded time; every use of the pointer is marked | `IncomingDrag`, `PopupParent`, `PixelBuffer` (valid inside the render call), `CGPathElement` (valid during the apply callback), `SceneContent`, `PointerTarget`, `StageNode` |
| Holds compositor-owned pointers only while its destroy listener keeps it registered, and frees its own listeners in `deinit` | `WindowServerCore`: `WlrootsOutput`, `WlrootsSession`, `Compositor`, `KdeDecoration`, `XdgDecoration`, `ReplyWatch`, `LayerSurface`, `PopupSurface`, `Seat`, `LockSurfaceEntry`, `SessionLock`, `Stage`, `ConstraintEntry`, `ExplicitSync`, `ForeignHandle`, `ForeignToplevels`, `Idle`, `InhibitorEntry`, `OutputManagement`, `PointerConstraints`, `SyncSurface`, `TextInputEntry`, `TextInputRelay`, `SurfaceRecord` (also releases its texture and buffer lock), `Toplevel` |
| Owns arrays or buffers sized at `init` and freed in `deinit`; every index is masked or checked | `FlightRecorder`, `SurfaceScene`, `SyntheticScene` |
| Owns what it uploads or creates and destroys it in `deinit` | `ArtTextures`, `Server` (stop flag and signal sources) |
| Borrows from an owner that outlives it; the member is unsafe-typed | `Pointer`, `ShadowPieces` (textures of `ArtTextures`) |
| `@unsafe`: carries a pointer it does not own and cannot keep alive | `OutputJob` (private, one use site) |

## 7. Concurrency

- **One main run loop serves an application**: the Wayland connection, service sockets and timers are
  sources on it. A descriptor enters it as a `DispatchSource` read source on the main queue. Do not use
  `FileHandle.readabilityHandler` for this: it runs on a background queue.
- State that only the main thread touches is main-actor state. State read from other threads is behind
  a lock; a property read from any thread without one is a data race, which shows first on aarch64.
- `nonisolated(unsafe)` is only for a cache or a value used by one thread, and the declaration says
  which and why.
- A type that is `@unchecked Sendable` says why in a comment. A class that is open for subclassing says
  that a subclass must guard what it adds.
- A C library object that is not thread-safe is used under one lock for all its entry points (a
  FreeType face: shaping, glyph lookup and outlines).
- A blocking exchange with another process runs on a thread of its own with socket timeouts and a
  deadline. It does not rely on the main queue, which need not be running.
- Every socket that waits for another process has timeouts. No client waits for ever on a service that
  does not answer.
- The WindowServer's present path allocates nothing and takes no lock that another thread can hold
  ([windowserver.md §3](../desktop/windowserver.md)); a bench holds it to that.

## 8. Fork safety and processes

**Every fork in Otorongo is in `COtoPlatform/oto_spawn.c`.** Nothing forks in Swift. The file's header
argues the properties below; they are argued in comments because they cannot be tested (§9).

- After `fork`, the child of a multi-threaded process may call only async-signal-safe functions until
  it execs: another thread may have held the allocator's or stdio's lock at the fork. `argv`, `envp`
  and the absolute path are built by the Swift caller before the fork.
- **No function may be bound for the first time in the child.** A call into a shared library is looked
  up on first use under the runtime linker's lock, which another thread may hold at the fork. So a child
  calls only `_Fork` and `syscall(2)`, and every parent first calls `bind_for_children()`, which uses
  `syscall()` once succeeding and once failing and reads `errno`.
- Children are made with `_Fork`, or on FreeBSD `pdfork(2)`. `fork` runs atfork handlers; `_Fork` runs
  none.
- libc's `sigaction` and `sigprocmask` wrappers take locks and are not safe in such a child. Every
  child resets every signal to its default and unblocks all of them by raw system call, because ignored
  signals and the blocked mask survive `exec`.
- Every child closes every descriptor above 2 before it execs. Otorongo's own descriptors are made
  close-on-exec in the call that creates them (`pipe2`, `accept4`, `MSG_CMSG_CLOEXEC`, `O_CLOEXEC`).
- Nothing that reads a file or allocates (`setusercontext(3)`) runs between fork and exec. A process
  that must run as another user is started by a single-threaded helper.
- Where a child's exit matters, the parent holds a process descriptor (FreeBSD) and waits on it.
  Closing the descriptor is not relied on to end or reap the child (it does neither on FreeBSD 15.2):
  releasing a child kills it and waits for it first (`oto_child_release`).
- `Spawn.run` (run and wait) uses `posix_spawn`.

A descriptor is owned by an `OwnedFD` (noncopyable, closes in `deinit`); `raw` lends it to a system
call and `release()` hands it to code that will close it (§10.3).

When one process's exit is caused by another's, decide by the cause. A shell component whose
WindowServer is leaving has not failed: `loginwindow` asks whether the WindowServer's exit is already
pending before it restarts anything. The order in which two exits are observed is not the order in
which they happened.

## 9. Testing

- New tests use **swift-testing**. XCTest remains in targets that came with it (`OtoIPC`,
  `OtoPlatform`, the text model).
- **Every test runs in a fraction of a second. No test may take a second or more.** A whole package's
  run takes a few seconds.
- **No stress tests and no race tests.** A property such as fork safety or freedom from a data race is
  argued in a comment beside the code. A fix for a race therefore has no failing test; say so in the
  change.
- **No test asserts on elapsed time.** Assert on calls and state.
- Tests make scratch files and sockets under `$TMPDIR` through the target's `Scratch.swift`, never
  under a literal `/tmp`; `tools/dev check` enforces it.
- A defect gets a test that fails before its fix, wherever a test can be written.
- **A test that has never failed has not been shown to test anything.** A defence's test must set up
  the state the attack needs, in the attack's order (a menu opened *before* the session locks). A
  measurement that can silently read zero needs a positive control (the allocation probe checks that it
  sees an allocation before it reports none).
- **Goldens** are frozen only after the part passes its reference check, one group at a time
  ([build-and-test.md §7](build-and-test.md)). A golden proves that a render did not change, not that
  it is right.
- Benches and smoke scripts are not tests ([build-and-test.md §4, §5](build-and-test.md)). What needs
  seconds of frames or real processes goes there.
- The integration tests (`otorongo-integration`) run real applications under a headless WindowServer
  with virtual input, inside the same time limit.
- Compare computed coordinates with a tolerance, or compute them once: two roundings of one point can
  be equal on one C library and differ on the other.
- A test client may commit on every frame callback with no new content, as real applications do. "The
  next commit" is not "the next new content".
- **One wlroots session at a time in a test process.** wlroots keeps process-wide state (its log, the
  environment it reads). Every test that makes a wlroots display, backend or server is in the
  serialized `Wlroots` suite of `WindowServerCoreTests` (declared in `BackendTests.swift`).
- Do not build a C string from a literal inside `#require(...)`. On FreeBSD such a string reaches the
  callee garbled (a window title that is not UTF-8); the mechanism is not established. Put the value in
  a variable first.

## 10. Hazards

Each of these cost time once. They are rules.

### 10.1 Swift

- **A method that exists only in a protocol extension is dispatched statically.** An override of it
  compiles and is never called. A requirement that conformers may replace is declared in the protocol
  body.
- **A noncopyable value is destroyed after its last use, which can be before a call that uses a value
  read from it.** `f(fd.raw)` as the last use of an `OwnedFD` closes the descriptor before `f` runs, in
  an optimised build; the call then fails with `EBADF`. Take the descriptor with `let fd =
  owned.release(); defer { close(fd) }`, or keep the owner alive past the call.
- **The address of a C global crosses into Swift as a pointer value, never through
  `withUnsafePointer(to:)`.** A release build passes a pointer to a stack copy. `wl_registry_bind` keeps
  the interface pointer, so a release build would bind with a dangling one. Headers hold the real
  addresses as `static const struct wl_interface *const` values (`CWaylandProtocols`). Check with a
  release build.
- **In a failable class initialiser, `deinit` runs once every stored property is set.** A failure path
  after that point must not also release what `deinit` releases.
- **A closure held by a run-loop source, an observer or a timer captures its owner weakly**, or the
  owner is never freed. Making `deinit` reachable means `deinit` must then undo the registrations.
- **Do not rely on `@_exported import` for rebuilds**: SwiftPM does not recompile across it. Import
  directly.
- **Swift allocates through `posix_memalign`, not only `malloc`**, and an interposing allocator probe
  works only in an executable, never in a test bundle. Both failures read as zero allocations.
- **Two FreeType faces per font**: one for shaping and one for cairo. They are not shared.

### 10.2 Foundation and libdispatch on these toolchains

- **A waiting run loop on the FreeBSD toolchain busy-waits.** `RunLoop.run(mode:before:)` asks the
  kernel to wait for no time, repeatedly, so an idle application would use a whole processor. On FreeBSD
  AppKit waits in `poll(2)` on the window system's descriptor itself, for at most 10 ms, and gives the
  run loop only non-blocking passes (`limitDate(forMode:)`) (`AppKit/RunLoopWait.swift`).
- **A pending libdispatch timer keeps a processor busy on FreeBSD until it fires** (`asyncAfter`, a
  timer source). Use Foundation's `Timer`, which is not affected.
- After `dispatchMain()`, main-queue sources never fire while `RunLoop.current` turns. A program uses
  one or the other.
- `Timer(timeInterval:repeats:block:)` fires at once on these toolchains; a probe that reports from
  one exits at once and proves nothing. Use `Timer.scheduledTimer`, and check that a probe ran as long as
  it claims.
- **Cancelling a dispatch source is asynchronous.** A descriptor closed at once after `cancel()` gives
  "kevent delete: Bad file descriptor" from libdispatch. The source owns a descriptor of its own (a
  duplicate) that its cancel handler closes. `wl_display_disconnect` closes the connection's descriptor
  immediately, so the connection's read source has a duplicate.
- A Wayland request made outside an event handler needs a flush.
- `FileManager.copyItem` copies ownership and extended attributes and fails with `EPERM` for an
  ordinary user copying files that root owns. `BundleCore` has its own tree copy (links and modes, no
  owner).
- `removeObserver` with a forced cast of the observer fails on Linux; keep the token's own type.
- `Synchronization.Mutex` is correct on FreeBSD and slower under contention than on Linux.
- An application ends when its compositor closes the connection. A process left behind keeps the
  session's descriptors open and makes scripts hang.

### 10.3 Descriptors and sockets

- **A Unix socket path is limited to about 104 bytes** (108 on Linux). Runtime directories are short:
  `/var/run/user/UID`, `/run/user/UID`, a short directory under `/var/tmp`. A long scratch path fails
  to bind.
- FreeBSD has no `/run/user`.
- Socket type constants have different Swift types: `SOCK_STREAM` and `SOCK_SEQPACKET` are an enum on
  glibc (use `.rawValue`) and plain integers on FreeBSD. Code that names them is conditional, or makes
  the socket in C.
- A connection accepted from a non-blocking listener inherits `O_NONBLOCK` on the BSDs and not on
  Linux. Set the mode explicitly after `accept`.
- FreeBSD does not flag an oversized `SOCK_SEQPACKET` record with `MSG_TRUNC`; it delivers the rest as
  the next record. So a record that does not fit is a protocol error and the connection is shut down;
  reading on would misparse it.
- A server that runs out of descriptors (`EMFILE`, `ENFILE`) stops accepting for a moment instead of
  spinning, and bounds its connections (`bootstrapd` closes those past 256).
- A stale socket file is not a listening service. Which path a client takes is decided by whether the
  service answers a connection.

### 10.4 Wayland clients in Swift

These bind `WaylandClient`, the test clients and any other libwayland client in the tree. The
compositor's side is in [windowserver.md §14](../desktop/windowserver.md).

- **Listener structs live on the heap for the connection's life.** libwayland keeps the pointer.
- **Every event of the bound version has a handler.** libwayland aborts on the first event with none.
- **`wl_proxy_destroy` sends nothing.** The destructor request is the generated per-interface function
  (`xdg_toplevel_destroy`, `wl_surface_destroy`). Freeing only the proxy leaves the compositor's object
  mapped and hit-testable. A close test must ask the compositor, not the client.
- **A proxy whose data is an unretained `self` is cancelled, not left to fire.** A frame callback
  requested after a commit outlives a closed surface, and its `done` then runs on freed memory. Keep the
  `wl_callback`, destroy it in `done`, and destroy a pending one in `close()` before the surface.
- **A protocol's version on the server and the client's cap move together.** Clients bind at
  `min(advertised, cap)`; raising the server's version without the cap sends the new events to nobody
  and nothing fails. The caps are one table (`Display.versionToBind`), tested against each XML's
  `version`.
- Keycodes are evdev codes plus 8. Input is routed by the surface the `enter` event names.
- A scanner `private-code` file that names another protocol's interface needs that table by symbol, and
  wlroots links its own copies with hidden visibility. One C target holds the shared tables.

### 10.5 SwiftPM and builds

- A stale binary carries an old theme. Rebuild the packages a live scene runs before trusting its
  verdict ([reference-screens.md §6](reference-screens.md)).
- A release build finds what a debug build hides (§10.1). Build in release before trusting anything
  that binds a C global or depends on a value's lifetime.
- A cold build and a warm build check different files for unsafe markers (§6.1).
- After files are added to a package, the first build of a dependent package can fail with the new
  types "not in scope". Build again.
- A failed session test can hang `swift test`: a helper process it left running holds the output pipe.
  Run with line-buffered output and a time limit to see the failure, then stop the stray process.
- A time limit on `swift test` kills the driver and leaves the test process running.
- A worktree with no WindowServer build skips the live tests. Run them again with everything built.
- Never run two `tools/dev test` (or two builds of one package) at once in one tree: the second waits
  on SwiftPM's lock on `.build`. Parallel work uses its own `--scratch-path` (§10.8).
- A test target for a kit whose module has an Apple name needs
  `-Xfrontend -disable-cross-import-overlays`. swift-testing carries a cross-import overlay for
  `CoreGraphics` that exists only on Apple platforms, so `import Testing` beside `import CoreGraphics`
  does not compile without the flag (`Packages/otorongo-coregraphics/Package.swift`).
- SwiftPM 6.4's default build system is swiftbuild. The SDK build pins `--build-system native`
  ([packaging.md §1.4](packaging.md)).

### 10.6 Linux is not FreeBSD

- Linux green is not green. An arc drawn from two roundings of one point passed on glibc and failed on
  FreeBSD's libm.
- FreeBSD compiles code Linux does not, and the reverse.
- Programs differ (`vi` is nvi, `top` is FreeBSD's), so a check of what they draw runs on both.
- `timeout(1)` on FreeBSD waits for every descendant of the command.
- A jail's view of the process table and of disks is smaller than a machine's; a test that reads either
  can fail there for that reason alone.

### 10.7 Measuring and evidence

- **Measure CPU use from outside the process** (`ps`), over seconds.
- **Evidence beats memory.** A claim about what another program does (a browser's decorations, the
  semantics of an AppKit call on a Mac) is checked against the real thing before code depends on it.
- A screenshot of one window cannot tell "always active" from "correctly active". Test focus with two
  overlapping windows.
- A well-behaved test client proves nothing about a hostile or hasty one. Where a real program is the
  case (a browser in kiosk mode asking for full screen before its first commit), run the real program.
- Read the code at the cause before reasoning about a symptom two processes away from it.
- A report of a run is checked against what was run before it is repeated as a fact.

### 10.8 Working in the tree

- `pkill -f` and `pgrep -f` can match their own shell. Stop processes by process id. Tests, smokes and
  benches that fail can leave WindowServers, applications and test runners behind; look for them, on
  the build host too.
- Only one user at a time uses the FreeBSD jail ([build-and-test.md §3.1](build-and-test.md)).
- Parallel work gets its own files (one draw-list file and one `tokens/*.plist`), a private theme copy
  (`OTO_THEME_DIR`) and a private `--scratch-path`. After merging, run the full suite on both systems.
- The reference images are never committed.

## 11. Open items

- `IPC.connect` has no connect timeout. A blocking connect to a listener with a full backlog waits on
  Linux.
- `otorongo-appearance` and `otorongo-devtools` are not under strict memory safety (§6.1).
- Five modules report unmarked unsafe uses as warnings that only `tools/dev build` rejects (§6.1).
- No Swift compiler for FreeBSD aarch64 is packaged; the contention behaviour of `Synchronization.Mutex`
  is unmeasured there.
- The cause of the "not in scope" first build after files are added (§10.5) is unknown.
