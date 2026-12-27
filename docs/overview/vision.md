<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Otorongo: vision

Status: reference

*Otorongo* is the Quechua word for the jaguar.

## 1. One line

**The Mac OS X 10.2 Jaguar desktop, rebuilt in Swift on FreeBSD and Wayland, with a Cocoa-shaped SDK, and built to
become the framework layer of AbyssBSD's macOS personality.**

Otorongo is its own project. It runs on FreeBSD 15 (the first system and the reference) and on AbyssBSD, which runs
the same binaries. Its libraries and its desktop are meant to be usable on other BSDs. Linux is a development host
for the tests only.

## 2. Who it is for

**The user who remembers the PowerPC Mac.** Someone who used an iBook, a Quicksilver tower or an iMac G4 around 2002
and misses a desktop that is calm, legible and complete: one menu bar at the top of the screen, a system menu, a
Finder that shows the files, a Dock that magnifies, gel buttons and pinstripes, sheets that slide out of title bars,
and System Preferences with one pane per subject. They want it on a machine they own today, running the software
that exists today: Firefox, GIMP, LibreOffice, a terminal and the FreeBSD ports collection.

"PowerPC era" describes the experience, not the instruction set. Otorongo runs on amd64 and aarch64, and running
PowerPC binaries is a non-goal.

**The developer with a Mac background.** Someone who knows `NSWindow`, the responder chain, target-action,
delegates, `Info.plist`, `.app` bundles, `defaults` and `open`. On Otorongo they write applications with the same
concepts and the same spellings, in Swift ([coming from Cocoa](../guide/coming-from-cocoa.md)). Code written for
Otorongo's frameworks is code written for the frameworks AbyssBSD's macOS personality is designed to carry
([the macOS personality](../designs/macos-personality.md)).

## 3. The five commitments

1. **A work-alike, not an homage.** Jaguar's *behaviour* is the specification: menu semantics, window layering,
   sheets and drawers, the Finder's views, the Dock, the Services menu, Force Quit, keyboard equivalents, and the
   pixel geometry of the Aqua controls. Where Jaguar does something, Otorongo does the same thing unless a document
   records the deviation. Every screen is checked against screenshots of real Mac OS X 10.2
   ([reference screens](../dev/reference-screens.md)).

   **The Jaguar line limits the look, not the feature list and not the API.** A later feature is in scope when it
   is drawn in Jaguar's Aqua and behaves in its spirit: Exposé, Spotlight, Fast User Switching. What stops at 10.2
   is the visual style: no brushed metal, no unified gray chrome, no flat style. Developer API has no version
   ceiling either: a symbol is not left out because of when Apple introduced it
   ([frameworks](../frameworks/overview.md)).
2. **The machine you have, the applications that exist.** Otorongo is a Wayland desktop on stock FreeBSD 15.
   Existing GTK and Qt applications run unmodified, wear Aqua window frames where their toolkit asks for a frame,
   and put their menus in the global menu bar where their toolkit exports them
   ([foreign applications](../desktop/foreign-apps.md)). Compatibility with the ports collection beats purity.
3. **Cocoa concepts, honestly.** The SDK is not a skin over another toolkit. It has a real view hierarchy, a
   responder chain, a run loop, target-action, the document architecture and undo. Its public API has Apple's
   names and selectors. The test of honesty is the *two-SDK test*: one Swift AppKit source builds on a Mac and on
   Otorongo, with one documented shim for how actions are declared, because Swift has no `@objc` off Apple
   platforms. AppKit and a Foundation of Otorongo's own are designed in Objective-C, so that Mach-O programs can
   subclass them and one Objective-C source builds on both ([Objective-C](../designs/objective-c.md)).
4. **Calm, legible, fast.** Every frame on time. Animation can be interrupted and never holds up input. Themes are
   data, not code. Text is shaped properly, and the type is chosen for legibility. Nothing nags.
5. **Upstream-shaped and adoptable.** BSD-2-Clause. No GPL code consulted. No message bus. The same binaries run on
   FreeBSD and on AbyssBSD. Services are of the kind that map onto Mach bootstrap ports.

## 4. What it is made of

| Layer | What | Jaguar analogue |
|---|---|---|
| Shell and applications | Finder, Dock, the menu bar and menu extras, the login window, System Preferences, TextEdit, Terminal, Preview, Activity Monitor, System Profiler | Finder, Dock, SystemUIServer, loginwindow, System Preferences and the bundled applications |
| Frameworks ("kits") | `AppKit`, `CoreGraphics`, the text system and the Aqua theme, built on the toolchain's Foundation | Cocoa, ApplicationServices (Quartz 2D, ATS) |
| Services | the bootstrap registry, pasteboard, distributed notifications, Launch Services, preferences, menus, a bridge for D-Bus clients | `mach_init`, `pbs`, `notifyd`, Launch Services, `CFPreferences` |
| WindowServer | a Wayland compositor in Swift on wlroots | the Quartz Compositor |
| Operating system | FreeBSD 15, or AbyssBSD, on amd64 and aarch64 | Darwin 6 |

[Architecture](architecture.md) has the full picture.

## 5. Where its material comes from

- **Apple's public documentation** of Mac OS X and of the SDK as published: class, method and constant names and
  declared behaviour. No Apple source, header, artwork, font, icon or sound is used or shipped.
- **Screenshots of Mac OS X 10.2** are the reference for the look. They are fetched to a cache and never committed.
- **The theme is redrawn from scratch as data.** The icons are rebuilt from Tango (public domain). The system
  fonts are Noto Sans and DejaVu Sans Mono ([text](../frameworks/text.md)). Otorongo's own panther mark stands
  where Jaguar has the Apple logo.
- **ADE**, the same author's earlier Jaguar-style Wayland desktop, is the origin of the draw-list theme language,
  the compositor skeleton, the Wayland client runtime, the text-editing model, the menu vocabulary and the IPC
  framing. That code is relicensed BSD-2-Clause here. ADE's look is not a reference.
- The licence and provenance rules are in [engineering](../dev/engineering.md).

## 6. Non-goals

- **Other desktops of AbyssBSD.** Otorongo shares nothing with them except standard Wayland protocols.
- **riscv64, powerpc64, 32-bit** (§8).
- **Running Mac binaries.** Otorongo runs FreeBSD ELF programs. Mach-O belongs to AbyssBSD's macOS personality,
  which Otorongo feeds but does not contain.
- **Classic, Carbon, AppleScript, Sherlock, iChat, iTunes.** Some may come later as ordinary applications.
- **An operating system distribution or an installer.** Otorongo is packages and a session on FreeBSD. AbyssBSD's
  installer is a separate program built on Otorongo's kits.
- **A pixel copy of Apple's artwork.** Lucida Grande and Apple's icons are not shipped.
- **A notification centre.** Jaguar has none. Notifications from foreign applications are shown as banners that
  go away by themselves.
- **Any visual style after Jaguar's Aqua** as the default look. Themes of later releases, one per big-cat version,
  are possible later work ([appearance](../frameworks/appearance.md)).

## 7. What 1.0 is

A person installs `otorongo` from packages on FreeBSD 15 and logs in at a Jaguar-style login window. They get:

- a desktop with a menu bar, Finder and Dock;
- Firefox and GIMP running beside them, with Aqua frames and menus in the bar as far as each toolkit allows;
- Otorongo's own Finder, TextEdit, Terminal, Preview, System Preferences and Activity Monitor, written against
  Otorongo's AppKit;
- cut, copy and paste, drag and drop, and Services working across all of them.

A Mac developer takes a small Swift AppKit sample, builds it with `swift build` and `otorongo-bundle`, and runs it
as `Sample.app`. The same binaries run on AbyssBSD. What is built of this, and what is left, is in the
[roadmap](roadmap.md).

## 8. Language and machines

Otorongo is written in Swift 6.4, from FreeBSD's `swift6` package, because Swift is the language a Mac developer
expects and the language the macOS personality's runtime hosts. Small C shims exist only where Swift cannot express
something: C macros, wlroots listener trampolines, control messages, calls that must be made between `fork` and
`exec`.

The supported instruction sets are **amd64 and aarch64**. riscv64 and powerpc64 are not supported: Swift has no
FreeBSD port for them, and the macOS personality is amd64 and aarch64 only. Otorongo therefore cannot be the
desktop on AbyssBSD's RISC-V hardware.

Wire and file formats are parsed as bytes, never as `String` or `Character`, so that Swift's grapheme semantics
cannot change what a parser sees ([architecture §7](architecture.md)).

## 9. Names

User-visible names are **working names**. Packages, bundles and screens keep the Jaguar names (Finder, Dock, System
Preferences, TextEdit, Terminal, Preview, Activity Monitor), because the reference screens and the Mac developer's
expectations depend on them. Whether the shipped names may reuse them is an open trademark question
([roadmap §5](roadmap.md)). Apple's API identifiers (`NSWindow`) are a separate matter with long precedent.

This table is the one place a rename starts. A rename is a change to the table, an edit of the places it lists, and
a rerun of the reference checks. Bundle identifiers are `com.otorongo.<lowercase name>` for applications and
`com.otorongo.<Name>` for session services. Preference domains are `org.otorongo.<name>`.

| Display name | Bundle or service identifier | Package | Where it appears |
|---|---|---|---|
| Finder | `com.otorongo.finder` | `otorongo-shell` | `tools/make-finder-app.sh`, the Dock's first tile, the menu bar's title, reference scenes `finder-*` |
| Dock | `com.otorongo.Dock` | `otorongo-shell` | the session's component list, preference domain `org.otorongo.dock`, the Dock pane |
| SystemUIServer | `com.otorongo.SystemUIServer` | `otorongo-shell` | a session component, not shown to the user |
| System Preferences | `com.otorongo.systempreferences` | `otorongo-apps` | the system menu, the window title, scenes `sysprefs-*` |
| TextEdit | `com.otorongo.textedit` | `otorongo-apps` | document types, scenes `textedit-*` |
| Terminal | `com.otorongo.terminal` | `otorongo-apps` | scenes `terminal-*` |
| Preview | `com.otorongo.preview` | `otorongo-apps` | document types |
| Activity Monitor | `com.otorongo.activitymonitor` | `otorongo-apps` | scenes `activitymonitor-*` |
| System Profiler | `com.otorongo.systemprofiler` | `otorongo-apps` | About This Computer's More Info button |
| Aqua (the theme) | none | `otorongo-appearance` | `Themes/Aqua`, the General pane |
| Otorongo (the system) | none | the `x11/otorongo` port | the panther mark, About This Computer, the login window |

No Apple logo, icon or sound ships. The table is the answer to a trademark objection, not a legal opinion.
