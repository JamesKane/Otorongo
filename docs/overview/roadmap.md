<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Otorongo: roadmap

Status: partly built

This document says what is built (§1), what is designed and comes next (§2), what is open (§3), which risks hold
(§4) and which questions wait for the owner (§5). The goal it measures against is the 1.0 of
[vision §7](vision.md).

Two rules apply to every row. A screen is done only when it passes its check against the Mac OS X 10.2 reference
screenshots, or has a record that says why it cannot be checked ([reference screens](../dev/reference-screens.md)).
A change is green only when its tests pass on Linux and on FreeBSD ([build and test](../dev/build-and-test.md)).

## 1. What is built

| Area | Built | Document |
|---|---|---|
| Drawing | `CoreGraphics` (the Quartz 2D API over cairo), image decoding for PNG, JPEG, GIF and TIFF | [CoreGraphics](../frameworks/coregraphics.md) |
| Text | Fonts, shaping, line breaking (UAX #14), bidirectional text (UAX #9), the editing model, `UndoManager`, attributed text, RTF | [text](../frameworks/text.md) |
| The look | Aqua as data: tokens, draw lists, icons, the Graphite variant; the tool that checks parts and whole screens against the references | [appearance](../frameworks/appearance.md), [reference screens](../dev/reference-screens.md) |
| AppKit | Application and run loop, windows with client-side Aqua frames, views, responders, events, controls and cells, menus, scroll, table, outline and browser views, toolbars, the text system up to `NSTextView`, documents and undo, Open, Save, colour and font panels, alerts, sheets and drawers, pasteboard, dragging, Services, `NSWorkspace`, preference panes | [frameworks](../frameworks/overview.md), [AppKit](../frameworks/appkit.md) |
| WindowServer | A wlroots compositor with DRM, headless and nested backends; its own scene and frame clock; the standard protocols; Aqua frames and Jaguar shadows for foreign windows; the privileged socket; minimise effects, sheet slide, menu fade and Exposé; hot corners; opt-in XWayland; outputs that go and come back; recovery from a reset of the GPU | [WindowServer](../desktop/windowserver.md) |
| Session | The login window with PAM, the session leader and its supervision, the screen lock, Log Out, Restart and Shut Down, virtual-terminal switching, `rc.d` scripts | [session](../desktop/session.md) |
| Shell | The menu bar with the system menu, application menus, clock and volume; the Dock with magnification, launch bounce, tile dragging, auto-hide, application switching and Force Quit; the Finder with icon, list and column views, the desktop, file operations and the Trash | [shell](../desktop/shell.md) |
| Applications | System Preferences with 24 panes, TextEdit, Terminal, Preview (images), Activity Monitor, System Profiler | [applications](../desktop/applications.md) |
| Services | `bootstrapd` with on-demand start, `pbs`, `notifyd`, `lsd`, the root helpers for settings and authentication, `open`, `defaults` | [services](../desktop/services.md) |
| Foreign applications | Aqua frames for GTK, Qt and X11 windows; GTK and Qt menus in the menu bar; desktop portals (settings, open a location, file chooser); notification banners; GTK, icon and cursor themes; a Firefox policy | [foreign applications](../desktop/foreign-apps.md) |
| For developers | `otorongo-bundle` and its SwiftPM plugin, an SDK of module interfaces, four samples built from the public API only, the two-SDK test, the generated API coverage table, manual pages | [coming from Cocoa](../guide/coming-from-cocoa.md), [packaging](../dev/packaging.md) |
| Delivery | A staged install with no build tree; a ports overlay of four ports; the kits as one set of shared libraries; a Swift runtime package without the toolchain | [packaging](../dev/packaging.md) |
| Machines | The session runs from installed packages in virtual machines and on real hardware (AbyssBSD's kernel), on amd64 and aarch64, with the frame benchmarks run on a real display; headless on stock FreeBSD | [platforms](../dev/platforms.md) |

### 1.1 The acceptance checklist

What a person who used Mac OS X 10.2 does in a first hour, and what must happen. Each row is shown by a test or by a
smoke script that runs a real session (`tools/smoke/`).

| # | They do | It must | Shown by |
|---|---|---|---|
| 1 | Start the machine and see the login window | Show the panel with the computer's name and the person | `greeter.sh` |
| 2 | Type a wrong password, then the right one | Refuse the first and keep the window; start the session on the second | `greeter.sh` |
| 3 | See the menu bar, Dock and Finder desktop | All three present, Finder first in the Dock | `session.sh` |
| 4 | Open System Preferences from the system menu and click General | The pane shows; Show All returns | `systempreferences.sh` |
| 5 | Change the Dock's size and position in Dock preferences | The Dock follows | `DockSettingsTests`, `dockbounce.sh` |
| 6 | Set the time zone in Date & Time, behind the padlock | A typed plan reaches `settings-helper`; a caller who is not an administrator is refused | `SettingsHelperTests` |
| 7 | Click an application tile that is not running | The tile hops until the application is up | `dockbounce.sh` |
| 8 | Drag a tile to another place in the Dock | It stays there after the Dock restarts | tests |
| 9 | Create a folder in a Finder window from another program | The Finder shows it without waiting for a poll | `finder-watch.sh` |
| 10 | Minimise a window to the Dock and bring it back | Scale or genie effect, then restore | `effects.sh` (traces and timings; no pixel check) |
| 11 | Press the Exposé key | All windows shown, one picked, the rest return | `effects.sh` |
| 12 | Lock the screen and unlock it | Covered; a wrong password refused; unlocked by the right one | `lock.sh`, `lock-trigger.sh` |
| 13 | Open a GTK and a Qt application | They look like neighbours: theme, icons, cursors; Qt's menus in the bar | `gtktheme.sh`, `xwayland-qt.sh` |
| 14 | Build a sample with `otorongo-bundle` and open it from the Finder | It runs as `Sample.app` | `samples.sh` |
| 15 | Quit applications and log out | The session ends cleanly | `session.sh` |

For a release the same list is run from the installed package, with Firefox and GIMP open
([platforms](../dev/platforms.md) records the runs on real machines).

The frame contract is measured by `tools/dev bench`: pacing alone, pacing under misbehaving clients, no allocation
on the frame path, the shell's response to input, and each effect ([WindowServer](../desktop/windowserver.md)).

## 2. What is designed and comes next

Not built: everything in this section.

### 2.1 A release

The 1.0 of [vision §7](vision.md) is a package a person installs with `pkg install otorongo`. What that still
needs ([packaging](../dev/packaging.md) has the detail):

- a release tag, and from it the ports' `distinfo`;
- a build of the ports in poudriere, which is the proof that they build offline and in dependency order;
- desktop packages for aarch64 built by the ports themselves: the aarch64 binaries are cross-built outside the
  ports, because FreeBSD has no `swift6` package for aarch64;
- a decision on the shipped names ([vision §9](vision.md), §5).

### 2.2 The personality foundation

Otorongo's kits become the framework layer of AbyssBSD's macOS personality: Foundation, CoreFoundation and AppKit
in Objective-C, a C face for `CoreGraphics`, a `CoreText` face of the text engine, a `QuartzCore` with a display
link, and a bridge between the personality's bootstrap server and Otorongo's services. Its exit: a Mach-O AppKit
test application runs under the personality on frameworks built from Otorongo's source. See
[the macOS personality](../designs/macos-personality.md) and [Objective-C](../designs/objective-c.md).

The first step is small and decides the rest: one of Otorongo's controls written in Objective-C on `libobjc2`,
drawing through the Swift `CoreGraphics`, and subclassed by a program, on FreeBSD
([Objective-C §10](../designs/objective-c.md)).

### 2.3 Later features, drawn in Jaguar's Aqua

- **Spotlight.** It needs a metadata service and importers; neither is designed.
- **Fast User Switching.** A candidate; not designed.
- **Themes of later releases,** one per big-cat version. The reference scenes `refcheck/scenes/tiger-*.plist`
  compare against Mac OS X 10.4 captures and fail by design: they are the seed of a Tiger theme.
- **A browser with Aqua chrome.** Firefox draws its own tabs and toolbar and does not take the theme.

### 2.4 Scheduled when an application needs them

These have no date. Each is built when the next application needs it, never before.

| Item | Note |
|---|---|
| Keyed `.nib` loading | Applications build their interface in code |
| Printing; a PDF context in `CoreGraphics` | |
| PDF in Preview | A licence question first: the common PDF libraries are GPL or AGPL and cannot be used |
| A GPU backend for `CoreGraphics` | The backend is private to the kit, so adding one changes nothing outside it; damage-limited redraw comes first |
| Input methods and CJK composition | `text-input-v3` is served and used for plain text input |
| Spell checking | |
| A Services provider that returns data, for example a small Stickies | The return path is built and tested; no provider in the tree uses it |
| Menu extras for battery, network, displays and eject; a helper that mounts volumes | |
| Spatial Finder windows | No reference screenshot shows one |
| An interface description language for service messages | Codecs are written by hand ([architecture §9](architecture.md)) |

### 2.5 What AbyssBSD asks of the desktop

AbyssBSD ships Otorongo as its desktop and keeps its own list of what it wants from it, in AbyssBSD's
`docs/overview/desktop-open-items.md`: no disk I/O on the compositor's main loop; Wayland protocols not yet
offered (tearing control, keyboard-shortcuts inhibit, toplevel icon, security context, pointer gestures); several
displays, display sleep and variable refresh; a Setup Assistant at an account's first login; a login that switches
accounts on a multi-user system; per-application volume and a fuller Sound pane; Software Update. None of these is
designed here yet.

## 3. Open items

Each subsystem document ends with its own "Open items" section (§3.6). This section holds what belongs to no one
subsystem.

### 3.1 The two-SDK test

The same sample source builds on a Mac with Apple's toolchain and on Otorongo, and the Mac build runs and converts
correctly. Not yet shown on the Mac: the console line the sample prints, steps 3 to 7 of `samples/TWO-SDK.md`, and
a check of each entry of its API table against Apple's documentation. "Builds on a Mac" is shown for the samples,
not for any application ([coming from Cocoa](../guide/coming-from-cocoa.md)).

Two behaviours are implemented from documentation and not compared with a Mac:

- the order in which `NSAffineTransform` composes: after `translateX(by: 10, yBy: 2)` then `scale(by: 2)`,
  transforming (3, 3) gives (26, 10) here;
- `window.isVisible` read in `applicationDidHide` is false here. If a Mac says true, both of AppKit's hide paths
  change.

### 3.2 Screens without a Jaguar reference

These are *composed*: built from verified parts, with a record that says so, and unverified until a second source
or a capture of 10.2 exists ([reference screens](../dev/reference-screens.md) has the route and the catalogue).

- Sheets, the Save panel's form, the colour panel.
- Graphite and the Highlight Color tints.
- The system menu, the Dock's menus and labels, magnification, the Dock at a side edge, application switching,
  Force Quit.
- In the Finder: selected icons, a name being edited, a drop highlight, a full Trash.
- The Services menu, Terminal's inspector, Preview, notification banners, Exposé.
- The panes with no reference: Dock, Sound, Network, Sharing, Software Update, Startup Disk, Accounts, Login Items.
- Parts: the traffic lights' hover and pressed symbols, inactive and menu shadows, pointers, the default button's
  pulse (drawn still), the caret's blink rate, the vertical slider, the disabled menu item's grey, small and mini
  control sizes (drawn as regular), the indeterminate progress bar.

### 3.3 Machines and systems

- FreeBSD's package collection has no `swift6` for aarch64, so an aarch64 system cannot build Otorongo from ports.
- The session on a real display has been run under AbyssBSD's kernel only, on hardware and in virtual machines.
  Under stock FreeBSD it has been run headless: in the CI jail on amd64, and on an aarch64 board, where the stock
  display driver resets the board under any compositor. A session on a display under stock FreeBSD is not
  recorded ([platforms](../dev/platforms.md)).
- Firefox ESR reads its policy from a different directory than Firefox; whether the shipped policy reaches it is
  not checked.

### 3.4 The toolchain

These are defects of the FreeBSD Swift toolchain that Otorongo works around
([engineering](../dev/engineering.md) has the rules that follow from them). None is reported upstream (§5).

- Foundation's waiting run loop, and pending libdispatch timers, each keep a processor busy.
- `NSAttributedString` crashes when two runs hold different instances of a Swift-defined attribute value whose
  base class is not registered with CoreFoundation. AppKit's own value classes avoid it; an application's own
  value class used as an attribute value still crashes ([text](../frameworks/text.md)).
- Foundation has no `UndoManager`; the text package supplies one.

### 3.5 Tests

- Tests known to fail now and then under load, never alone: `PasteboardServerTests`'
  `takesTheSelectionThereIsAndKeepsItWhenItsOwnerGoes` (a copy kept after its owner goes may be lost under load),
  one `NotificationTests` case in the services package, `WireMenuCallsTests` and AppKit's
  `theBarDescribesValidatesSubscribesAndChooses` (a 0.5 s deadline).
- Several integration tests that start another process run close to the one-second limit in the FreeBSD jail.
- One Finder test needs user extended attributes where the tests keep their temporary files, and the move between
  two file systems is exercised only where `XDG_RUNTIME_DIR` and `TMPDIR` are on different ones.
- The XWayland and Qt smoke scripts skip themselves where `xmessage` or `kcalc` is not installed.

### 3.6 Where the subsystem documents keep theirs

| Subject | Document (last section) |
|---|---|
| Packages, ABI checks, sandboxing, `.framework` bundles | [architecture §9](architecture.md) |
| `CoreGraphics` API not built | [CoreGraphics](../frameworks/coregraphics.md) |
| Text: what layout and editing lack | [text](../frameworks/text.md) |
| Parts with recorded deviations | [appearance](../frameworks/appearance.md), `Themes/Aqua/PARTS.md` |
| AppKit: classes and members absent, deviations from Cocoa | [AppKit](../frameworks/appkit.md), the generated API coverage table |
| The compositor: input methods, gestures, tablets, display sleep, XWayland limits | [WindowServer](../desktop/windowserver.md) |
| Login, lock, accounts | [session](../desktop/session.md) |
| Menu bar, Dock, Finder | [shell](../desktop/shell.md) |
| Each application and each pane, settings that are saved and not applied | [applications](../desktop/applications.md) |
| Pasteboard, Launch Services, notifications, helpers | [services](../desktop/services.md) |
| GTK, Qt, X11, portals, the bridge | [foreign applications](../desktop/foreign-apps.md) |
| Ports, packages, the SDK | [packaging](../dev/packaging.md) |
| What has run on which machine | [platforms](../dev/platforms.md) |
| The rest of the personality | [the macOS personality §7](../designs/macos-personality.md) |
| Foundation and AppKit in Objective-C | [Objective-C §10](../designs/objective-c.md) |

## 4. Risks

| Risk | What holds it |
|---|---|
| AppKit and Foundation in Objective-C are unproven beyond three test classes: no real control, no aarch64, nothing on an Apple-ABI runtime ([Objective-C §10](../designs/objective-c.md)). | The Swift AppKit keeps working until the new one replaces it. Recompiling it with Objective-C interop remains possible under four rules, and builds ([frameworks §8](../frameworks/overview.md)). |
| A Foundation of our own grows without bound. | It is built in the order that counted imports give ([Objective-C §4](../designs/objective-c.md)). |
| FreeBSD's Swift lags upstream and has no aarch64 package. | One pinned version; Linux as a second development host; aarch64 cross-built. |
| AppKit grows without bound. | Build only what the next application needs. The Jaguar line limits the style, not the API, so there is no natural ceiling. |
| cairo's software rasterizer is too slow for full-window repaints on large displays. | Damage-limited redraw; the backend is private to `CoreGraphics`, so a GPU backend can replace it. |
| A composed screen is wrong and nobody can tell (§3.2). | Each has a record; a second source or a 10.2 capture settles it. |
| A foreign application expects a session bus for more than the bridge answers. | A list per application; narrow bridges; never a general bus. |
| A kit's ABI breaks without notice, because only `CoreGraphics` has an evolution check. | The SDK client smoke builds from the shipped interfaces; extend the check to AppKit. |
| The shipped names draw a trademark objection. | The rename table; no Apple logo, icon or sound ships. |
| A change to `otorongo-platform`, `otorongo-ipc` or a kit's API breaks AbyssBSD's installer, which builds on them. | It reaches AbyssBSD only when its submodule pointer moves. |

## 5. Questions for the owner

1. **Names and trademarks.** May the shipped names reuse Finder, Dock, Aqua and System Preferences? To be settled
   before 1.0.
2. **Report the toolchain defects upstream** (§3.4)?
3. **A Jaguar source for the composed screens** (§3.2): a screenshot from a second source, or a capture from a
   machine running 10.2.
4. **The Mac half of the two-SDK test** (§3.1): the remaining steps and the two behaviour checks need a Mac.
5. **An Exposé choice for hot corners.** The WindowServer acts on a corner set to Exposé, and the Screen Effects
   pane offers only the screen effect and "never".
6. **Sharing an audio layer with the personality** ([the macOS personality §7](../designs/macos-personality.md)).
7. **Which of AbyssBSD's requests (§2.5) Otorongo takes on,** and in what order.
8. **Whether Swift programs keep an AppKit** once AppKit is Objective-C
   ([Objective-C §9 and §10](../designs/objective-c.md)).
