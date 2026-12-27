<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Otorongo and AbyssBSD's macOS personality

Status: designed, not built

This document says how Otorongo's kits become the framework layer of AbyssBSD's macOS personality, and which
constraints that puts on Otorongo's source. The constraints are in force and the source follows them (§3.4); the
Objective-C kits ([Objective-C](objective-c.md)), the extra faces and the service bridge are not built. The
personality itself is designed in AbyssBSD's `docs/designs/darwin.md`, called "the personality design" below.

## 1. The relationship

AbyssBSD runs unmodified FreeBSD 15 ELF binaries. Otorongo is ordinary FreeBSD userland, so **Otorongo runs on
AbyssBSD as a native desktop, with no personality at all.** The macOS personality is a separate thing: unmodified
Mach-O programs for macOS, loaded under AbyssBSD's kernel and linked against frameworks with Apple's names. The
personality design splits those frameworks in two tiers: a small Cocoa surface that games need (an application
object and its run loop, a window, a view, events, screens, a display link), and the wider surface that ordinary
applications need (full `AppKit`, `CoreGraphics`, `CoreText`). **Otorongo's kits are the planned source of both
tiers**: one source, built a second time as Mach-O inside the personality's runtime bundle. Foundation and AppKit
are Objective-C there and natively; `CoreGraphics` and the text engine are Swift behind C interfaces (§3). The
personality design allows Swift there for frameworks that come from Otorongo.

So Otorongo is useful twice:

1. as a Jaguar-style desktop and a Cocoa-shaped SDK on stock FreeBSD, which also runs unchanged on AbyssBSD;
2. as the source of the frameworks inside the personality's runtime bundle.

Otorongo is also one of the desktops that personality processes run under.

## 2. What is shared, and what is not

| The personality needs | Otorongo has | Shared how |
|---|---|---|
| The small `AppKit` for games: `NSApplication` and its run loop, `NSWindow`, `NSView`, `NSEvent`, `NSScreen`, cursor capture | `AppKit` in Swift ([AppKit](../frameworks/appkit.md)); designed in Objective-C | The same Objective-C source. This surface is a strict subset of what Otorongo's own Finder needs. |
| The full `AppKit` | `AppKit` as far as Otorongo's applications have needed it | The same source; the personality grows it toward the macOS release it targets. |
| `QuartzCore`: a display link, `CAMetalLayer` | Not built. Designed: a `QuartzCore` package with a display link over presentation feedback and frame callbacks | The display link is shared. `CAMetalLayer` and Metal are the personality's. |
| `CoreGraphics` (Quartz 2D) | `CoreGraphics` on cairo ([CoreGraphics](../frameworks/coregraphics.md)) | The same source. A C interface for Mach-O callers is added on the personality's side (§3.4). |
| `CoreText` | The text engine, whose public face is AppKit's text classes ([text](../frameworks/text.md)) | The engine is shared. A `CoreText` face is added when the personality needs it. |
| `CoreAnimation` | Nothing | Not shared. The compositor's effects are parameters of the WindowServer, not a framework. |
| `Foundation`, `CoreFoundation` | The toolchain's Foundation, used as shipped; one of Otorongo's own is designed | The same Objective-C and C source, once it exists (§3.3). The toolchain's cannot be shared: it is not an Objective-C library. |
| A Mach bootstrap registry | `bootstrapd`: a name goes in, a connection comes out ([services](../desktop/services.md)) | The same *model*: look up a name, get a capability, talk directly. Different transport: a Unix socket descriptor natively, a Mach send right in the personality. |
| Pasteboard, distributed notifications, Launch Services, menus | `pbs`, `notifyd`, `lsd`, each application's menu service | The same service protocols behind the transport. A Mach-O application and an Otorongo application in one session see one pasteboard. |
| `.app` bundles | Real `.app` bundles with `Info.plist` | The same layout and keys, so `lsd` indexes both kinds. A native executable is in `Contents/FreeBSD`, a Mach-O one in `Contents/MacOS`. Confining an application in a jail is the personality's work. |
| Buffers shared with the compositor | The WindowServer accepts `wp_linux_dmabuf_v1` | A standard protocol; nothing of Otorongo's own. |
| Audio | Not shared. Otorongo's volume control uses the system mixer directly | Open (§7). |
| `libobjc` with Apple's binary interface, `dyld`, `libSystem`, Metal, game controllers | Nothing | The personality's alone. |

The rule this table encodes: **share the engines and the service protocols; do not share binaries or transports.**
Every row marked "the same source" must build two ways (§3).

## 3. One source, two ABIs

A Mach-O application calls `objc_msgSend(window, @selector(setTitle:), ...)` on a class registered with the
Objective-C runtime under the name `NSWindow`. Swift on FreeBSD has no Objective-C interop: a Swift
`class NSWindow` there is a Swift class, invisible to any Objective-C runtime. The same AppKit must serve both.

### 3.1 The options

- **A. Recompile with Objective-C interop.** Build the same Swift framework source for an Apple target triple
  (`x86_64-apple-macosx`, `arm64-apple-macosx`) with `-enable-objc-interop`, against the personality's `libobjc`
  and its Objective-C Foundation. Public classes descend from `NSObject` and are marked `@objc`, so they become
  real Objective-C classes with Apple's names and selectors.
- **B. Engines and a generated facade.** Keep all logic in Swift engines behind a C boundary (`@_cdecl`), and
  generate thin Objective-C classes that forward to the engines.
- **C. Two implementations.** One AppKit for native applications, another for the personality, sharing nothing
  above the drawing layer.
- **D. One implementation in Objective-C.** AppKit and Foundation are Objective-C source, compiled for `libobjc2`
  natively and for the personality's runtime as Mach-O. The Swift kits below them are reached through C.

**D is the design** ([Objective-C §1](objective-c.md)). Mach-O programs subclass AppKit's classes, and under A a
Swift class survives that only while four rules are kept in every class, each of which fails as a crash in the
program. A also needs an Objective-C Foundation to exist before it can export one `String` member (§3.3), so it
never removed the need for D's Foundation. B and C are two AppKits to keep alike.

### 3.2 The rule for the Swift source

1. **The public API is class-based and selector-shaped.** Foundation's `NSObject` is the root of every public
   framework class. Target-action, delegates, the responder chain and menu validation work by named selector: a
   native `Selector` type over a per-class method table on FreeBSD, the real `SEL` under interop. Public API has no
   generics on classes, no behaviour that exists only in a protocol extension, and no Swift-only value type where
   Apple has a class. This constraint is cheap to keep from the start and impossible to add later.
2. **Spelling follows the Swift-imported macOS SDK** (`NSWindow(contentRect:styleMask:backing:defer:)`,
   `NSButton.title`). There is no version ceiling on API. That gives the *two-SDK test*: one Swift source builds on
   a Mac and on Otorongo, with one documented shim for actions. Swift without Objective-C interop rejects `@objc`
   and `#selector`, so an action is declared `@IBAction`, referred to as `Selector("name:")`, and its class
   carries the `@Responder` macro, which builds the native action table and expands to nothing on a Mac. The test
   is the developer's bridge and a conformance check for the personality.
3. **Engines stay below the API line.** Layout, drawing, text, event dispatch, hit-testing and the window-server
   protocol are internal Swift that assumes neither class model. If option A fails, these are what option B wraps.
4. **The evidence for A is static.** `spikes/objc-interop/` builds a three-class slice of AppKit for both Apple
   triples with Objective-C interop, from open-source parts and Otorongo's own headers only, with no Apple SDK. The
   resulting Mach-O library exports real Objective-C classes with Apple's names and selectors, and an Objective-C
   caller written Cocoa-style links against it. The same directory builds option B. Nothing has run on an
   Objective-C runtime.

These rules stay in force for as long as the Swift AppKit is the one that is built. Rules 1 and 2 are what make it
the description of the Objective-C AppKit: the names, the selectors and the class tree carry over unchanged. Rule 3
decides what stays in Swift under option D.

The rule as the kits state it is in [frameworks](../frameworks/overview.md).

### 3.3 Foundation is the sharpest edge

Native Otorongo uses the toolchain's Foundation (swift-foundation and swift-corelibs-foundation, Apache-2.0),
which is not bridged to Objective-C. The personality needs an Objective-C Foundation (`NSString` as a real class,
toll-free bridged to `CFString`). **That Foundation is designed as Otorongo's own, in Objective-C and C, the same
source natively and in the personality** ([Objective-C §3](objective-c.md)). The Apple-ABI runtime under it stays
the personality's. Until it exists, Otorongo's Swift frameworks:

- use Swift standard types (`String`, `Array`, `URL`, `Data`, `Date`) in public API, exactly as the Swift-imported
  macOS SDK does, so that bridging is the job of the personality's Foundation under option A;
- never reach into Foundation's internals or depend on `NSString` identity;
- re-export the `CGFloat`, `CGPoint`, `CGSize` and `CGRect` that the toolchain's Foundation defines off Apple
  platforms, and define none of their own.

A `String` member of a public class is exported to Objective-C only when the Foundation it is built against can
bridge it to `NSString`. So under option A too, no Objective-C face of the kits can be built before an Objective-C
Foundation exists.

### 3.4 What the source carries for it

Built:

- AppKit's public classes are written with `#if OTO_OBJC @objc(ExactName) @objcMembers #endif`. The explicit name
  keeps the runtime name unmangled. `OTO_OBJC` is defined by no build in this repository.
- Actions use the shim of §3.2 everywhere, in the kits, the shell, the applications and the samples.
- `CoreGraphics`' enumerations and option sets (`CGBitmapInfo`, `CGBlendMode`, `CGLineCap`, ...) are Swift types
  that carry Apple's raw values exactly, so that a C face can convert at the boundary by raw value.
- The public API is checked for spelling against Apple's public documentation, class by class.

Not built, and required only by option A, which is not the design (§3.1). Of this list, option D keeps the C
headers for `CoreGraphics`:

- **Enumerations and option sets of AppKit in C headers** (`NS_ENUM`, `NS_OPTIONS` in the form swift-corelibs
  uses). `@objcMembers` silently drops a member whose type is a Swift option set, so the types that cross an
  Objective-C class must be C types. AppKit's are Swift types.
- **Explicit selector names** where Swift's naming differs from Cocoa's: `isHidden` would export `setIsHidden:`,
  so the member carries `@objc(setHidden:)` under the same `#if`.
- **C headers for `CoreGraphics`** (`CF_ENUM`, `CF_OPTIONS` with the same raw values), written when the
  personality needs a C face.
- **A main executor tied to the run loop** in the personality's Swift concurrency runtime, because the kits' entry
  points are `@MainActor`.
- **A pinned compiler shared by both sides.** The compiler must match the macOS standard library's binary modules
  exactly, so the personality's build pins one Swift version for the kits and for that library.
- **Attributed strings on the real Foundation.** Natively, AppKit's attribute value classes have a private
  CoreFoundation-registered base class to work around a defect of the toolchain's `NSAttributedString`
  ([text](../frameworks/text.md)). Under the personality's Foundation the workaround is not needed and is left out.

## 4. Standard protocols on the personality's path

Personality processes must work under any Wayland compositor: Otorongo's WindowServer, Sway, another desktop of
AbyssBSD. So ([architecture §8.4](../overview/architecture.md)):

- Everything the small `AppKit` needs uses **standard Wayland protocols only**: `xdg_shell`, `xdg_decoration`,
  `wp_presentation`, `wp_linux_dmabuf_v1`, `wp_linux_drm_syncobj_v1`, relative pointer, pointer constraints,
  cursor shape, `xdg_activation`, fractional scale, viewporter.
- AppKit draws its own Aqua window frames, client-side. They look right under any compositor.
- Otorongo's own protocols (the global menu bar, sheets and drawers, application hiding) are **optional
  enhancements**, probed at run time. Without them AppKit degrades: menus are a strip inside the window, a sheet is
  a centred modal panel. Nothing fails.

## 5. Constraints Otorongo keeps so that it can be adopted

- **Licence.** BSD-2-Clause with SPDX headers. GPL code is never consulted, Darling in particular. GNUstep's libraries
  may be linked dynamically and its sources are not consulted for our own code
  ([engineering.md §2.2](../dev/engineering.md)). Apple's APSL-2.0 sources are not consulted unless the licence
  policy comes to allow it. Apple's public
  documentation and the declared shape of its public API are the reference
  ([engineering](../dev/engineering.md)).
- **Instruction sets.** amd64 and aarch64 only, as the personality.
- **No message bus**, no `dbus-daemon`, no systemd, logind or PipeWire in the session
  ([architecture §8.5](../overview/architecture.md)).
- **No silent stubs.** An API that is not implemented is absent or fails in its documented way and says so once,
  matching the personality's own rule.
- **Run-time feature probing**, never assumption: dma-buf, explicit-sync timelines, protocol versions.

## 6. What Otorongo does not do for the personality

- Mach-O loading, `dyld`, the Apple-ABI `libobjc`, `libSystem`, Mach IPC and Metal: all on the personality's
  side.
- Pretend to be a current macOS to native applications. Natively, Otorongo is a Jaguar-styled desktop whose API
  grows with its own applications. The personality grows the same frameworks toward the macOS release it targets;
  Otorongo's job is to make the core the right foundation for that growth, not to reach it. Auto Layout, bindings,
  CoreAnimation and TextKit 2 are not built.
- Schedule the personality's work, or wait for it.

## 7. Open items

1. **Option D is unproven on an Apple-ABI runtime.** Natively it has run as three test classes on `libobjc2`
   ([Objective-C §10](objective-c.md)). A run of the Objective-C kits on the personality's own `libobjc` waits for
   that runtime.
2. **Audio.** Whether an audio layer over `sound(4)` is shared by Otorongo and the personality, or left to the
   personality.
3. **Services.** The default is one set of services per session: the personality's bootstrap server bridges Mach-O
   clients to Otorongo's socket services, and the runtime bundle carries no second `pbs` or `lsd`. The bridge is
   not designed in detail. Under a desktop other than Otorongo, those services must still be started for
   personality processes.
4. **The exit of this work** is a Mach-O AppKit test application that runs under the personality on frameworks
   built from Otorongo's source. Nothing toward it beyond §3.4 is built.
5. The items listed as not built in §3.4.
