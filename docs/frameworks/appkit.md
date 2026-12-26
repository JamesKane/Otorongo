<!-- SPDX-License-Identifier: BSD-2-Clause -->

# AppKit

Status: partly built

Otorongo's AppKit is the Cocoa application kit of Mac OS X 10.2, in the spellings of the modern Swift SDK, written
for FreeBSD and Wayland. It is the package `Packages/otorongo-appkit`. This document is the entry to its
description: the package, the application object and its event loop, the Wayland client under it, responders and
actions, menus and events. The other parts are in the documents listed in §2.

What the public API declares, type by type, is in the generated [API coverage](api-coverage.md). A guide for a
Mac developer is [Coming from Cocoa](../guide/coming-from-cocoa.md).

## 1. The package

### 1.1 Targets

`otorongo-appkit` builds one shared library, `OtoAppKit`, from three Swift targets, so that one copy of each is
loaded in a process.

| Target | What it is |
|---|---|
| `AppKit` | The kit. `import AppKit` also gives Foundation, `CoreGraphics`, `OtoRuntime`, `OtoUndo` (`UndoManager`) and the C enums of `CAppKit` |
| `OtoRuntime` | `Selector`, action tables and the `@Responder` macro's run-time half ([frameworks overview](overview.md)) |
| `AppKitMacros` | The `@Responder` macro (build time; its only outside dependency is swift-syntax) |
| `CAppKit` | AppKit's enums and option sets as C declarations (`CAppKit.h`, `CAppKitDrawing.h`, `CAppKitText.h`), with the values Apple documents; the SDK's nested names (`NSWindow.StyleMask`, `NSEvent.EventType`) are type aliases |
| `WaylandClient` | The connection to the compositor (§4). It knows nothing of AppKit |
| `CWaylandProtocols` | Client code generated from `Protocols/` by `tools/gen-protocols.sh`, and the shared-memory helper |
| `CWaylandClient`, `CXkb` | `libwayland-client` and `xkbcommon`, found by pkg-config |
| `wc-runloop-probe` | A test program: one run loop serving Wayland, a socket and a timer |

The package depends on `otorongo-platform`, `otorongo-ipc`, `otorongo-coregraphics`, `otorongo-text` and
`otorongo-appearance`, and on nothing above it: a kit never depends on the WindowServer, the services or the shell.
Tests that need an application under a real WindowServer live in `Packages/otorongo-integration`.

### 1.2 Rules of the API

- **The boundary is Jaguar's class list; the spellings are today's.** A class or member later than 10.2 is there
  where an Otorongo application needs it, and is marked with the macOS version that brought it. The look stops at
  Aqua; features do not stop at 10.2.
- **The shape comes from Apple's public documentation only.** No Apple header or source, no GNUstep, no other
  AppKit is consulted. A value or behaviour the documentation does not give is marked **unverified** in the header
  comment of its source file, and the API coverage quotes those notes.
- **What is absent is absent, not stubbed.** Using a missing class is a compile error. A member that is declared
  and stored but not acted on is listed as such in this document set and in its file's header.
- **Every public class is ready for an Objective-C face**: it carries `@objc(Name) @objcMembers` under
  `#if OTO_OBJC`. Nothing builds with `OTO_OBJC` set.
- **There is no Objective-C runtime.** A selector is a name and a class's actions are a table (§6.2; [frameworks overview](overview.md) §2.8). There is no
  key-value coding, key-value observing or bindings, no `perform(_:with:)`, and no nib loading.
- **Delegates are protocols with default implementations.** Every delegate method is declared in the protocol and
  given a default in an extension; an application implements what it needs. The protocols are `@MainActor` and
  refine `AnyObject`, not `NSObjectProtocol`. A method an application writes that the protocol does not declare
  compiles and is never called. A subclass cannot add a delegate method that its conforming superclass left to the
  default.
- **AppKit's classes are main-actor isolated**, including some that Apple's pages show without isolation
  (`NSMenu`, `NSMenuItem`, `NSScreen`, `NSGraphicsContext`, `NSCursor`). `NSPasteboard`, `NSWorkspace`,
  `NSRunningApplication`, `NSImage`, `NSBezierPath`, `NSColor`, `NSFont` and `NSEvent` are not isolated.
- **Drawing goes through the theme.** A cell or view asks `Appearance` to draw a named part in a state; it paints
  no control pixels itself ([appearance](appearance.md) §4.1).

## 2. The AppKit documents

| Document | Holds |
|---|---|
| this one | The package, `NSApplication`, the event loop, `WaylandClient`, window backends, responders and actions, menus, events, what is absent |
| [Windows, views and panels](appkit-windows.md) | `NSWindow`, `NSPanel`, sheets, the modal loop, drawers, toolbars, `NSView` and drawing, images, colours, cursors, screens, alerts, Open and Save panels, colour and font panels, documents |
| [Controls and containers](appkit-controls.md) | `NSControl` and `NSCell`, every control class, scroll views, table and outline views, the browser, split views, tab views |
| [The text classes](appkit-text.md) | `NSTextView`, storage, layout manager and container, the field editor, fonts and the font manager, paragraph styles, rulers, RTF, input methods |
| [Data between programs](appkit-exchange.md) | The pasteboard, dragging, Services, `NSWorkspace` and opening files, notifications, user defaults, undo |

## 3. The application object

`NSApplication` (`NSApplication.swift`) is the shared application: `NSApplication.shared`, or the global `NSApp`.
It is made on first use, on the thread that then runs all main-actor code.

### 3.1 Launching

`run()` calls `finishLaunching()` and then turns the event loop until `stop(_:)` or `terminate(_:)`.
`NSApplicationMain(_:_:)` calls `run()`; it loads no nib. `finishLaunching()` does this once, in order:

1. The application takes the user's Appearance colour (Blue or Graphite) from the `AppleAquaColorVariant`
   default, and follows the distributed notification `AppleAquaColorVariantChanged`, whose object is the new
   variant's name; on a change every window is redrawn (`ColorVariantFollower.swift`).
2. `applicationWillFinishLaunching(_:)` and its notification.
3. The application's service is published (§3.7).
4. Files the program was started with are given to the delegate ([Data between programs](appkit-exchange.md) §5).
   With none, `applicationShouldOpenUntitledFile(_:)` is asked and then `applicationOpenUntitledFile(_:)`.
5. `applicationDidFinishLaunching(_:)` and its notification.

There is no `@main` entry on `NSApplicationDelegate` (`static func main()`); a program has a `main.swift` that
sets the delegate and calls `run()`.

### 3.2 The event loop

One run loop serves everything: the window system, the application's service socket, timers and blocks.

- **AppKit runs `RunLoop.current`, not `RunLoop.main`.** In a program's top-level code they are the same. Once
  `dispatchMain()` has run (an `async` main, the swift-testing runner) main-actor code is served on another
  thread, `RunLoop.main` cannot be run from it and its timers never fire.
- **Work is handed to the loop as a zero-delay timer** (`_onNextLoopTurn`): event drains, deferred display, a
  menu command from the bar. A main-queue block is not used, because main-actor code that is itself a main-queue
  block and turns the loop never sees queued main-queue work; a run-loop block is not used, because it does not
  wake a sleeping loop.
- **Sources that fire on other queues hand over.** The Wayland descriptor and the service socket are
  `DispatchSource`s on queues of their own; a source suspends itself, schedules its serving on the main-actor
  thread's loop and resumes afterwards.
- **Waiting differs by system** (`RunLoopWait.swift`). On Linux AppKit waits in Foundation's
  `run(mode:before:)`. On FreeBSD a waiting Foundation run loop polls the kernel with no timeout and uses a whole
  processor, so AppKit waits in `poll(2)` on the window system's descriptor, for at most 10 ms, and gives the run
  loop only non-blocking passes (`limitDate(forMode:)`). Input is read as it arrives; anything else handed to the
  loop is at most 10 ms late.
- **`stop(_:)`** ends the innermost modal loop if one runs, else the main loop after the current event.

Hazards for code that uses the loop:

- `Timer(timeInterval:repeats:block:)` fires at once on this Foundation, ignoring its interval. Use
  `Timer.scheduledTimer(withTimeInterval:repeats:block:)` or `Timer(fire:interval:repeats:block:)`.
- A request made to the compositor outside an event handler is not sent until it is flushed. `WaylandClient`
  flushes each of its own requests, and before each sleep of the loop (§4.4).
- On FreeBSD a pending libdispatch timer (`asyncAfter`, a timer source) keeps a processor busy until it fires.
  Foundation's `Timer` does not.

### 3.3 Events

Window backends make `NSEvent`s and post them with `postEvent(_:atStart:)`. Queued events are dispatched in order
on the next turn of the loop by `sendEvent(_:)`:

1. A drag that AppKit follows itself takes the pointer and the keyboard.
2. Under a modal loop, pointer and key events reach only the modal window and panels that `worksWhenModal`. A
   mouse release is let through, so a press whose action started the loop ends in its own window.
3. A window with a sheet hanging from it gets no pointer presses and no keys.
4. A key press goes first to an open menu. With Command held it is offered to the key window
   (`performKeyEquivalent(with:)`) and then to the main menu. Then it goes to the event's window, or the key
   window.
5. Other events go to their window, which sends them to the view under the pointer or the first responder.

After each event the undo manager of the event's window closes its event group.

`nextEvent(matching:until:inMode:dequeue:)` takes the next queued event that matches, turning the loop until the
date given. There is no `currentEvent`.

`NSEvent` (`NSEvent.swift`) has Cocoa's factory methods and fields. Asking a non-key event for its characters
traps, as Cocoa raises. The events a backend makes:

| Event | Notes |
|---|---|
| Left and right mouse down, up and dragged; mouse moved, entered and exited | In window base coordinates, bottom-left origin. `clickCount` counts presses within 500 ms and 4 points |
| Scroll wheel | `scrollingDeltaX/Y` are points, with Cocoa's sign; `deltaX/Y` are a tenth of them (the factor is unverified); `hasPreciseScrollingDeltas` |
| Key down and up, `flagsChanged` | `characters` and `charactersIgnoringModifiers` as Cocoa has them: Return is `\r`, Backspace `\u{7f}`, back-tab `\u{19}`, arrows and function keys in Cocoa's private-use range. A Control chord's `characters` is the control character. `keyCode` is the Mac virtual key code of the key's position; a key with none reports `0xFFFF`. Command is the logo key (Mod4) |
| Application-defined | Posted by the application; `sendEvent(_:)` ignores it |

Mouse-moved events go to the first responder only when the window's `acceptsMouseMovedEvents` is true. There are
no tracking areas, tracking rectangles or cursor rectangles, no other-mouse events from the backend, and no
`phase`, `momentumPhase` or `isDirectionInvertedFromDevice`. `NSEvent.subtype` is an `Int16`.

### 3.4 Being active

`isActive` says whether the application is in front; it need not have a window. Under Otorongo's WindowServer the
system says so (`otorongo-application-v1`); under another compositor AppKit takes the application to be active
while one of its windows is. The will and did become-active and resign-active notifications and delegate methods
are sent on each change.

`activate()` asks to come forward: through the key window, or a visible window, by `xdg-activation`; with no
window, by `otorongo-application-v1`, which the WindowServer grants only while no application is in front.
Asking does not make it so. `activate(ignoringOtherApps:)` is the same call; the flag cannot be honoured.

There is no `setActivationPolicy(_:)`, `deactivate()`, `requestUserAttention(_:)`, `dockTile` or
`applicationIconImage`. An application stays out of the Dock by `LSUIElement` in its `Info.plist`
([services](../desktop/services.md)).

### 3.5 Hiding

`hide(_:)`, `unhide(_:)`, `unhideWithoutActivation()`, `hideOtherApplications(_:)` and
`unhideAllApplications(_:)` are actions, so menu items reach them. Under the WindowServer the system hides the
application and its windows stay ordered in (`isVisible` is false while hidden); the WindowServer hides others
and shows all only for the application in front. Under a compositor that cannot hide an application, AppKit
orders the visible windows out and brings them back.

When the menu bar or the Dock hides the application, the will-hide and did-hide notifications both arrive after
the fact.

### 3.6 Terminating

`terminate(_:)` asks the delegate's `applicationShouldTerminate(_:)`, posts will-terminate, hands what the
application copied to the pasteboard server, and exits. Any reply but `.terminateNow` cancels:
`.terminateLater` is not supported, and there is no `reply(toApplicationShouldTerminate:)`.

When the last window that is not a panel closes, `applicationShouldTerminateAfterLastWindowClosed(_:)` is asked.
When the compositor closes the connection, the application exits.

### 3.7 The application's service

Every launched application offers one service, named `menus.<bundle identifier or process name>.<pid>`
(`MenuExport.swift`, over `MenuService` of `otorongo-ipc`). It is checked in with `bootstrapd`, or listens in the
runtime directory when there is none ([services](../desktop/services.md) §2, §4.1). It answers:

| Request | What the application does |
|---|---|
| describe, validate, perform, subscribe | The main menu (§7.4) |
| quit | `terminate(nil)` on the next turn of the loop; the request is answered first |
| reopen | A click on the Dock tile: §3.8 |
| open | Files to open ([Data between programs](appkit-exchange.md) §5) |
| service | A Services request ([Data between programs](appkit-exchange.md) §3) |
| Dock menu, its validation and choice | `applicationDockMenu(_:)` (§7.7) |

Each window tells the WindowServer the service's name (`otorongo-menu-v1`), and the application tells it for
itself (`otorongo-application-v1`), so the menu bar knows whom to ask when the application comes forward.

### 3.8 Reopen

When the application is opened again while it runs, it is shown if hidden and asks to come forward. Unless
`applicationShouldHandleReopen(_:hasVisibleWindows:)` answers false: with no window on screen, the window
minimised last is restored; with no window at all, the delegate is asked for an untitled document. Panels and
shell-layer surfaces do not count as windows; a minimised window counts as visible.

### 3.9 The standard About panel

`orderFrontStandardAboutPanel(_:)` shows a panel with the name, version and copyright from the main bundle's
`Info.plist` (`CFBundleName`, `CFBundleShortVersionString`, `CFBundleVersion`, `NSHumanReadableCopyright`), else
the process name. Its layout is composed and unverified against a reference. It shows no application icon.

### 3.10 The Appearance choices

An application follows two choices of the General preferences while it runs
(`ColorVariantFollower.swift`, [appearance](appearance.md) §10):

- the colour variant, Blue or Graphite: the `AppleAquaColorVariant` default at launch, then the distributed
  notification `AppleAquaColorVariantChanged`, whose object is the variant's name;
- the highlight colour: its preference at launch, then `AppleHighlightColorChanged`, whose object is the
  colour's index. `Appearance` keeps an index within its list of colours, so one past the end selects the last.

On either change every window is redrawn. The value travels in the notification, so no program reads the
preferences file again. Without `notifyd` a running application keeps what it launched with.

## 4. The Wayland client

`WaylandClient` is AppKit's connection to the compositor. AppKit is its only user, and the shell programs use its
shell-only parts through AppKit's SPI. It follows the rule "standard protocols first": every Otorongo protocol is
probed and optional, so an AppKit application runs under any xdg-shell compositor.

### 4.1 The connection and its globals

`Display` holds the connection, the registry, the seat, input routing and key repeat. Each global is bound at the
lower of the version offered and a cap from one table (`Display.versionCaps`).

| Global | Version cap | Used for |
|---|---:|---|
| `wl_compositor` | 6 | Surfaces; `preferred_buffer_scale` |
| `wl_shm` | 1 | Buffers |
| `wl_seat` | 5 | Keyboard and pointer |
| `wl_output` | 4 | Scale |
| `wl_data_device_manager` | 3 | The selection and drag and drop |
| `xdg_wm_base` | 6 | Windows and pop-ups |
| `zxdg_decoration_manager_v1` | 1 | Asking for client-side frames |
| `xdg_activation_v1` | 1 | Raising a window of one's own |
| `wp_fractional_scale_manager_v1`, `wp_viewporter` | 1 | Fractional scale |
| `wp_cursor_shape_manager_v1` | 1 | Pointer images by name |
| `zwp_text_input_manager_v3` | 1 | Input methods |
| `ext_idle_notifier_v1` | 1 | `IdleWatch`: told when the seat has had no input for a time |
| `otorongo_menu_manager_v1` | 1 | Where a window's menus are published |
| `otorongo_application_v1` | 2 | Hide, show, active state, activation with no window, the application's menu address |
| `otorongo_window_v1` | 1 | Sheets and drawers kept attached to a parent |
| `otorongo_workspace_v1` | 1 | The list of running applications; bound on first use |
| `zwlr_layer_shell_v1` | 4 | Shell only: `LayerWindow` (menu bar, Dock, desktop) |
| `otorongo_shell_v1` | 4 | Shell only: the front application, the application and window lists |
| `zwlr_foreign_toplevel_manager_v1` | | Shell only: the Dock's window list; bound when asked for |
| `ext_session_lock_manager_v1` | 1 | Shell only: `SessionLock`, the screen lock |

The shell-only globals are offered on the WindowServer's privileged connection alone
([WindowServer](../desktop/windowserver.md) §4.2; Otorongo's own protocols are its §4.4).

### 4.2 Surfaces

- `Window` is an `xdg_toplevel` drawn into double-buffered `wl_shm` buffers, premultiplied BGRA. Drawing is paced
  by frame callbacks: a redraw asked for while a frame is in flight waits for it, and a buffer release retries a
  waiting redraw.
- A window asks `xdg_decoration` for client-side mode and sets its window geometry to its whole surface, so the
  WindowServer draws only the shadow.
- Scale is fractional (`wp_fractional_scale_v1` with `wp_viewporter`, pixels rounded half up) where offered, else
  `preferred_buffer_scale`, else the largest scale of the outputs. Every window and pop-up rescales when it
  changes.
- The configure sequence is a pure value, `ConfigureState`: a configure is applied whole or not at all.
- `Popup` is a grabbing `xdg_popup`, the surface a menu draws in. The grab makes the compositor send
  `popup_done` on a click outside. A grab does not move the keyboard: the display hands keys to the topmost open
  pop-up itself. Children close before parents.
- `LayerWindow`, `LockWindow` and the shell protocol's client (`Shell.swift`, `ForeignToplevels.swift`) serve the
  shell ([shell](../desktop/shell.md)).

### 4.3 Input

- Keys are translated by xkbcommon (`Keyboard.swift`): key codes are evdev plus 8, the keymap is mapped private,
  every `modifiers` event is fed in, and modifiers are read by their XKB names. Key repeat is a schedule AppKit
  runs on its own loop (`RepeatSchedule`).
- Input is routed by the surface the `enter` event names. Modifier flags follow the compositor's own events, so a
  click after Command is released is no Command-click.
- The pointer image is set by name through `cursor_shape`; the WindowServer draws the Aqua pointers.
- `TextInput` is the text-input v3 client ([The text classes](appkit-text.md) §10).
- `Clipboard` and `Drag` are the data device: the selection and drag and drop
  ([Data between programs](appkit-exchange.md) §1, §2).
- `Activation` raises one of the client's own windows with an `xdg-activation` token tied to a real input serial.

### 4.4 The run loop

`Display` can attach itself to the main queue (`attachToMainRunLoop()`) and has `pump(timeoutMs:)` for tests.
AppKit uses neither attach: it serves the connection on the main-actor thread's loop as §3.2 describes, and
`WaylandClient` then flushes each request as it is made. A run-loop observer (`RunLoopObserver.swift`) dispatches
queued events and flushes before each sleep of the loop, because an event read by a nested round trip does not
make the descriptor readable again.

### 4.5 Hazards

- A listener struct lives on the heap for the connection's life, one per type, with the object it serves as the
  listener's data. A listener allocated per object and freed early crashes; one allocated per frame leaks.
- Every slot of a listener for the bound version must be filled, or libwayland aborts on the first event with no
  handler.
- A client never reads a selection or drag it owns through a pipe: the one thread would wait on itself.
- A selection or drag needs the serial of input the client was given. A drag quotes the latest press.
- A Unix socket path is limited to about 104 bytes, so a test's runtime directory must be short.
- `wl_proxy_destroy` sends nothing. The destructor request is the generated function of the interface
  (`xdg_toplevel_destroy`, `wl_surface_destroy`); freeing only the proxy leaves the compositor's object mapped,
  and a closed window goes on taking clicks. A test of closing asks the compositor, not the client.
- A proxy whose data is an unretained object is destroyed when that object closes. A frame callback asked for
  after a commit outlives a closed surface, and its `done` then runs on freed memory: keep the `wl_callback`,
  destroy it in `done`, and destroy a pending one before the surface.
- The address of a C global (`wl_seat_interface`) reaches Swift as a pointer value from a header constant or an
  inline function, never through `withUnsafePointer(to:)`, which gives a stack copy in a release build;
  `wl_registry_bind` keeps the pointer.
- **A protocol's version is raised in two places.** A client binds at the lower of the version offered and its
  cap (§4.1). Raising the server's version without the cap sends the new events to nobody, and nothing fails.
  The caps stay in the one table.

## 5. Window backends

`NSWindow` sits on a seam (`WindowBackend.swift`, SPI): `WindowBackendProvider` makes a `WindowBackend` for each
window and answers for the screens, the pointer image, hiding and activation.

| Backend | What it does |
|---|---|
| `WaylandBackendProvider` | Each window is a `WaylandClient` toplevel, made when the window is ordered front and destroyed when it is ordered out. AppKit draws the whole window, frame included, into a bitmap at the window's scale; the backend copies it into the buffer when a frame is asked for. It is also the `MenuSurfaceProvider`: a menu is an `xdg_popup` |
| `OffscreenBackendProvider` | Draws into a bitmap and lets tests post events. Most of AppKit's tests use it, with no compositor |

`NSApp` chooses on first use: Wayland when a compositor answers, else offscreen. The environment variable
`OTO_APPKIT_BACKEND` forces `wayland` or `offscreen`; a forced Wayland with no compositor exits with a message.
An application may add a second backend (SPI, `_addBackend`): the Finder holds the desktop's surface on the
shell's privileged connection and its windows on the ordinary one.

Limits of the Wayland backend: `NSScreen.screens` has one screen, 1024 × 768 until a configure carries bounds,
then the size the compositor gives; there is no beep (`NSBeep` does not exist, and the backend's beep does
nothing).

## 6. Responders and actions

### 6.1 The responder chain

`NSResponder` (`NSResponder.swift`) has the event methods (`mouseDown(with:)`, `keyDown(with:)`,
`scrollWheel(with:)`, `flagsChanged(with:)` and the rest), `nextResponder`, first-responder acceptance,
`performKeyEquivalent(with:)`, `cancelOperation(_:)`, `tryToPerform(_:with:)`, `undoManager` and
`validRequestor(forSendType:returnType:)`. An event method's default passes the event to the next responder.

An action sent to a nil target is offered, in order, to:

1. the key window's first responder and its next responders (the views up to the content view);
2. the key window, its delegate, and the document of a delegate that is a window controller;
3. the same for the main window, when it is another window;
4. the application, then its delegate;
5. the shared `NSDocumentController`.

### 6.2 Actions

A class's actions are the `@IBAction` methods of a class marked `@Responder`; the table and its rules are in the
[frameworks overview](overview.md) and, for an application's author, in
[Coming from Cocoa](../guide/coming-from-cocoa.md) §2.

- `NSApplication.sendAction(_:to:from:)` with an explicit target sends unchecked: a target without the action
  traps with "unrecognized selector … sent to …", as Cocoa raises. With a nil target it walks the chain of §6.1
  and returns false if nothing has the action.
- `target(forAction:to:from:)` answers who would get it.
- `NSObject.responds(to:)` answers for actions only.
- A control with a target sends to it; one with no target sends up the chain (`NSControl.sendAction(_:to:)`).

### 6.3 Key equivalents

A key press with Command is offered to the key window's views (`performKeyEquivalent(with:)`: a button whose
equivalent it is acts), then to the main menu. Return and Escape reach the default and cancel buttons through
`performKeyEquivalent` and `cancelOperation(_:)`. Matching rules: Caps Lock is ignored; an uppercase equivalent,
or Shift with a letter, means Shift; the other modifiers must match exactly; a disabled item's equivalent does
nothing. Only keys with Command are tried against the main menu. While a modal window runs, the main menu's key
equivalents do not act.

## 7. Menus

### 7.1 The classes

`NSMenu` and `NSMenuItem` (`NSMenu.swift`) hold the tree: items with title, action, target, key equivalent and
modifier mask, state (on, off, mixed), enabled, hidden, tag, represented object, image and submenu;
`NSMenuItem.separator()`; insertion, removal and look-up by title, tag and index; `autoenablesItems`,
`update()`, `supermenu`. `NSMenuDelegate` has `menuNeedsUpdate(_:)`, `menuWillOpen(_:)` and `menuDidClose(_:)`.
`NSControlStateValue` (`StateValue.swift`) has `.on`, `.off` and `.mixed`, and Jaguar's `NSOnState`,
`NSOffState` and `NSMixedState`.

`NSApplication.mainMenu` is the menu bar's content and `servicesMenu` the Services menu
([Data between programs](appkit-exchange.md) §3).

### 7.2 Validation

With `autoenablesItems`, an item is enabled as Cocoa decides:

1. An item with no action is disabled, unless it opens a submenu.
2. Its target, explicit or found along the chain of §6.1, must have the action.
3. If that target conforms to `NSMenuItemValidation`, its `validateMenuItem(_:)` decides.

The conformance must be declared: an undeclared `validateMenuItem(_:)` is never called, because there is no
run-time to ask. There is no `NSUserInterfaceValidations`.

### 7.3 Pop-up and context menus

`MenuTracking.swift` tracks a menu that is open on screen, for pop-up buttons, `NSMenu.popUpContextMenu(_:with:for:)`
and the menu strip (§7.5). Rows are 19 px with 4 px above the first and below the last; a separator is 12 px. The
arrow keys step over separators and disabled rows. A submenu opens on hover, or on → or Return; ← closes it;
Escape ends the whole chain. Keys go to the deepest menu the person has moved into. An item is chosen on release.
While a menu is open the application's keys go to it.

Where the menu is shown is the backend's (`MenuSurfaceProvider`): an `xdg_popup` under Wayland, a bitmap
offscreen. Without a provider menus do not open, and key equivalents still work. A menu is drawn with the theme's
`menu*` parts.

A view has no `menu` property and no `menu(for:)`: a view shows a context menu by calling `popUpContextMenu`
from `rightMouseDown(with:)`.

### 7.4 The main menu and the menu bar

The application does not draw the menu bar. It publishes its main menu through its service (§3.7), in the menu
model of `otorongo-ipc` (`MenuBarModel`, carried by MenuWire), and the menu bar (SystemUIServer) and `otomenu`
ask it ([shell](../desktop/shell.md) §3.4, [services](../desktop/services.md) §4.1).

- **Each item is a command with a verb**: its action's selector name, with `#2`, `#3` for further items that
  share the action. A verb stays on its item however the menus change; the verb of an item that has gone chooses
  nothing. Hidden items keep their verbs and are not exported.
- A command carries the title, the key equivalent, the state mark and the item's image (fitted to a menu item's
  square, at two pixels a point). A submenu's own item sends no image.
- **Validate** runs the one item's validation (§7.2), not its whole menu's.
- **Perform** answers at once (`ok` if something handles the action, else a refusal) and sends the action on the
  next turn of the loop, so an action that opens a dialog does not hold the request. Toolbars are validated after
  it.
- **Changes** to the main menu are pushed as one `changed` per turn of the loop.
- **Before a menu opens in the bar** the application is told, and runs `menuNeedsUpdate(_:)` and
  `menuWillOpen(_:)` of that top-level menu; when it closes, `menuDidClose(_:)`.
- While a modal window runs, every command is reported disabled and refused ("a dialog is open").

### 7.5 The in-window menu strip

Under a compositor that does not offer `otorongo-menu-v1`, no bar shows the application's menus, so each
document window shows them in a strip under its title bar (`MenuStrip.swift`). A window has a strip if it has a
title bar, can be main, is not a panel and is not a shell-layer surface. The window keeps its content's size and
its frame grows downward, as for a toolbar; the toolbar sits under the strip.

The strip has the menu bar's look (the theme's `menubar` parts and metrics) and its behaviour: a press on a title
opens its menu and a second press closes it; with one open, the pointer reaching another title opens that one;
← and → go to the neighbours; Escape and a click away close it. When the application is not active the strip is
drawn dimmed and an open menu closes. The strip has no Jaguar reference; its look is composed.

### 7.6 Pop-up buttons

`PopUpMenuModel` (`PopUpMenu.swift`) holds a pop-up button's items, selection and rules
([Controls and containers](appkit-controls.md) §2).

### 7.7 The Dock menu

`applicationDockMenu(_:)` is called each time the Dock asks for the tile's menu. Its items are shown below the
application's windows and above the Dock's own items. Submenus nest three deep at most. An item needs an action;
its target is found as in any menu. A verb belongs to the one request that listed it.

### 7.8 Limits

- Through the menu bar, a submenu gets no `menuWillOpen` or `menuDidClose`, and its `menuNeedsUpdate` runs when
  the model is read, not when it opens.
- `NSMenuDelegate` has no `numberOfItems(in:)`, `menu(_:update:at:shouldCancel:)`, `menu(_:willHighlight:)` or
  `confinementRect(for:on:)`. A delegate written to fill a menu by those shows an empty menu.
- `NSMenuItem` has no `toolTip`, `attributedTitle`, `isAlternate`, `indentationLevel`, `view`, or per-state
  images.
- `NSApplication` has no `windowsMenu` or `helpMenu`, and no `arrangeInFront(_:)` or `miniaturizeAll(_:)`. An
  application's Window menu does not list its windows by itself.
- A key equivalent without Command in the main menu is not matched.
- Whether a Mac calls the delegate in the same order, and whether a disabled item's key is swallowed, is
  unverified.

## 8. What is absent

What a Cocoa programmer would expect and will not find. The generated "Absences" section of the
[API coverage](api-coverage.md) is the authority for names; the limits of each class that exists are in its
document.

| Absent | Notes |
|---|---|
| Nib loading, `NSNib`, storyboards, `ibtool` | Windows and menus are built in code. Loading keyed nibs is designed for later and not built |
| Key-value coding and observing, bindings, the `NSController` family | No Objective-C runtime |
| `perform(_:with:)`, `NSSelectorFromString`, `NSInvocation`, selector observers of `NotificationCenter` and `Timer` | Actions and `NSServicesProviding` only |
| Auto Layout, `NSStackView`, `NSViewController`, `NSCollectionView`, `NSPopover`, `NSVisualEffectView` | Later than 10.2; autoresizing masks are there |
| `NSTrackingArea`, tracking and cursor rectangles, tool tips | |
| `NSMatrix`, `NSForm`, `NSComboBox` | Radio buttons group by superview and action instead |
| `NSStatusBar`, `NSStatusItem` | Menu extras are the shell's, over its own wire ([shell](../desktop/shell.md) §3.7) |
| Printing: `NSPrintPanel`, `NSPrintOperation`, `NSPrintInfo`, `print(_:)` | No PDF context in CoreGraphics either |
| `NSBitmapImageRep`, `NSImageRep`, `NSImage(named:)` | An `NSImage` holds one picture |
| `NSTextAttachment`, spell checking | |
| String drawing (`NSString.draw(at:withAttributes:)`, `NSAttributedString.draw`, `size(withAttributes:)`) | A view draws text through a text field, a text view, or AppKit's SPI (`NSFontDrawing.swift`) |
| Layer-backed views, `CALayer`, Core Image, Core Animation | A view draws into its window's bitmap |
| Accessibility (`NSAccessibility`) | Nothing is built |
| `NSSound`, `NSBeep`, `NSHelpManager`, AppleScript, Core Data | |
| Window levels, `NSWindow.minSize` and `maxSize`, frame autosave | [Windows, views and panels](appkit-windows.md) §1 |
| Modal sessions (`beginModalSession`) | `runModal(for:)` only |

## 9. Open items

- AppKit's emitted module interface is not verified (`-no-verify-emitted-module-interface`: the verifier cannot
  see the `CAppKit` module from SwiftPM), and the library-evolution check does not cover AppKit, so its binary
  compatibility across updates is untested.
- Class isolation is stricter than Apple's pages show (§1.2). Mac source that builds an `NSMenu` or reads
  `NSScreen.main` from a nonisolated function does not compile here.
- The delegate protocols carry `@MainActor` on the protocol; Apple's carry it on each method. A conforming class
  is wholly main-actor here and not on a Mac, so source that builds here can fail isolation checks there unless
  the class is marked `@MainActor`.
- `.terminateLater` cancels termination (§3.6).
- A bare `makeKey()` on a window of an inactive application reports the window key before the system agrees.
- A Command key pressed while the application in front has no window is matched by the menu bar's copy of the
  menus, so `menuNeedsUpdate(_:)` is not asked first ([shell](../desktop/shell.md) §3.6).
- The raw values in `CAppKitDrawing.h`, and those the header comments mark, are unverified against a Mac.
- On this Foundation `NSAffineTransform`'s `translateX(by:yBy:)` followed by `scale(by:)` applies the
  translation to a point first; whether Apple's composes in the same order is unverified.
