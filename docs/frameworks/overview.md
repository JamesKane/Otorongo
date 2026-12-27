<!-- SPDX-License-Identifier: BSD-2-Clause -->

# The frameworks

Status: partly built

The frameworks ("kits") are the libraries an application links: `CoreGraphics`, the text libraries, `Appearance`,
`AppKit` and the small runtime under it. This document describes them as a whole: what is in scope, what each
module is for, the rule every public API follows, how an application is built against them, how they stay
binary-compatible, and how they are tested. AppKit and a Foundation of Otorongo's own are designed in Objective-C
and not built ([Objective-C](../designs/objective-c.md)); this document describes the Swift kits that are.

Per-module detail is in [coregraphics.md](coregraphics.md), [text.md](text.md), [appearance.md](appearance.md) and
[appkit.md](appkit.md).

## 1. Scope: Jaguar's Cocoa, spelled as the modern SDK spells it

The public API is **Mac OS X 10.2's Cocoa**, spelled the way the modern Swift-imported macOS SDK spells it
(`NSWindow.StyleMask`, `addSubview(_:)`, `CGContext.fillPath(using:)`). A Mac developer's Swift source is the
target: the same file should build on a Mac and on Otorongo (§4.3).

Jaguar's class list is the base, not a ceiling. The Jaguar line limits the **visual style**
([appearance.md §1](appearance.md)); it does not limit developer API. A symbol is never removed, hidden or avoided
because of when Apple introduced it. What gets built is what the next application needs, in the modern SDK's
spelling. A later addition is marked with its introducing macOS version in its doc comment.

| In Jaguar's Cocoa (the base) | Later than 10.2, or not Cocoa (built only when an application needs it) |
|---|---|
| `NSApplication`, `NSWindow`, `NSPanel`, `NSView`, `NSResponder`, `NSEvent`, `NSCursor`, `NSScreen` | Bindings and `NSController` (10.3) |
| `NSControl`/`NSCell` and all Jaguar controls: buttons (push, check, radio, bevel, disclosure), `NSPopUpButton`, `NSSlider`, `NSTextField`, `NSSecureTextField`, `NSComboBox`, `NSStepper`, `NSProgressIndicator`, `NSColorWell`, `NSMatrix`, `NSForm`, `NSTabView`, `NSBox`, `NSSplitView`, `NSImageView` | Auto Layout (10.7), `NSStackView` |
| `NSScrollView`, `NSClipView`, `NSScroller`, `NSTableView`, `NSOutlineView`, `NSBrowser` | View-based tables (10.7), `NSCollectionView` |
| `NSMenu`, `NSMenuItem`, `NSStatusBar`/`NSStatusItem`, Services menu | `NSPopover`, `NSTouchBar` |
| `NSToolbar`, `NSDrawer`, sheets (`beginSheet`) | `NSVisualEffectView`, full screen |
| Text: `NSTextView`, `NSTextStorage`, `NSLayoutManager`, `NSTextContainer`, `NSFont`, `NSFontManager`, `NSParagraphStyle`, rulers | TextKit 2 |
| `NSDocument`, `NSDocumentController`, `NSWindowController`, `NSUndoManager` | Versions, autosave in place (10.7) |
| `NSOpenPanel`, `NSSavePanel`, `NSAlert`, `NSColorPanel`, `NSFontPanel`, `NSPrintPanel` | `NSSharingService` |
| `NSImage`, `NSBitmapImageRep`, `NSColor`, `NSBezierPath`, `NSGraphicsContext`, `NSAffineTransform` | `CALayer`-backed views (10.5) |
| `NSPasteboard`, drag and drop (`NSDraggingSource`/`Destination`), `NSWorkspace` | `NSUserNotification` |
| Keyed archiving and `.nib` loading (10.2 keyed nibs) | Storyboards, SwiftUI |
| Autoresizing masks (springs and struts) | Constraints |

**Absent, not stubbed.** A class or method that is not built does not exist. Using it is a compile error, which is
more honest than a call that logs and does nothing. Where a kit accepts an argument it cannot honour (a blend mode
the backend lacks, a decode array), it says so once per process on standard error and does the nearest documented
thing (`Unsupported.note`, [coregraphics.md §7](coregraphics.md)).

Which names of the left column exist today, and which later names have been added, is reported by
`tools/docs/api-coverage.py`, which reads the kits' sources; nobody keeps that list by hand. Not built from the left
column: `.nib` loading, keyed archiving, printing and `NSPrintPanel` ([appkit.md](appkit.md) has the list).

**Clean room.** The API's shape comes from Apple's public documentation and the modern SDK's published Swift
spellings only. Apple's headers and source, GNUstep and any other reimplementation of the kits are never read. GPL
code is never read.

## 2. Modules

Kits depend only on lower kits and support libraries, and never on the WindowServer, the services, the shell or the
applications. The WindowServer never depends on AppKit. Each row is a SwiftPM package under `Packages/`.

| Package | Library product | Swift modules | Depends on |
|---|---|---|---|
| `otorongo-platform` | `OtoPlatform` | `OtoPlatform`, C `COtoPlatform` | system only |
| `otorongo-ipc` | `OtoIPC` | `OtoIPC` | platform |
| `otorongo-coregraphics` | `CoreGraphics` | `CoreGraphics`; private C `CCairo`, `CGBackend`, `CGJPEG` | cairo, libjpeg-turbo |
| `otorongo-text` | `OtoTextKit` | `OtoText`, `OtoTextModel`, `OtoUndo`, `OtoAttributes`, `OtoRTF`; private C `COtoText` | coregraphics; FreeType, HarfBuzz, fontconfig |
| `otorongo-appearance` | `Appearance`, `ForeignTheme` | `Appearance`, `ForeignTheme` | coregraphics, text |
| `otorongo-appkit` | `OtoAppKit` | `AppKit`, `OtoRuntime`, `WaylandClient`, C `CAppKit`; build-time `AppKitMacros` | all of the above; libwayland-client, xkbcommon; swift-syntax (build time) |

Every kit's library product is a shared library. A package has one product for all its targets (`OtoTextKit`,
`OtoAppKit`), because two products that share a target would each embed a copy of it, and two copies of a class are
two types. A program that uses a kit's symbols names that product itself in its manifest: the linker does not look
through a library's own dependencies.

Modules whose names are Apple's (`CoreGraphics`, `AppKit`) are public API. The `Oto…` modules, `Appearance` and
`WaylandClient` are internal to Otorongo: their declarations are marked `@_spi(Otorongo)` where another package
needs them, so the boundary is visible in source and nothing of them appears in an application's view of the kit.

### 2.1 `OtoPlatform` (internal, C and Swift)

Thin C shims for what Swift cannot express safely, and their Swift wrappers: descriptor passing over Unix sockets
(`SCM_RIGHTS`), peer credentials, one async-signal-safe `Spawn` (every `fork` is made in C), process descriptors,
`kqueue` helpers, the executable's own path, a signal pipe. It also holds what differs between FreeBSD, AbyssBSD and
Linux, so that no kit has system-specific code.

### 2.2 Foundation and the core services

The kits use the toolchain's own Foundation (swift-corelibs-foundation) unchanged: `URL`, `Data`, `Date`,
`NotificationCenter`, `UserDefaults`, `Bundle`, `PropertyListSerialization`, `FileManager`, `NSAttributedString`
and the geometry types. Three facts about it shape the kits:

- A `DispatchSource` on the main queue serves file descriptors in the main run loop, so AppKit runs one loop for
  Wayland, service sockets, timers and file watches.
- `UserDefaults` keeps a domain as `<domain>.plist` in the XDG configuration home (`$XDG_CONFIG_HOME`, else
  `~/.config`).
- It has no `UndoManager`, and its `NSAttributedString` cannot hold an arbitrary Swift class as an attribute value.
  Otorongo supplies `UndoManager` (`OtoUndo`) and a base class for attribute values (`OtoAttributes`); both are in
  [text.md §6 and §7](text.md).

A type of Otorongo's own can never take a name Foundation already uses. With `import Foundation` beside the kit's
import, which is ordinary Cocoa source, the name is ambiguous and the file does not compile. This is why
`NSAttributedString` stays Foundation's.

What Foundation lacks and AppKit adds: `DistributedNotificationCenter` (over the `notifyd` service) and the client
side of the service connections ([../desktop/services.md](../desktop/services.md)).

### 2.3 `CoreGraphics`

The Quartz 2D API over a private cairo backend: bitmap contexts, paths, colours and colour spaces, gradients,
images, clipping, blend modes, shadows and transparency layers. It is the only thing in Otorongo that rasterizes
vector drawing; every kit above draws through it. See [coregraphics.md](coregraphics.md).

### 2.4 The text libraries

One engine, with AppKit's text classes as its Cocoa face.

- `OtoText` (internal): fonts found through fontconfig, shaping with HarfBuzz at fractional unhinted advances,
  fallback by coverage, a run cache, and drawing shaped runs into a `CGContext`.
- `OtoTextModel` (internal): the Unicode algorithms that need no font (line breaking, bidirectional text) and a
  plain-text editing model.
- `OtoUndo`: `UndoManager`.
- `OtoAttributes`: the base class of AppKit's attribute values.
- `OtoRTF`: an RTF reader and writer over a neutral document model.

Paragraph layout, `NSTextStorage`, `NSLayoutManager` and `NSTextView` live in AppKit. A `CoreText` face over the
same engine is designed for the Objective-C personality and is not built. See [text.md](text.md).

### 2.5 `Appearance` (internal)

Aqua as data. A theme is a directory of colour and metric tokens and *draw lists*; `Appearance.drawPart(_:state:in:
context:)` runs a part's list into a `CGContext`. AppKit's controls and frames, the shell and the WindowServer's
frames for foreign windows all ask it to draw parts and never paint Aqua themselves. See
[appearance.md](appearance.md).

### 2.6 `WaylandClient` (internal)

The client side of Wayland for AppKit, its only user: the registry (versions capped against one table),
`xdg-shell` toplevels and popups, shared-memory buffers, the seat (keyboard through xkbcommon, pointer), the data
device for the clipboard and drag and drop, `text-input-v3`, fractional scale, cursor shape, and Otorongo's own
protocols when the compositor advertises them. See [appkit.md](appkit.md).

### 2.7 `AppKit`

AppKit is the application kit: `NSApplication` and its single run loop on the main actor, events, the responder
chain, windows with client-side Aqua frames (so they are right under any Wayland compositor), views with
dirty-rectangle drawing once per frame callback, controls and cells that draw through `Appearance`, menus published
to the menu bar, the Cocoa text system, documents and undo, panels, sheets, drawers, the pasteboard, drag and drop
and the Services menu. Its classes, their behaviour and their deviations from Cocoa are in [appkit.md](appkit.md);
[../guide/coming-from-cocoa.md](../guide/coming-from-cocoa.md) is the guide for a Mac developer.

`import AppKit` re-exports `Foundation`, `CoreGraphics`, `OtoRuntime`, `CAppKit`, `OtoAttributes` and `OtoUndo`, so one import
is enough, as on a Mac.

### 2.8 `OtoRuntime`: selectors and actions

Swift without Objective-C interoperation (FreeBSD, Linux) rejects `@objc` and `#selector`. Cocoa's target-action,
the responder chain and menu validation all work by selector, so `OtoRuntime` supplies the part of the Objective-C
runtime they need. It is the lowest module AppKit's classes see, and it is compiled only where the `ObjectiveC`
module does not exist (`#if !canImport(ObjectiveC)`).

| Name | What it is |
|---|---|
| `Selector` | A value holding a method's Objective-C name (`"convert:"`). `Hashable`, `Sendable`, constructible from a string literal or `Selector("…")`. |
| `ActionMethod` | `@MainActor (AnyObject, Any?) -> Void`: an action, called with the target and the sender. |
| `ActionTarget` | A protocol for classes whose actions can be reached by selector. Its one requirement is `static var _otoActions: [Selector: ActionMethod]`, the class's actions with its superclass's included. `NSResponder` conforms. |
| `@Responder` | An attached macro that writes `_otoActions` for a class (below). |
| `Actions` | The lookup. `method(_:of:)` reads a class's table once and caches it per class (`ObjectIdentifier`). `responds(_:to:)` answers whether a target has an action. `deliver(_:to:from:)` calls it if present and returns `.performed` or `.unrecognized`, without trapping. `send(_:to:from:)` calls it and stops the program if it is absent. |
| `NSObject.responds(to:)` | An extension on Foundation's `NSObject`. Only actions are reachable by selector. |

**The `@Responder` macro.** It scans the class it is attached to for methods marked `@IBAction` and generates, for
each, one entry in a `class var _otoActions`. The macro is implemented in `AppKitMacros` (swift-syntax) and has two
roles:

- *Member role.* It writes the table. If the class does not already conform to `ActionTarget` (a plain `NSObject`
  subclass, or a class with no superclass), the table is a root `class var`. If it does (a subclass of
  `NSResponder`, or of another `@Responder` class), the table is an `override` that starts from
  `super._otoActions` and adds its own entries, so actions are inherited and a subclass may replace one. An `open`
  class gets an `open` table and a `public` class a `public` one, so an application can subclass AppKit's classes
  and add actions.
- *Extension role.* It adds the `ActionTarget` conformance where the class lacks it.

The compiler tells both roles which conformances are missing, so the same attribute works on every kind of class.
Each entry is a closure that casts the target to the class and calls the method. The sender is passed as declared:
`Any?` unchanged, an optional class type by `as?`, a non-optional class type by `as!`.

**Selector spelling.** A selector is spelled as Swift spells the method for Objective-C, so one `Selector("…")`
names the method on Otorongo and on a Mac:

| Method | Selector |
|---|---|
| `func convert(_ sender: Any?)` | `convert:` |
| `func revert(sender: Any?)` | `revertWithSender:` |

An action takes exactly one parameter, its sender; the macro reports any other count as an error.

**Unknown actions follow Cocoa.** With an explicit target, an action is sent without asking whether the target has
it; a target without the method is a programming error and the program stops with "unrecognized selector … sent to
…", as Cocoa raises. Only a nil target searches the responder chain, and that search returns false when nothing
handles the action.

Where Objective-C exists the macro expands to nothing: `@IBAction` already implies `@objc`, `Selector` is the real
`SEL`, and the runtime dispatches.

## 3. How an application is built

### 3.1 The source

An application is ordinary Cocoa source in Swift, with three rules that make one source build on both systems (the
*action shim*):

- declare action methods with `@IBAction`;
- write selectors as `Selector("convert:")`, never `#selector` (a Mac build warns "use '#selector' instead", which
  is expected);
- put `@Responder` on every class that has actions.

```swift
import AppKit

@Responder
final class Controller: NSObject {
    @IBAction func convert(_ sender: Any?) { … }
}
button.target = controller
button.action = Selector("convert:")
```

There is no nib: the interface is built in code.

### 3.2 Inside the repository (SwiftPM)

A package in `Packages/` depends on the kits by path and names each shared library it uses:

```swift
dependencies: [
    .package(path: "../otorongo-appkit"), .package(path: "../otorongo-coregraphics"), .package(path: "../otorongo-text"),
],
targets: [.executableTarget(name: "MyApp", dependencies: [
    .product(name: "OtoAppKit", package: "otorongo-appkit"),
    .product(name: "CoreGraphics", package: "otorongo-coregraphics"),
    .product(name: "OtoTextKit", package: "otorongo-text"),
])]
```

`Packages/otorongo-samples` is the model. Its manifest also shows the one Mac-specific line of a two-SDK
application: on macOS the dependency is `samples/otorongo-actions`, a package whose `@Responder` expands to nothing.

### 3.3 Outside the repository (the SDK)

The `otorongo-devel` package installs a software development kit under `PREFIX/lib/otorongo/sdk`, built by
`tools/build-sdk.sh` and staged by `tools/stage-sdk.sh`:

| Path | Content |
|---|---|
| `Modules/*.swiftinterface` | The kits' Swift modules as textual interfaces. Any Swift 6 compiler compiles them on first use. |
| `lib/libAppKit.a` | AppKit and every kit below it, with the objects of their C targets, from the same build as the interfaces. |
| `include/` | One `module.modulemap` and the headers of the C modules the kits import. |
| `plugins/AppKitMacros` | The `@Responder` macro, loaded with `-load-plugin-executable`. |
| `PREFIX/bin/otorongo-bundle` | The bundling tool. |
| `PREFIX/share/doc/otorongo-devel/SDK.md` | The compile and link command line. |

A client compiles with `swiftc -I $SDK/Modules -I $SDK/include -load-plugin-executable
$SDK/plugins/AppKitMacros#AppKitMacros … -L $SDK/lib -lAppKit` plus the `pkg-config` flags of cairo, freetype2,
harfbuzz, fontconfig, libjpeg, xkbcommon and wayland-client. `tools/smoke/sdk-client.sh` checks exactly this: it
compiles a program that imports AppKit and declares a `@Responder` class against a staged SDK that holds no
`.swiftmodule`, links it and runs it.

### 3.4 The bundle

`swift build`, then `otorongo-bundle` assembles `MyApp.app` (`Contents/Info.plist`, `PkgInfo`, the executable under
a per-platform directory, `Resources/` with the package's resource bundles). See `otorongo-bundle(1)` in
`docs/man/` and [../dev/packaging.md](../dev/packaging.md).

## 4. Testing

The rules for all tests (swift-testing, under a second each, green on Linux and FreeBSD) are in
[../dev/engineering.md](../dev/engineering.md). What is particular to the kits:

### 4.1 Unit tests

Every kit has unit tests beside it that need no window and no compositor. CoreGraphics is tested on small bitmaps
whose pixels are known analytically. The text libraries are tested with a font vendored in the test target (DejaVu
Sans), because installed fonts differ between hosts.

A test target for a kit with an Apple module name passes `-Xfrontend -disable-cross-import-overlays`. swift-testing
declares cross-import overlays such as `_Testing_CoreGraphics` that exist only on Apple platforms, and without the
flag a file that imports both `Testing` and `CoreGraphics` does not compile.

### 4.2 Golden images

Every part of the theme, in every state it has, is rendered offscreen through `CoreGraphics` and compared with a
frozen image, within one level per channel, on both systems. A golden is frozen only after the part has passed its
check against the Mac OS X 10.2 reference ([appearance.md §5](appearance.md)); a golden guards against regressions
and is never the reference.

### 4.3 The two-SDK test

A folder of small Jaguar-era applications (`Packages/otorongo-samples`: CurrencyConverter, Tally, Scribble,
TextTools) builds from the same source files against Otorongo's AppKit and, on a Mac, against Apple's. They use
only public AppKit in the modern SDK's spelling. The only differences allowed are the action shim of §3.1 and what
`samples/TWO-SDK.md` lists as gaps. That file is the checklist: what each sample must show and do on both systems,
and what is excluded (window placement, the fonts, the default button's pulse).

The Otorongo half runs in continuous integration: `Packages/otorongo-integration` runs the built samples under a
headless WindowServer with virtual input. The Mac half is run by a person with a Mac. `samples/action-probe` is a
small program that proves the action shim alone on Apple's toolchain.

### 4.4 Tests that need a compositor

Tests that need both AppKit and the WindowServer live in the test-only package `otorongo-integration`, which starts
the WindowServer as a process. Neither kit depends on the other for its tests.

## 5. Risks

| Risk | What contains it |
|---|---|
| Mach-O programs subclass AppKit's classes, which a Swift class survives only under four rules (§8) | AppKit is designed in Objective-C ([Objective-C](../designs/objective-c.md)). The engines stay below the API line (§6 rule 4), so they can stay in Swift behind C. |
| The FreeBSD toolchain lags upstream Swift | One Swift version is pinned; fixes go upstream. |
| Foundation's gaps on FreeBSD | Small own modules under names Foundation does not use (`OtoUndo`), and workarounds below the API (`OtoAttributes`). |
| The text engine's scope (complex scripts, input methods) | Bidirectional text is built in-tree; input goes through `text-input-v3`; what is missing is listed in [text.md §11](text.md). |
| AppKit is very large | The Jaguar base, and building in the order Otorongo's own applications need. |

## 6. The API shape rule: class-based and selector-shaped

The kits serve Swift applications on FreeBSD today. Mach-O programs later call the same classes through the
Objective-C runtime by Apple's class names and selectors, from an AppKit written in Objective-C for which this
source is the description ([Objective-C §6](../designs/objective-c.md)). So every public API is written so that
its names, selectors and class tree carry over without changing.

1. **Public classes descend from Foundation's `NSObject`** and use Apple's names and the modern SDK's spellings.
2. **Target-action, delegates, the responder chain and validation work by named `Selector`.** Natively a selector
   resolves through the per-class action table of §2.8; under interoperation it is the real `SEL`.
3. **Public API avoids what `@objc` cannot express:** public generics on classes, behaviour that exists only in a
   protocol extension, and Swift-only value types where Apple has a class. Internal code is free to use them.
4. **Engines live below the API line** and assume neither class model: layout, drawing, text, event routing and the
   Wayland client are plain Swift under the classes.
5. **Each public class carries its Objective-C attributes behind one condition:**

   ```swift
   #if OTO_OBJC
   @objc(NSWindow) @objcMembers
   #endif
   @MainActor
   open class NSWindow: NSResponder { … }
   ```

   That is the only `#if` a class needs. The explicit name keeps the runtime name from being mangled. Nothing is
   built with `OTO_OBJC` set today.
6. **Actions** are declared with `@IBAction` and referred to with `Selector("name:")`, never `#selector`.
7. **Enumerations and option sets that cross an `@objcMembers` class are declared in C headers** (the `CAppKit`
   target, with macros in the form Swift's importer turns into an enum or an `OptionSet`). `@objcMembers` silently
   drops any member whose type is a Swift option set. The values are the ones Apple documents; Swift code gives each
   the modern SDK's nested name (`NSWindow.StyleMask`).
8. **CoreGraphics is the exception to rule 7.** Apple's CoreGraphics is a C API of opaque references with no
   `@objcMembers` class to drop anything, so its enumerations and option sets (`CGBlendMode`, `CGLineCap`,
   `CGBitmapInfo`, `CGGradientDrawingOptions`) are Swift types that carry Apple's raw values exactly. A C face
   declares headers with the same values and converts by raw value.
9. **Where Swift's name for a member differs from Cocoa's selector**, the member carries an explicit `@objc(…)` under
   the same condition. `var isHidden` would export `setIsHidden:`; Cocoa's setter is `setHidden:`.

The cost is that some Swift idioms are not available in public API. The gain is the two-SDK test and the
Objective-C face.

## 7. Library evolution and ABI stability

The kits are libraries with more than one consumer (Otorongo's shell and applications, third-party applications,
and other systems that build on the kits), so their binary interface must be able to change privately without
rebuilding clients.

- **Kits are built with library evolution** (`-enable-library-evolution`) and described by `.swiftinterface` files.
  In the kits' own manifests `CoreGraphics`, `OtoRuntime` and `AppKit` ask for it; the SDK build (§3.3) asks for it
  of every target.
- **A kit's private C modules are imported with `internal import`** (`CCairo`, `CGBackend`, `CGJPEG`, `COtoText`),
  which keeps them out of the interface. No third-party type appears in any public signature.
- **Hot paths stay inside one kit,** because a resilient type costs a little across a kit boundary. Types whose
  layout is fixed by definition are `@frozen`: `CGAffineTransform`, `CGVector`, and the closed enumerations other
  modules switch over.
- **Foundation is not built with library evolution.** `CoreGraphics`' binary compatibility therefore rests on
  Foundation's geometry types (`CGFloat`, `CGPoint`, `CGSize`, `CGRect`) keeping their layout. They are frozen by
  nature, as on Apple platforms, so this is accepted; the compiler's warning about it is expected.
- **A module must not be named like a class it declares:** a `.swiftinterface` cannot spell the type. This is why
  the attribute-value module is `OtoAttributes` and its class `OtoAttributeValue`.
- **Versions follow semantic versioning.** A kit's major version changes only for a source-breaking or
  ABI-breaking change.
- **All packages share one repository** under `Packages/` with path dependencies. A kit may move out, with URL
  dependencies, when its API has settled.

`tools/check-library-evolution.sh` checks the property itself, on the system it is run on. It builds `CoreGraphics`
as a shared library with only a `.swiftinterface`, builds a client against the interface alone and runs it, then
rebuilds only the library with a different private stored layout for `CGContext` (`-D OTO_LAYOUT_PROBE`) and runs
the old client binary again. It is a script, not a unit test, because its compiles take seconds. Swift 6.4 needs an
explicit `-swift-version` to emit an interface.

## 8. The Objective-C interoperation seam

Not built. Recompiling this Swift source with Objective-C interoperation is **not the design**: AppKit and
Foundation are designed as Objective-C source ([Objective-C](../designs/objective-c.md)). This section keeps what
is known about the recompiled route, because §6 rule 5 and the `#if OTO_OBJC` conditions in the source belong to
it, and it remains possible.

It would recompile the same Swift source for an Apple target triple with interoperation on (`-D OTO_OBJC`), so
that the public classes become Apple-ABI Objective-C classes named `NSWindow`, `NSView`, `NSButton`, with Cocoa's
selectors.

What is established, by building only (a three-class slice, for `x86_64-apple-macosx` and `arm64-apple-macosx`,
with open-source parts and clean-room headers; the probe is `spikes/objc-interop`):

- The slice builds into a Mach-O dynamic library with no undefined symbols. It exports the classes and their
  metaclasses under their plain names, and its selectors are exactly AppKit's
  (`initWithContentRect:styleMask:backing:defer:`, `addSubview:`, `setTarget:`, `performClick:`).
- An Objective-C caller written Cocoa-style compiles and links against it; its class imports bind to the library
  and `NSObject` and the runtime calls bind to `libobjc`.
- A C-ABI facade made with `@_cdecl` over the same engines also builds.
- Conditional attributes (`#if OTO_OBJC` around `@objc`) compile on both sides. `@IBAction` compiles without
  interoperation and implies `@objc` with it.

Why it is not the design. A Mach-O program subclasses these classes, and a Swift class can be subclassed from
Objective-C only while the framework keeps four rules:

1. every member that a program may override is `dynamic`, and so is an internal method that one of the framework's
   own classes overrides;
2. every other member of such a class is `final` or private;
3. no stored field has a type whose size another library decides, such as Foundation's `URL`;
4. no class member or initializer is reached through `type(of:)`.

A class that breaks one builds, and the program that subclasses it crashes. This source keeps none of the first
three: no member is `dynamic`, and public classes store `String` and `URL` fields.

What the route requires of the system that hosts it:

| Requirement | Why |
|---|---|
| A `libobjc` with `objc_msgSend`, `objc_msgSendSuper2`, `objc_alloc`, `objc_allocWithZone`, `objc_opt_self`, retain, release and autorelease entry points, `objc_storeStrong`, `sel_registerName`, `_objc_empty_cache`, and the root class `NSObject` | These are the slice's and its caller's imports. `NSObject` belongs to `libobjc`, not Foundation. |
| The runtime accepts Swift-emitted classes | `class_ro_t` with the Swift flag, image-info flags for Swift 5 or later, and Swift classes that are not `@objc` but appear in the class list as subclasses of `SwiftObject`. |
| The Swift runtime for the Apple triple (`libswiftCore`, `libswift_Concurrency`) | Every `@MainActor` method's Objective-C thunk checks its executor, so the host needs the concurrency runtime and a main executor tied to the AppKit run loop. |
| An Objective-C Foundation with `NSString` bridging | A `String` member is exported only when `String` bridges to `NSString`. Without it `var title: String` produces storage and no `title`/`setTitle:`. Every `String`, `URL` and `Data` in the public API depends on this. |
| `CGFloat` as a struct from a CoreGraphics overlay, and `CGRect` from a C header | Geometry must be Objective-C-representable and still source-compatible with Swift code written for a Mac. |
| One pinned Swift version for both sides | The compiler must match the macOS standard library's binary modules exactly. |

The C face for CoreGraphics (`CF_ENUM`/`CF_OPTIONS` headers with Apple's raw values, converting at the boundary,
§6 rule 8) is needed by the design as well, and is described with it
([Objective-C §7](../designs/objective-c.md)).

## 9. Open items

- `.nib` loading, keyed archiving and printing are not built.
- `CoreText`, `QuartzCore` and a PDF context do not exist.
- A `Package.swift` that finds the installed SDK (§3.3) is not built; SDK clients call `swiftc` directly.
- AppKit's own interface is not verified when it is emitted (`-no-verify-emitted-module-interface`), because the
  verifier cannot see the C modules. The SDK smoke test (§3.3) is the check that the interfaces compile.
- The library-evolution check (§7) covers `CoreGraphics` only. No check replays an old client against a changed
  `AppKit`.
- AppKit and Foundation in Objective-C are designed and not built; their open items are in
  [Objective-C §10](../designs/objective-c.md).
- An application's own class used as an attribute value in an `NSAttributedString` crashes
  ([text.md §7](text.md)).
