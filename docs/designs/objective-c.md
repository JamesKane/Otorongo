<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Foundation and AppKit in Objective-C

Status: designed, not built

This document says which of Otorongo's kits are written in Objective-C, why, and what Otorongo's own Foundation
and CoreFoundation have to be. Nothing of it is built: AppKit is Swift today, on the toolchain's Foundation
([frameworks](../frameworks/overview.md)), and that source stays the description of what the Objective-C one does
until the latter replaces it.

## 1. The rule

**Foundation, CoreFoundation and AppKit are written in Objective-C and C, from one source that is built twice:**
as ELF libraries on `libobjc2` for native programs, and as Mach-O libraries on an Apple-ABI runtime for the
programs of a macOS personality ([the macOS personality](macos-personality.md)).

The reasons, each from what unmodified macOS programs do (§4):

1. **Programs subclass the kits.** Fourteen surveyed programs subclass 57 classes of AppKit and 11 of Foundation,
   down to the cells of tables and combo boxes. A Swift class can be subclassed from Objective-C only if every
   overridable member is `dynamic`, every other member is `final` or private, no stored field has a size that
   another library decides, and no class member is reached through `type(of:)`. Breaking one of the four is a crash
   in the program, not an error in the build. In Objective-C there is nothing to keep.
2. **Programs hold objects whose layout the compiler fixed.** A constant string, number, array or dictionary lies
   in the program's own data, with a class reference that Foundation must supply. Every surveyed arm64 program has
   constant strings.
3. **Programs use the runtime directly:** they create classes while running, exchange method implementations,
   attach associated objects, add categories to Foundation's classes, catch `NSException`, and observe keys. None
   of this can be said in Swift without Objective-C interoperation, and Swift has none on FreeBSD.
4. **Foundation cannot be Swift under interoperation either.** Swift exports a `String` member to Objective-C only
   through a Foundation that already bridges it to `NSString`. The library that defines `NSString` cannot be built
   on that.

## 2. What is in which language

| Part | Language | Note |
|---|---|---|
| `CoreFoundation` | C | With Foundation, one design (§3.2). |
| `Foundation` | Objective-C | Ours (§3). |
| `AppKit` | Objective-C | Written again from the Swift source, class by class (§6). |
| What uses AppKit: the shell's programs, the applications, the samples | Objective-C | Swift on FreeBSD cannot call Objective-C. |
| `CoreGraphics`, the text engine, `Appearance` | Swift | Behind C interfaces (§7). |
| WindowServer, services, `otorongo-platform`, `otorongo-ipc`, tools | Swift | They do not use AppKit. |

## 3. Foundation and CoreFoundation

### 3.1 One library of our own, for both builds

Foundation is Otorongo's own, and the same source serves the native build and the Mach-O one. AppKit is then
tested against the Foundation it ships with, and a defect is repaired once.

GNUstep's Foundation (`gnustep-base`, LGPL, linked dynamically, [engineering §2.2](../dev/engineering.md)) may
stand in natively while ours is incomplete. It is a stand-in and not a second target: its sources are not read, so
a difference in its behaviour cannot be traced, and AppKit uses only what both have. Nothing ships on it.

### 3.2 Toll-free bridging

`NSString` and `CFStringRef` are one object, and so are the other bridged pairs: arrays, dictionaries, sets, data,
dates, numbers, URLs, locales, time zones, calendars, character sets, attributed strings, run-loop timers, streams
and errors. Every surveyed program passes the same objects to both sides. So:

- every CoreFoundation object begins as an Objective-C object does, and answers `retain`, `release`, `hash`,
  `isEqual:` and `description`;
- a CoreFoundation function accepts an instance of a program's own subclass of the bridged class, and reaches it
  by its methods;
- the two libraries are designed and versioned as one, and CoreFoundation never depends upward on Foundation's
  Objective-C code at link time.

### 3.3 Objects the compiler lays out

Each build's compiler fixes the layout of constant strings, and on Apple's ABI also of constant numbers, arrays
and dictionaries (`NSConstantIntegerNumber`, `NSConstantArray`, `NSConstantDictionary`). Foundation supplies the
class for each layout in each build. These classes are part of the binary interface and never change shape.

### 3.4 The run loop

`CFRunLoop` is the one run loop of a process, and `NSRunLoop` is its face. It is CoreFoundation's largest group of
imports. AppKit's event loop, timers, the Wayland connection's descriptor and service sockets are its sources.
Three behaviours of programs bind it:

- a program may never return from the notice that its launch has finished, and runs its whole life inside it;
- a program may run its own loop in `main` and take AppKit's events itself;
- libdispatch's main queue drains on the main run loop.

### 3.5 What moves into it from the kits

| Today | In Foundation |
|---|---|
| `OtoUndo` (`UndoManager`) | `NSUndoManager` |
| `OtoAttributes`, the workaround for attribute values | Not needed: `NSAttributedString` is ours |
| `DistributedNotificationCenter` in AppKit, over `notifyd` | `NSDistributedNotificationCenter`, over the same service |
| `OtoRuntime`: `Selector`, action tables, `@Responder` | Not needed: the runtime has selectors |
| Preferences as `<domain>.plist` through `UserDefaults` | `CFPreferences` and `NSUserDefaults`, the same files |

## 4. What programs ask of it

Counted from the import lists of fourteen macOS programs: eight games, a browser built on Chromium, and five
applications (an editor that draws itself, a large portable tool, one made with SwiftUI, one with Electron, and a
commercial application made for the Mac). An import list shows classes and functions and no Objective-C method, so
every figure is a minimum.

| Surface | Count | The largest part |
|---|---|---|
| Classes of Foundation | 82 | `NSString` and `NSNotificationCenter` in all fourteen; `NSNumber`, `NSFileManager`, `NSProcessInfo`, `NSBundle`, `NSThread` in eleven or more |
| Bridged classes, exported by CoreFoundation | 25 | `NSArray` and `NSDictionary` in all; `NSData`, `NSURL`, `NSDate` and the mutable collections in twelve or more; `NSUserDefaults` in ten |
| Functions and constants of Foundation | about 90 | `NSLog`, the search-path and home-directory functions, the rectangle functions, the error keys |
| C symbols of CoreFoundation | 334 | `CFRunLoop` (27), `CFString` (about 30), `CFBundle`, `CFNotificationCenter`, `CFMessagePort`, `CFPreferences` |
| Entry points of the Objective-C runtime | about 95 | Message sends, reference counting with weak references, exceptions, properties, associated objects, class creation |
| Classes of Foundation that are subclassed | 11 | `NSThread`, `NSOperation`, `NSFormatter`, `NSURLProtocol`, `NSUndoManager`, `NSValueTransformer`, `NSKeyedUnarchiver`, `NSBundle`, `NSScriptCommand`, `NSInputStream`, `NSObject` |

What the counts order:

1. **What every program needs:** the root class and the runtime's glue, strings with constant strings, the
   collections, data, numbers, dates, URLs, the autorelease pool, errors and exceptions, the notification centre,
   bundles, process information, the file manager, threads, the run loop and timers, user defaults, locales.
2. **What a large game needs beyond that:** `NSURLSession` with its requests and responses, `NSTask` and `NSPipe`,
   `NSOperationQueue`, JSON and property-list serialisation, `NSPredicate`, `NSScanner`, character sets, UUIDs.
3. **What applications need beyond that:** keyed archiving, which nibs are stored in (four programs import
   `NSKeyedUnarchiver`, three `NSNib`); key-value coding and observing; formatters; sort descriptors;
   `NSInvocation`; Apple events; distributed notifications.
4. **What exists by name and answers that it is not available:** `NSMetadataQuery` and iCloud's keys,
   `NSUserNotification`, `NSNetService`, `NSAppleScript` and the scripting classes, `NSXPCConnection`. A program
   that links a class does not start without it, even where it never calls it. Such a class answers as Apple's does
   on a Mac without the service, which is no silent stub ([the macOS personality §5](macos-personality.md)).

Foundation's Swift interface, which only the SwiftUI program imports, is not designed.

## 5. Two runtimes

| | Native | Mach-O |
|---|---|---|
| Object format | ELF | Mach-O |
| Runtime | `libobjc2` (MIT), from FreeBSD's ports | The personality's, with Apple's binary interface |
| Programs | Otorongo's own | Unmodified macOS programs, which were compiled for that interface |
| Blocks | The blocks runtime that `libobjc2` is built with | The personality's `libSystem` |

The source assumes neither: it uses the language and the runtime's public functions, and no structure of either
runtime. What only one has is behind one header.

## 6. AppKit

AppKit is written again in Objective-C, with the Swift AppKit and its tests as the description of its behaviour.
The names, selectors, enumerations and option sets do not change: the Swift source already carries Apple's
([frameworks §6](../frameworks/overview.md)), and its enumerations are already C (`CAppKit`). Its engines (layout,
event routing, the Wayland client behind `WindowBackend`) move with it or stay in Swift behind C, part by part.

Classes that programs subclass although Apple never documented them (`NSThemeFrame`, `NSNextStepFrame`, which draw
a window's frame) exist by name.

## 7. The boundary to the Swift kits

- **`CoreGraphics`' C interface is Apple's own:** `CGContextRef` and the functions on it. It is the interface
  Mach-O programs import as well, so it is written once, as `@_cdecl` functions over the Swift implementation with
  our own headers ([frameworks §6 rule 8](../frameworks/overview.md)).
- **The text engine** gets a C interface for AppKit's text classes, shaped so that a `CoreText` face is the same
  functions.
- **`Appearance`** paints parts into a `CGContextRef` by name and state.
- **Geometry** (`CGFloat`, `CGPoint`, `CGSize`, `CGRect`) is declared in a C header of ours with the layout the
  Swift kits already use.
- **No object of Foundation or AppKit crosses the boundary.** Strings cross as UTF-8 or UTF-16 buffers, and images
  and fonts as the kits' own references.
- **The kits' own references are CoreFoundation objects.** Programs call `CFRetain`, `CFRelease` and `CFEqual` on
  a `CGImageRef`, keep a `CGColorRef` in an `NSArray`, and pass a `CTFontRef` where an `NSFont` is expected. So
  every type of `CoreGraphics` (`CGColor`, `CGColorSpace`, `CGImage`, `CGPath`, `CGFont`, `CGGradient`,
  `CGDataProvider`, `CGContext` and the rest) and of the `CoreText` face is registered with CoreFoundation's
  runtime, and an instance begins as §3.2 requires. For this CoreFoundation gives the kits a C interface that
  registers a type and allocates an instance of it. `CoreGraphics` and the text engine therefore depend on our
  CoreFoundation in both builds, and do not use the toolchain's. How a Swift object stands behind such an instance
  is not designed (§10).

## 8. Sources and licences

| Source | Use |
|---|---|
| Apple's public documentation, and the published shape of the API | The reference ([engineering §2.2](../dev/engineering.md)). |
| The behaviour of programs on a Mac | Observed, and compared by one program run on both. |
| Otorongo's Swift AppKit and its tests | The description of AppKit. |
| `libobjc2` (MIT) | Linked. |
| `gnustep-base` (LGPL) | Linked dynamically as a stand-in (§3.1). Sources not read. |
| Apple's APSL sources (CoreFoundation, objc4) | Allowed; a file taken from them stays under the APSL ([engineering §2.2](../dev/engineering.md)). |
| Darling, GNUstep's sources | Not consulted. |

## 9. What it costs

- **Swift programs have no AppKit on FreeBSD.** The Swift SDK, the two-SDK test and the `@Responder` shim end with
  the Swift AppKit. A program for Otorongo is written in Objective-C, and builds on a Mac from the same source.
- **AppKit, 27,800 lines of Swift, is written again,** and so is every part of the shell, the applications and the
  samples that uses it.
- **Foundation is ours to write and keep,** where the toolchain's came for nothing.
- **Two languages in one tree,** with a C boundary between them that both sides must keep.

## 10. Open items

1. **No real control has run this way.** The evidence is a framework of three classes on `libobjc2`, subclassed by
   a program, with a later release of the framework under the same program binary, on Linux and FreeBSD amd64. Not
   shown: one of Otorongo's controls in Objective-C drawing through the Swift `CoreGraphics`; aarch64; exceptions,
   blocks and `@synchronized` on FreeBSD; anything on an Apple-ABI runtime.
2. **Two CoreFoundations in one process.** The Swift kits import the toolchain's Foundation, which carries a
   CoreFoundation of its own. Whether its symbols collide with ours in a native process is not checked. If they
   do, the Swift kits below AppKit stop importing Foundation.
3. **Which methods programs call** is not counted. The selectors are in each program's Objective-C sections and
   can be listed without running it.
4. **Sources for CoreFoundation and Foundation by licence.** The C CoreFoundation inside swift-corelibs-foundation
   (Apache-2.0) and Cocotron's Foundation (MIT) are candidates. Neither is checked file by file, and neither is in
   [LICENSES.md](../../LICENSES.md).
5. **The Apple-ABI runtime** is the personality's, and where it comes from is its licence question.
6. **Whether Swift programs keep an AppKit** by a generated Swift interface over the C and Objective-C one. Not
   designed.
7. **The order in which the shell and the applications move,** and whether the Swift AppKit is kept building
   beside the new one until they have.
8. Auto Layout, bindings, nib loading and CoreAnimation are not designed. One surveyed application has 507 nibs.
9. **Swift objects behind CoreFoundation instances** (§7). Three ways are known: the instance holds a reference to
   the Swift object and releases it in its finalizer; the Swift class is laid out so that it begins as a
   CoreFoundation object does; or the type's storage moves to C and the Swift code works on it. The first costs
   two allocations for each object, the second depends on Swift's object layout, and the third rewrites the kit's
   types. None is tried. It also settles item 2 for these kits: they stop importing the toolchain's Foundation.
