<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Coming from Cocoa

Status: reference

For a developer who knows AppKit on the Mac. Otorongo's AppKit is Cocoa's public API as the modern Swift SDK
spells it, written clean-room for FreeBSD and Wayland. This guide says what differs in the source you write, how
to build and run an application, what is not there, and how the same source builds on a Mac.

The full description of the kit is [AppKit](../frameworks/appkit.md) and the documents it lists. What the public
API declares, class by class, is the generated [API coverage](../frameworks/api-coverage.md). Manual pages are in
[`man/`](../man/).

## 1. The short version

- **Same names, same spellings.** `NSWindow(contentRect:styleMask:backing:defer:)`, `NSButton`, `NSTableView`,
  `NSDocument`, `NSWorkspace`, `UndoManager`. Delegate methods and notifications are named as the modern SDK
  names them.
- **No Objective-C runtime.** Swift on FreeBSD has no `@objc` and no `#selector`. A selector is a *name*, and a
  class's actions are a *table* that the `@Responder` macro writes. Most differences follow from that.
- **No nibs.** Build windows and menus in code.
- **A bundle is `Foo.app/Contents/FreeBSD/Foo`**, not `Contents/MacOS/Foo`.
- **Preferences are property lists** in `~/.config`, through Foundation's own `UserDefaults`.
- **Not everything is built.** See §13.

The toolchain is Swift from FreeBSD's `swift6` package; amd64 and aarch64 are the targets. Development also works
on Linux ([build and test](../dev/build-and-test.md)).

## 2. Actions, selectors and `@Responder`

On a Mac, `@IBAction` implies `@objc`, and the Objective-C runtime finds `convert:` by name. Here three things
stand in for the runtime:

1. `Selector` is a value type holding a name (`Hashable`, `Sendable`, expressible by a string literal). AppKit
   re-exports it, so `import AppKit` is enough.
2. A class with actions carries **`@Responder`**. The macro reads the class's `@IBAction` methods and writes a
   table from selector to method.
3. The responder chain, a control's target and action, menu items and key equivalents look actions up in that
   table.

The controller of the Currency Converter sample
(`Packages/otorongo-samples/Sources/CurrencyConverter/Converter.swift`):

```swift
import AppKit
#if canImport(OtorongoActions)
import OtorongoActions          // on a Mac only: see §14
#endif

@Responder
final class Converter: NSObject {
    var rateField: NSTextField!
    var dollarsField: NSTextField!
    var amountField: NSTextField!

    @IBAction func convert(_ sender: Any?) {
        let amount = dollarsField.doubleValue * rateField.doubleValue
        amountField.stringValue = "\(amount)"
    }
}
```

and where it is wired:

```swift
convert.target = converter
convert.action = Selector("convert:")      // never #selector
```

The rules:

- **Spell the selector as Swift spells it for Objective-C.** `func f(_ sender: Any?)` is `"f:"`;
  `func f(sender: Any?)` is `"fWithSender:"`. Then one `Selector("…")` is right on both platforms.
- **An action takes exactly one parameter, its sender.** The macro rejects any other count with a compile error.
  The type may be `Any?`, `Any`, or a class (`NSMenuItem`, `NSButton`); a sender of another type is cast, with
  `as?` for an optional type and `as!` otherwise.
- **`@Responder` goes on every class that declares `@IBAction`s.** A subclass without it inherits its parent's
  table, but its own new actions are not registered. A plain `NSObject` subclass works.
- **Actions in an `extension` are not registered.** The macro reads only the class body.
- **An action sent to a nil target** walks the responder chain: the key window's first responder and the views
  above it, the window, its delegate, a window controller's document, the same for the main window, the
  application, its delegate, and the document controller. It returns `false` if nothing has the action.
- **An explicit target that lacks the action traps** with "unrecognized selector … sent to …", as Cocoa raises.
- **`responds(to:)` answers only for actions.** There is no `perform(_:with:)`, no
  `perform(_:with:afterDelay:)` and no `NSSelectorFromString`. A method that is not an `@IBAction` cannot be
  reached by selector.
- **Menu validation needs the protocol declared.** Conform to `NSMenuItemValidation` and implement
  `validateMenuItem(_:)`; an undeclared method is never called. Apple's SDK has the same protocol, so this is
  the same source.
- **Delegate methods have defaults.** Each delegate protocol declares every method and gives it a default in an
  extension. You implement what you need and never write `optional`. A method the protocol does not declare
  compiles and is never called, so check a delegate method you rely on against the API coverage.

Foundation's `NotificationCenter` and `Timer` have no selector forms here. Use
`addObserver(forName:object:queue:using:)` and `Timer.scheduledTimer(withTimeInterval:repeats:block:)`. Do not
use `Timer(timeInterval:repeats:block:)`: on this Foundation it fires at once.

There is no key-value coding, key-value observing or bindings, and no `NSObjectController` family.

## 3. The application skeleton

The sample's `main.swift`:

```swift
import AppKit

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
```

`NSApplicationMain(_:_:)` exists and calls `run()`; it loads no nib. `@main` on the delegate is not supported.
`NSApp` is a global, as on a Mac. The delegate builds what a nib would hold in
`applicationDidFinishLaunching(_:)`: the windows, the views and `NSApp.mainMenu`. Mark the delegate and helpers
`@MainActor`; AppKit's classes are main-actor isolated.

**Menus.** Build an `NSMenu` tree and assign `NSApp.mainMenu`. The desktop's menu bar shows it; under a
compositor with no menu bar the application draws a strip in each window, and key equivalents work either way.
Edit menu items with no target (`Selector("copy:")`) travel up the responder chain to the field being edited, as
on a Mac. A menu key equivalent needs Command.

**No nibs.** There is no `NSNib`, no nib loading and no `ibtool`. `@IBAction` works; outlets are ordinary
properties that you set in code. Autoresizing masks (springs and struts) are there; Auto Layout is not.

**Windows.** The title bar, the traffic lights and the controls are drawn by the application from the Aqua
theme, so they look the same under any compositor. **A window's position is a hint**: a Wayland client can
neither read nor set where its window is, and `center()` is a request. A window has no `minSize`, `maxSize` or
`level`.

## 4. Bundles

An application is a directory `Foo.app`:

```
Foo.app/Contents/
    Info.plist
    PkgInfo
    FreeBSD/Foo            the executable (Linux/Foo on a Linux development host)
    Resources/             icons, SwiftPM resource bundles, anything you add
```

The platform directory is the one difference from a Mac bundle, and it is deliberate: this Foundation finds
`Bundle.main`'s identifier and resources only when the executable is in `Contents/<platform>`; from
`Contents/MacOS` both are nil. Launch Services starts `Contents/FreeBSD/<CFBundleExecutable>` (or `Linux`) and
falls back to `Contents/MacOS/<name>`, which suits a script.

`Info.plist` has the keys you know. Launch Services reads `CFBundleExecutable`, `CFBundleIdentifier`,
`CFBundleName`, `CFBundleDisplayName`, `CFBundleIconFile`, `LSUIElement` (no Dock tile), `CFBundleDocumentTypes`
(`CFBundleTypeExtensions`, `CFBundleTypeMIMETypes`) and `NSServices`. `otorongo-bundle` also writes
`CFBundlePackageType`, `NSPrincipalClass`, the versions, and `OTOArchitectures` (`amd64` or `aarch64`, an
Otorongo key).

Your resources are `Bundle.main`'s. No tool makes or loads a `.framework` bundle; let SwiftPM link what you use.
The bundle format as a whole is in [packaging](../dev/packaging.md).

## 5. Building and running

```sh
# 1. The SDK is a SwiftPM path dependency. Your package says
#       .package(path: "/path/to/Otorongo/Packages/otorongo-appkit")
#    and a target depends on  .product(name: "OtoAppKit", package: "otorongo-appkit").
swift build -c release --product CurrencyConverter

# 2. Make the bundle.
otorongo-bundle --build-dir .build/release --product CurrencyConverter \
                --identifier org.example.CurrencyConverter
#    -> ./CurrencyConverter.app (Contents/FreeBSD/ on FreeBSD, Contents/Linux/ on Linux)

# 3. Run it, inside a session.
open ./CurrencyConverter.app
```

[`otorongo-bundle(1)`](../man/otorongo-bundle.1) documents the flags (`--document-type`, `--service` and
`--icon-file` among them), and [`open(1)`](../man/open.1) the launcher. Start an application inside a session:
a bare executable started where no compositor answers draws into memory and shows nothing.

The samples are in `Packages/otorongo-samples`: `CurrencyConverter`, `Tally`, `Scribble` and `TextTools`.

A bundle made this way carries a copy of the theme's resource bundle; `--link-resources-into` lets a set of
bundles share one copy.

**Where applications live.** Launch Services searches `~/Applications`, `/usr/local/Applications`,
`/Applications` and `/System/Applications`, unless `OTO_APPLICATION_DIRS` says otherwise, and looks again
whenever it is asked to launch. An application you have just built into `~/Applications` is found at once.

## 6. Preferences

`UserDefaults` is Foundation's and writes one property list for each domain:
`~/.config/<domain>.plist`. It sees an outside edit after `synchronize()`.

[`defaults(1)`](../man/defaults.1) reads and writes these files: `defaults read org.example.app`,
`defaults write org.example.app size -int 12`, `delete`, `read-type`, `domains`, `export` and `import`. It has
no global domain (`-g`), no `-currentHost`, no `find` and no `rename`.

A suite's file is `<suite>.plist` (`UserDefaults(suiteName: "your.identifier")`). `UserDefaults.standard` of a
bare program writes `<executable name>.plist`; what it writes for a program in a `.app` is unverified, so use a
suite where you need to know the domain.

## 7. Notifications

- **In the process**: Foundation's `NotificationCenter`, block form only. AppKit posts the application, window
  and text notifications under Apple's names; the undo manager's are `Notification.Name.NSUndoManagerDidUndoChange`
  and the like.
- **Between programs**: `DistributedNotificationCenter` has Apple's name and shape, but Foundation here has
  none, so **AppKit declares it**: a tool that imports only Foundation cannot see it. The object is a `String`.
  Observers hear their own program's posts too. Use `post(name:object:userInfo:)`; **`post(_:)` with a ready
  `Notification` stays in the process**, and so does any call through a reference typed `NotificationCenter`.
  Delivery is on the main-actor thread, at its next turn.
- **Workspace**: `NSWorkspace.shared.notificationCenter` posts launch, terminate, activate, deactivate, hide
  and unhide. Will-launch is never posted, and an application's launch is posted once it has a window or menus.

Details: [Data between programs](../frameworks/appkit-exchange.md) §6, §7.

## 8. Services

The Services menu works as in Jaguar. A provider declares `NSServices` in its `Info.plist` (`NSMenuItem`,
`NSMessage`, `NSSendTypes`, `NSReturnTypes`, `NSUserData`); the application sets `NSApp.servicesMenu`; a
responder that can supply or take a selection implements `NSServicesMenuRequestor`
(`writeSelection(to:types:)`, `readSelection(from:)`) and `validRequestor(forSendType:returnType:)`.

**The provider's side is a real source difference.** On a Mac the runtime finds a method named by `NSMessage`
on `NSApp.servicesProvider`. Here the provider conforms to

```swift
public protocol NSServicesProviding: AnyObject {
    func performService(_ message: String, pasteboard: NSPasteboard, userData: String) throws
}
```

and is given the `NSMessage` as a string. Leave the result on `pasteboard`; throw to say why it cannot be done.
Source that provides services needs a Mac-side `#if` for the other shape.

## 9. Pasteboard, drag and drop

`NSPasteboard` has Apple's shape. The general pasteboard is shared with every program of the session, and a copy
outlives the application that made it. Named pasteboards stay inside the process. Types are uniform type
identifiers.

Drag and drop is the modern shape: a view registers with `registerForDraggedTypes(_:)` and overrides the
`NSDraggingDestination` methods; a source calls `beginDraggingSession(with:event:source:)` with
`NSDraggingItem`s. Drags cross between applications. What to know:

- `NSWindow` is not a destination itself; its delegate or subclass conforms to `NSDraggingDestination`.
- Read another application's data before `performDragOperation(_:)` returns.
- The source is not sent `movedTo`, and `endedAt` reports where the drag began.
- Not there: file promises, spring loading, dragging formations, enumerating a session's items, a drag image of
  more than the first item, modifiers changing the operation.

Details: [Data between programs](../frameworks/appkit-exchange.md) §1, §2.

## 10. Undo

`UndoManager` is Otorongo's (Foundation here has none); `import AppKit` gives it, and its name and shape are
Apple's: `registerUndo(withTarget:handler:)`, `beginUndoGrouping()`, `undo()`, `setActionName(_:)`, `canUndo`,
`groupsByEvent`. Not built: `prepare(withInvocationTarget:)` and the selector form
`registerUndo(withTarget:selector:object:)`. Misuse that Apple answers with an exception traps.

Each window has an undo manager and each `NSDocument` its own, which its windows use. Edit ▸ Undo and Redo
(`undo:`, `redo:`) reach the key window, which answers for its undo manager unless a text field or view answers
first. A text view registers undo only with `allowsUndo` set, as on a Mac.

## 11. Documents

`NSDocument`, `NSWindowController` and `NSDocumentController` are built. Subclass `NSDocument`, override
`read(from:ofType:)`, `data(ofType:)` and `makeWindowControllers()`, and either call `updateChangeCount(_:)` or
register undo with the document's undo manager. Sheets ask where to save, and whether to save before closing.
The close button does not show a dot for an edited document.

**Document types are registered in code**, because the document controller does not read the `Info.plist`:

```swift
NSDocumentController.shared.registerDocumentType("public.rtf", extensions: ["rtf"]) { MyDocument() }
```

That is Otorongo's own method; a source that builds on both systems needs a Mac-side `#if` here. The
`Info.plist`'s `CFBundleDocumentTypes` is what Launch Services reads, so that the Finder and `open` can send a
file to your application. The two lists describe the same types; keep them in step.

Not built: autosave and versions, printing, file wrappers, recent documents.

## 12. Text and fonts

`NSTextView`, `NSTextStorage`, `NSLayoutManager`, `NSTextContainer` and rulers are built, with bidirectional
layout and RTF reading and writing ([The text classes](../frameworks/appkit-text.md)).

- The system font is a free font in the place of Lucida Grande, and another for Monaco. Widths differ slightly
  from a Mac's, so do not compare pixels with one.
- There is no public string drawing: `NSString.draw(at:withAttributes:)` and `size(withAttributes:)` do not
  exist. Put text on screen with a text field or a text view.
- Only plain text goes on the pasteboard from a text view or field.
- **An attribute value of your own class can crash.** Foundation's `NSAttributedString` here fails if two runs
  hold different instances of an attribute value whose class it does not know. AppKit's own values (`NSFont`,
  `NSColor`, `NSParagraphStyle`) are arranged to be safe. Use those, strings and numbers.
- `NSTextStorage.mutableString` traps; edit through the storage's own methods.

## 13. What is not there

The "Absences" section of the [API coverage](../frameworks/api-coverage.md) is the authority for names, and
[AppKit](../frameworks/appkit.md) §8 has the longer list with reasons. In summary:

| Not there | Notes |
|---|---|
| Nib loading, `NSNib`, storyboards | Build in code |
| Auto Layout, `NSStackView`, `NSViewController`, `NSTrackingArea`, tool tips | Autoresizing masks only |
| `NSMatrix`, `NSForm`, `NSComboBox` | Radio buttons that share a superview and an action form a group |
| `NSBitmapImageRep`, `NSImage(named:)` | `NSImage` from data or a file, `NSImageView` and `CGImage` are there |
| Printing, `NSPrintPanel`, PDF output | |
| `NSStatusBar` and `NSStatusItem` | The menu bar's extras are the shell's, not an application API |
| Key-value coding and observing, bindings, controllers | |
| `perform(_:with:)`, `NSSelectorFromString`, method swizzling, `@objc dynamic` | Actions and `NSServicesProviding` only |
| Layer-backed views and `CALayer`, Core Image | A view draws into its window's bitmap |
| `.framework` loading, `ibtool`, AppleScript, Core Data, Core Text | |
| A second text container in a layout manager | Only the first is laid out |
| Editing in a table cell, rows of different heights | [Controls and containers](../frameworks/appkit-controls.md) §4.6 |
| The spinning progress indicator, a pulsing default button | |
| Accessibility, sound, `NSBeep` | |
| `NSWorkspace.open` of URLs that are not files | Files only |

CoreGraphics is Quartz 2D: contexts, paths, colours, images, gradients, shadows and blend modes. It has no
`CGShading`, no PDF context and no `CGLayer` ([CoreGraphics](../frameworks/coregraphics.md)). Where a kit accepts
something it cannot honour, it says so once on standard error ("`unsupported: …; … instead (first use only)`")
and does not fail silently.

## 14. The same source on a Mac

An application written to this API is meant to build unmodified with Apple's toolchain. The one difference
allowed is a documented shim for actions; `samples/TWO-SDK.md` in the repository lists all of it:

- action methods are `@IBAction`;
- selectors are `Selector("convert:")`, never `#selector`. A Mac build warns "use '#selector' instead"; that is
  expected;
- a class with actions carries `@Responder`. On Otorongo AppKit provides it; on a Mac it comes from
  `samples/otorongo-actions`, a package whose macro expands to nothing, because the runtime dispatches. Each
  source file that uses it has `#if canImport(OtorongoActions)` / `import OtorongoActions` / `#endif`;
- the manifest chooses the dependency:

```swift
#if os(macOS)
let dependencies: [Package.Dependency] = [.package(path: "…/samples/otorongo-actions")]
let appKit: [Target.Dependency] = [.product(name: "OtorongoActions", package: "otorongo-actions")]
#else
let dependencies: [Package.Dependency] = [.package(path: "…/otorongo-appkit")]
let appKit: [Target.Dependency] = [.product(name: "OtoAppKit", package: "otorongo-appkit")]
#endif
```

Other things a Swift 6 source wants in order to build on both:

- mark delegates and helpers `@MainActor`; Apple's toolchain does not infer it from the delegate conformance as
  Otorongo's protocols do;
- `String(format:)` is an unsafe call under strict memory safety, so the sample formats numbers by hand;
- Apple declares `nextKeyView` `unowned(unsafe)`, so the Mac build needs `unsafe` in front of the assignment;
- a test target named for an Apple module (`CoreGraphics`, `AppKit`) passes
  `-Xfrontend -disable-cross-import-overlays` off Apple platforms;
- `samples/make-mac-app.sh` wraps the Mac build in an `.app`, because macOS gives an unbundled executable no
  menu bar.

Where the shim does not reach, you need `#if canImport(ObjectiveC)`: the services provider (§8) and
document-type registration (§11). Anything the API coverage lacks does not compile here, by design.

The Currency Converter sample builds and runs on a Mac from this one source. That shows the method, not that
your application will: check what you use against the API coverage.

## 15. Where to look next

- [API coverage](../frameworks/api-coverage.md): what exists, class by class, and what is absent.
- [AppKit](../frameworks/appkit.md) and the [frameworks overview](../frameworks/overview.md): how the kits fit.
- [Packaging](../dev/packaging.md): the bundle layout and installing.
- [`otorongo-bundle(1)`](../man/otorongo-bundle.1), [`open(1)`](../man/open.1),
  [`defaults(1)`](../man/defaults.1), [`otorongo-session(8)`](../man/otorongo-session.8).
- [User guide](user-guide.md): the desktop your application runs in.
