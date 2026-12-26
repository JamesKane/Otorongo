<!-- SPDX-License-Identifier: BSD-2-Clause -->

# AppKit: data between programs

Status: partly built

Part of the description of [AppKit](appkit.md): the pasteboard, dragging, Services, the workspace and opening
files, notifications, user defaults and undo. Sources are in `Packages/otorongo-appkit/Sources/AppKit`. The
servers these classes talk to (`pbs`, `lsd`, `notifyd`, `bootstrapd`) are described in
[services](../desktop/services.md); this document gives AppKit's side.

## 1. The pasteboard

`NSPasteboard` and `NSPasteboardItem` (`NSPasteboard.swift`) have Apple's modern shape. They are bound to no
actor: any thread may use them.

### 1.1 What is built

- A pasteboard holds items; an item holds types, each with data or a promise of it.
- Writing: `clearContents()`, `writeObjects(_:)`, `declareTypes(_:owner:)`, `addTypes(_:owner:)`,
  `setData(_:forType:)`, `setString(_:forType:)`, `setPropertyList(_:forType:)`, and items with a data provider
  (`NSPasteboardItemDataProvider`).
- Reading: `types`, `availableType(from:)`, `data(forType:)`, `string(forType:)`, `propertyList(forType:)`,
  `pasteboardItems`, `readObjects(forClasses:options:)`, `canReadObject(forClasses:options:)`, `changeCount`.
- `NSString` and `NSURL` write themselves (a file's URL also as its path in text); `NSString`, `NSURL` and
  `NSPasteboardItem` can be read, and any class of the application's that conforms to `NSPasteboardReading`.
- **Types are uniform type identifiers**: `.string`, `.fileURL`, `.URL`, `.png`, `.tiff`, `.pdf`, `.rtf`,
  `.html`, and any identifier an application makes. The raw values of the constants are the identifiers Apple's
  type pages give and are unverified against a Mac. Reading `NSStringPboardType` reads the string.
- **Promises** are kept only if asked for: an owner (`pasteboard(_:provideDataForType:)`) or an item's provider
  is called when another program reads the type, or when the application quits and hands its contents over.
  What this process promised, it answers to itself directly.
- An owner is told `pasteboardChangedOwner(_:)` when another program takes the pasteboard.

### 1.2 The general pasteboard

The general pasteboard is kept by the pasteboard server, `pbs` (`PbsPasteboard.swift`;
[services](../desktop/services.md) §4.2). `pbs` keeps the change
count, offers what the application holds to other programs, native and foreign, and asks for the data when one
reads. When the application quits, it hands over everything it promised, so a copy outlives the program that
made it.

Without `pbs`, or when `pbs` answers nothing for one second, the general pasteboard is the Wayland selection
(`WaylandPasteboard.swift`): what a program copied goes when it quits, and only types with a MIME name travel.

The other pasteboards (`.find`, `.font`, `.ruler`, `.drag`, and any by another name) stay inside the process.
So the find string is not shared between applications.

### 1.3 Limits

- Absent: `withUniqueName()`, `index(of:)`, `canReadItem(withDataConformingToTypes:)`,
  `prepareForNewContents(with:)`, `readFileContentsType`, `writeFileContents`, and the types colour, font,
  ruler, RTFD, sound, tabular text, multiple text selection and file contents, with the old filenames type.
- A type is matched exactly, not by conformance: asking for `public.text` does not find `public.utf8-plain-text`.
- `NSPasteboard` and `NSPasteboardItem` are `final`: neither can be subclassed.
- `NSPasteboard(name: .general)` is another object than `NSPasteboard.general`; both show the same contents.
- Reading another program's data is bounded in time (five seconds for a whole read) and in size; a read that
  runs out returns nil.
- `NSImage`, `NSColor`, `NSAttributedString` and `NSSound` do not write or read themselves. An image goes as
  PNG or TIFF data.
- AppKit's own text classes put only plain text on the pasteboard ([The text classes](appkit-text.md) §4.3).

## 2. Dragging

Drag and drop has Apple's modern shape (`NSDragging.swift`).

### 2.1 Source

A view begins a drag from a mouse-down or mouse-dragged event with
`beginDraggingSession(with:event:source:)`, giving `NSDraggingItem`s made from pasteboard writers, each with a
frame and an image (`setDraggingFrame(_:contents:)`, `imageComponentsProvider`). The source
(`NSDraggingSource`) answers `draggingSession(_:sourceOperationMaskFor:)` for drags inside and outside the
application and is told when the session begins and ends, with the operation done.

### 2.2 Destination

A view registers types with `registerForDraggedTypes(_:)` and overrides the `NSDraggingDestination` methods:
`draggingEntered(_:)`, `draggingUpdated(_:)`, `draggingExited(_:)`, `prepareForDragOperation(_:)`,
`performDragOperation(_:)`, `concludeDragOperation(_:)`, `draggingEnded(_:)`. The `NSDraggingInfo` it is given
has the pasteboard, the location, the source's operation mask and the source when it is in this process. The
deepest registered view under the pointer that has one of the types is asked.

**`NSWindow` is not itself a destination.** A window that registers types is answered for by its delegate, or by
its subclass, whichever conforms to `NSDraggingDestination`.

Table and outline views have their own dragging on top of this
([Controls and containers](appkit-controls.md) §4.4, §5).

### 2.3 How a drag travels

Under Wayland the compositor carries the drag (`WaylandDragging.swift`, the data device of `WaylandClient`), so
it can be dropped on another application's window, and other applications' drags arrive at AppKit's windows.
Types travel under the MIME names the pasteboard uses. With the offscreen backend AppKit follows the pointer
itself, over its own windows.

- A drag must start from a press: the compositor wants the serial of the press that began it.
- A drag of the application's own is read from the drag pasteboard in the process, never back through the
  compositor.
- Another application's data is read when the destination asks, bounded in time and size, and **can be read
  only until `performDragOperation(_:)` returns**.
- To the compositor a drag copies or moves: link, generic and private travel as copy, delete as move. A
  destination that accepts only `.link` gets no drop from another application.
- The image is the first item's only, and at most 256 pixels on a side.

### 2.4 Limits

- A carried drag tells its source neither where it is nor where it ended: `draggingSession(_:movedTo:)` is not
  sent, and `endedAt` gives the point where the drag began.
- Escape does not cancel a carried drag; the compositor ends it.
- Not built: file promises, spring-loaded folders, dragging formations and the enumeration of a session's
  items, modifier keys changing the operation, periodic updates while the pointer rests, slide-back animation.
- Unverified: the values of the dragging enumerations, and which single operation is taken when a destination
  answers with several.

## 3. Services

The Services menu, the requestor side and the provider side are in `NSServices.swift`; the registry and the
request's wire are in [services](../desktop/services.md) §4.8.

- **What exists.** An application declares services under `NSServices` in its `Info.plist`; Launch Services
  (`lsd`) reads them from every registered application. The menu asks `lsd` as it opens, keeps the answer for
  10 seconds, and waits no longer than half a second: the menu never waits on the launcher.
- **The menu** is `NSApp.servicesMenu`, filled as it opens with an item for each service whose send and return
  types some responder in the chain accepts (`validRequestor(forSendType:returnType:)`). A menu item title of
  `Mail/Send To` gives a submenu "Mail" with an item "Send To". `registerServicesMenuSendTypes(_:returnTypes:)`
  is declared.
- **Requesting.** The requestor (`NSServicesMenuRequestor`) writes its selection to a private pasteboard
  (`writeSelection(to:types:)`). The request carries the pasteboard's items to the provider's application, over
  the service every application has ([AppKit](appkit.md) §3.7); the provider is started through `lsd` first if
  it is not running, and waited for up to 5 seconds. What the provider leaves on the pasteboard comes back, and
  the requestor reads it (`readSelection(from:)`). Items travel in the request because named pasteboards are
  private to a process; a request is limited to 40 KiB.
- **Providing.** `NSApp.servicesProvider` is an object that conforms to `NSServicesProviding`:

  ```swift
  func performService(_ message: String, pasteboard: NSPasteboard, userData: String) throws
  ```

  Cocoa finds a method named by the service's `NSMessage` through the Objective-C runtime; here the provider is
  given the message and switches on it. Throwing `NSServiceError` reports a failure to the requestor.
- `NSTextView` is a requestor for plain text.

Not built: `NSPerformService`, `NSUpdateDynamicServices`, key equivalents for services, and an alert when a
service fails.

## 4. The workspace

`NSWorkspace`, `NSRunningApplication` and `NSWorkspace.OpenConfiguration` (`NSWorkspace.swift`,
`NSRunningApplication.swift`, `WorkspaceCenter.swift`). They are bound to no actor.

### 4.1 Running applications

`runningApplications`, `frontmostApplication` and `menuBarOwningApplication` come from the WindowServer
(`otorongo-workspace-v1`), which says what runs and which is in front; `lsd` says what each one is (bundle
identifier, URL, name). `NSRunningApplication` has `processIdentifier`, `bundleIdentifier`, `bundleURL`,
`executableURL`, `localizedName`, `isActive`, `isHidden`, `isTerminated`, `isFinishedLaunching`,
`activationPolicy`, `terminate()`, `forceTerminate()`, `runningApplications(withBundleIdentifier:)`, `current`
and `init?(processIdentifier:)`.

`NSWorkspace.shared.notificationCenter` posts did-launch, did-terminate, did-activate, did-deactivate, did-hide
and did-unhide, with the application under `applicationUserInfoKey`.

- An application's launch is posted once it has a window or menus.
- `terminate()` asks the application to quit through its service; one without a service is sent `SIGTERM`.
  `forceTerminate()` ends the one process.
- `activate(options:)`, `hide()` and `unhide()` on **another** application return false: nothing carries the
  request to it. On the current application they act as `NSApp`'s.
- Off the main-actor thread, nothing is listed until the list has first been asked for there.
- Under a compositor without `otorongo-workspace-v1` only the current application is listed.

### 4.2 Opening

- `open(_:)` opens a file with the application registered for its type and answers true once a handler is
  found, before the file is opened.
- `open(_:configuration:completionHandler:)`, `open(_:withApplicationAt:configuration:completionHandler:)` and
  `openApplication(at:configuration:completionHandler:)`, with their `async` forms, wait up to 30 seconds for
  the application to say whether it took the files, and give its `NSRunningApplication` or an error.
- `urlForApplication(toOpen:)` and `urlForApplication(withBundleIdentifier:)` ask `lsd`.
- `icon(forFile:)` gives the theme's icon for the kind of thing at the path (a folder, an application, a
  document), not the file's or the bundle's own icon; `isFilePackage(atPath:)` is true for a `.app` folder.
- `hideOtherApplications()`.

Differences from a Mac:

- **Files only.** No other URL scheme is opened. A document's type is told by its name's extension.
- An application that is already running is told it was opened again; it comes forward if it asks to, as
  AppKit's reopen does ([AppKit](appkit.md) §3.8).
- Of `OpenConfiguration` only `createsNewApplicationInstance` is acted on. `arguments` and `environment` make a
  call fail if it would have to start an instance, so nothing is started without them. The rest (`activates`,
  `hides`, `hidesOthers`, `addsToRecentItems`, `promptsUserIfNeeded`, `allowsRunningApplicationSubstitution`,
  `requiresUniversalLinks`, `isForPrinting`) is stored.
- Will-launch is never posted. There is no key-value observing of `runningApplications`.

### 4.3 Absent

`recycle(_:completionHandler:)`, `activateFileViewerSelecting(_:)`, `selectFile(_:inFileViewerRootedAtPath:)`,
`urlsForApplications(toOpen:)`, `setDefaultApplication`, `fullPath(forApplication:)`, `launchApplication(_:)`
and the other pre-10.15 spellings, file labels, volume mounting and its notifications, sleep and wake
notifications, `NSRunningApplication.icon` and `launchDate`.

## 5. Being opened

How an application is found and started for a file is Launch Services'
([services](../desktop/services.md) §4.4). What AppKit does with the result:

- **At launch.** `lsd` starts the program with the files as arguments and sets `OTO_OPEN_FILES` to their
  count. AppKit reads the variable once and removes it, and treats the arguments as files to open only when the
  program runs from a `.app` bundle, the count equals the number of arguments, and every argument is an
  existing path. Otherwise the arguments are the program's own and it is asked for an untitled document.
- **While running.** The files arrive as an open request on the application's service; the application is
  shown and asks to come forward.
- **The delegate** is asked `application(_:open:)` with file URLs. Its default calls
  `application(_:openFiles:)`, whose default calls `application(_:openFile:)` for each and replies with
  `NSApp.reply(toOpenOrPrint:)`: success if every file was taken. A delegate that implements
  `application(_:open:)` or `openFiles` itself calls `reply(toOpenOrPrint:)`; one that does not reply is taken
  to have succeeded.
- The reply goes back to the program that asked (`open(1)`, the Finder, `NSWorkspace`), which is how its
  completion handler learns the outcome.

Limit: a reply must be made before the delegate method returns. One made later, for example when a sheet is
answered, is lost.

`open(1)` is the command-line way in ([`open.1`](../man/open.1)).

## 6. Notifications in the process

`NotificationCenter` is Foundation's. On this Foundation it has the block form only:
`addObserver(forName:object:queue:using:)`. There is no `addObserver(_:selector:name:object:)`, because there
is no run-time to call a selector with. AppKit's classes post their notifications under Apple's names, as
nested constants (`NSWindow.didBecomeKeyNotification`) and with the delegate method of the same event called
first.

## 7. Distributed notifications

Foundation here has no `DistributedNotificationCenter`, so AppKit declares it
(`DistributedNotificationCenter.swift`); code that imports only Foundation does not see it. `notifyd` carries a
notification to every program that watches its name, the poster among them
([services](../desktop/services.md) §4.3).

- `DistributedNotificationCenter.default()`; `addObserver(forName:object:queue:using:)` and
  `addObserver(_:selector:name:object:)` (an action of a `@Responder` class), each with a
  `suspensionBehavior` form; `removeObserver`; `postNotificationName(_:object:userInfo:deliverImmediately:)`
  and its shorter forms; `suspended`.
- **The object is a string**, and the user info a property list. A posted notification is sent as an XML
  property list.
- Delivery is on the main-actor thread, at its next turn, whatever queue is named.
- While `suspended`, notifications are held, coalesced or dropped by each observer's suspension behaviour;
  `deliverImmediately` passes through.
- Without `notifyd` a program hears only its own posts. A lost connection is tried again after 0.2, 1, 5 and
  then every 30 seconds, and the watched names are registered again.

Limits:

- `post(_:)` with a ready `Notification`, and any call made through a plain `NotificationCenter` reference,
  stay inside the program: the inherited methods cannot be overridden.
- An object that is not a string is not sent.
- Notifications posted while the connection is down are lost; there is no queue across a `notifyd` restart.
- Every session program of the user may post any name: a notification says nothing certain of its sender.
- `forType(_:)` answers the one centre whatever the type.
- One lock guards the registrations, the suspended queues and the connection. It is never held while an
  observer's code runs, so an observer may add, remove and post.

## 8. User defaults

`UserDefaults` is Foundation's. A domain is one property list, `~/.config/<domain>.plist` (under
`XDG_CONFIG_HOME` when that is an absolute path). `UserDefaults.standard` of a bare program is named after its
executable; what it is named for a program in a `.app` bundle is unverified, so an application that must know its
domain uses `UserDefaults(suiteName:)`. The `defaults` command reads and writes the same
files ([`defaults.1`](../man/defaults.1)).

- A running application sees an outside change when it calls `synchronize()`; nothing tells it. Programs that
  must follow a setting live watch the file or a distributed notification, as AppKit does for the Appearance
  colour ([AppKit](appkit.md) §3.1).
- AppKit registers no defaults of its own and reads only `AppleAquaColorVariant`.
- There is no `NSUserDefaultsController`, no global domain shared by all applications
  (`NSGlobalDomain`), and no per-host domain.

## 9. Undo

Foundation here has no `UndoManager`, so Otorongo has its own, `OtoUndo` in `otorongo-text`, which AppKit
re-exports: `import AppKit` gives `UndoManager` ([text](text.md) §6).

- Registration is by closure: `registerUndo(withTarget:handler:)`. The selector form and
  `prepare(withInvocationTarget:)` are not built.
- Groups: `beginUndoGrouping()`, `endUndoGrouping()`, `groupsByEvent`, `levelsOfUndo`,
  `disableUndoRegistration()`. A nested group merges into its parent when it closes.
- `undo()`, `redo()`, `canUndo`, `canRedo`, `isUndoing`, `isRedoing`, `setActionName(_:)`,
  `undoMenuItemTitle`, `redoMenuItemTitle`, `removeAllActions()`, `removeAllActions(withTarget:)`, and the
  notifications (`NSUndoManagerDidUndoChange` and the rest).
- **Grouping by event is AppKit's doing.** The manager has no run loop of its own: `NSApplication` closes the
  event group of the event's window after each event.
- A window has one undo manager, made on first use, unless its delegate gives one
  (`windowWillReturnUndoManager(_:)`). A responder's `undoManager` is its next responder's, so views share
  their window's. A document's window controller gives the document's
  ([Windows, views and panels](appkit-windows.md) §12).
- The window answers `undo:` and `redo:` and sets the menu items' titles ("Undo Typing").
- A target is held weakly; an action whose target has gone is dropped.
- Misuse that Apple answers with an exception (an unbalanced end, undo with a group open by hand) stops the
  program with a precondition failure.

Menu titles are English only.

## 10. Limits

Besides the limits given with each class above:

- Nothing in AppKit is localised: panel texts, menu titles made by AppKit, and undo titles are English.
- An application learns of files to open, services and Dock choices only while its run loop turns; a program
  blocked in its own code answers late, and the asker's time limits apply.
- The pasteboard, the dragging enumerations and the workspace notifications use names and raw values taken from
  Apple's pages; where a page gives none, the value is the name's and is unverified.
