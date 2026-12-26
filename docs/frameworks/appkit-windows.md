<!-- SPDX-License-Identifier: BSD-2-Clause -->

# AppKit: windows, views and panels

Status: partly built

Part of the description of [AppKit](appkit.md): windows and panels, sheets, the modal loop, drawers, toolbars,
views and drawing, the standard panels and the document classes. Sources are in
`Packages/otorongo-appkit/Sources/AppKit`.

## 1. Windows

### 1.1 The frame

An `NSWindow` (`NSWindow.swift`) is one `xdg_toplevel`. AppKit draws the whole frame itself: title bar, traffic
lights, title, grow box, and the toolbar and menu strip when there are any. It uses `FrameArt` of
[Appearance](appearance.md) (§11), the code the WindowServer draws foreign windows' frames with, so a native and a
foreign window look and behave alike, and an AppKit window looks the same under any compositor. The WindowServer
draws only the shadow.

- A light acts on release over it. A press darkens it; released elsewhere, nothing happens.
- The pointer over any light shows the symbols of all three, in an inactive window too.
- A press in the title bar hands the move to the compositor; a press in the grow box hands it the resize. The
  grow box, at the lower right, is the only resize handle.
- The first click on a window that is not key makes it key and goes no further, unless the view under it answers
  true to `acceptsFirstMouse(for:)`.

### 1.2 The style mask

| Mask | Effect |
|---|---|
| `.titled` | A title bar. Without it and without `.resizable` the window cannot be key |
| `.closable`, `.miniaturizable` | The close and minimise lights are live; without, a light is grey and does nothing |
| `.resizable` | The zoom light is live and the grow box is drawn. A window without it tells the compositor a minimum and maximum size equal to its size |
| `.utilityWindow` | The small title bar and lights of a utility window (the font panel) |
| `.borderless` | No frame |
| `.docModalWindow`, `.nonactivatingPanel`, `.texturedBackground`, `.unifiedTitleAndToolbar` | Declared; not acted on |

`performClose(_:)`, `performMiniaturize(_:)` and `performZoom(_:)` do nothing (the backend's beep, which is
silent) when the mask lacks the light.

### 1.3 Coordinates and position

A window's frame is in screen coordinates with the origin at the bottom left. Its base coordinates start at the
frame's bottom-left corner and include the title bar. `frameRect(forContentRect:)` and its inverse count the
title bar; the instance methods also count the toolbar and the menu strip, the class methods do not.
`contentLayoutRect` is the room the content view has.

**Position is a hint.** A Wayland client can neither read nor set where its window is. `frame.origin` reports
where the window asked to be (centred at first), `setFrameOrigin(_:)`, `setFrame(_:display:)` and `center()`
remember the request, and nothing reads the real position back. Size is a request the compositor may answer
differently; the answer arrives as a configure and becomes the frame. `setContentSize(_:)` keeps the top edge.
The WindowServer decides where a window opens ([WindowServer](../desktop/windowserver.md) §5.1).

`NSWindow.screen` is the one screen (`NSScreen.screens.first`).

### 1.4 Ordering, key and main

- `orderFront(_:)` maps the window; `orderOut(_:)` destroys its surface (Wayland has no hide). `orderFront` of a
  window already on screen does nothing: only activation can raise a window.
- `makeKeyAndOrderFront(_:)` orders the window front and, for one already on screen, asks the system to activate
  it. If the application is not active and the system reports activity, the window becomes main and becomes key
  when the system says so; otherwise it is key at once. A newly mapped window claims key at once: the
  WindowServer gives a new window the keyboard.
- `makeKey()` and `makeMain()` change AppKit's state; `becomeKey()`, `resignKey()`, `becomeMain()` and
  `resignMain()` are the overridable steps, with their delegate methods and notifications.
- `isVisible` is false while the application is hidden by the system, though the window stays ordered in.

There are no window levels, no `orderFrontRegardless()`, no `order(_:relativeTo:)`, and no child windows.

### 1.5 Closing, minimising, zooming

- `close()` ends a sheet on the window, posts will-close, orders the window out and lets go of it. A window with
  `isReleasedWhenClosed` (the default; a panel's default is false) leaves `NSApp.windows`; one without stays
  listed while something holds it. Either can be ordered front again and rejoins the list.
- `performClose(_:)` asks the delegate's `windowShouldClose(_:)` first.
- `miniaturize(_:)` asks the compositor to minimise. Only the compositor restores: the window is deminiaturised
  when it is next activated, or by `deminiaturize(_:)`.
- `zoom(_:)` asks the delegate's `windowShouldZoom(_:toFrame:)` and then asks the compositor to maximise or
  restore; `isZoomed` follows what the compositor says.

### 1.6 Title, file and edited state

`title` is drawn in the title bar and sent to the compositor. `representedURL` (and `representedFilename`) puts
the file's icon beside the title. `isDocumentEdited` is stored and kept current by `NSDocument`, but **the dot in
the close light is not drawn**. `standardWindowButton(_:)` answers for the three lights.

### 1.7 First responder and the key-view loop

`makeFirstResponder(_:)` asks the old responder to resign and the new one to accept. `initialFirstResponder` is
taken when the window becomes key with no first responder of its own. Tab and Shift-Tab move along the key-view loop
(`selectNextKeyView(_:)`, `selectPreviousKeyView(_:)`): the views' explicit `nextKeyView` links, or, when the
application linked none, the order `recalculateKeyViewLoop()` makes, top to bottom and left to right. A Return
key not taken by the first responder goes to the default button; Escape goes to `cancelOperation(_:)` and the
cancel button.

A window answers `undo:` and `redo:` for its undo manager, and validates their menu items with the undo
manager's titles ([Data between programs](appkit-exchange.md) §9).

### 1.8 Delegate and notifications

`NSWindowDelegate` has `windowShouldClose`, `windowWillClose`, become and resign key and main, `windowDidResize`,
will and did miniaturize, did deminiaturize, `windowShouldZoom(_:toFrame:)` and `windowWillReturnUndoManager`.
The matching notifications are posted, with `willBeginSheetNotification` and `didEndSheetNotification`.

### 1.9 Absent

`minSize`, `maxSize` and the content size limits; `level`; `setFrameAutosaveName(_:)` and saved frames;
`windowWillResize(_:to:)`, `windowDidMove` and the move notification; `toolbarStyle`, `titleVisibility`;
`isOpaque`, `alphaValue`, `hasShadow`; full screen; tabs.

## 2. Panels

`NSPanel` is an `NSWindow` that is not released when closed, does not count toward "the last window closed", and
shows no menu strip. `worksWhenModal` is acted on: such a panel gets input under another window's modal loop.
`isFloatingPanel`, `becomesKeyOnlyIfNeeded` and `hidesOnDeactivate` are stored and not acted on: a panel does
not float above other windows and does not hide when its application is behind.

## 3. Sheets

A sheet is a window that hangs from the title bar of another and blocks it until the sheet ends
(`NSSheet.swift`).

- `beginSheet(_:completionHandler:)` attaches the sheet; `endSheet(_:returnCode:)` ends it and calls the handler
  with the response. `endSheet(_:)` answers Cancel. `attachedSheet`, `sheets`, `sheetParent` and `isSheet` say
  what hangs where.
- A second sheet begun on a window that has one waits for the first to end.
- While it is a sheet, a titled window loses its title bar. It is drawn on the pinstripe with a grey rim at the
  sides and below.
- The parent gets no pointer presses and no keys while a sheet hangs from it. Closing the parent ends its sheet
  with Cancel.
- Under the WindowServer the sheet is attached with `otorongo-window-v1` (edge top): the WindowServer holds it
  centred under the parent's title bar, in front, moves it with the parent, minimises it with the parent, and
  slides it in over 0.2 s and removes it at once when it ends
  ([WindowServer](../desktop/windowserver.md) §4.4, §6.2, §6.3). Under another compositor AppKit places the sheet by
  hint and the sheet is an ordinary window to the system.

AppKit itself does not animate a sheet. The sheet's look is composed from verified parts and is unverified
against Jaguar: no reference screen shows a sheet.

## 4. The modal loop

`NSApplication.runModal(for:)` (`NSModal.swift`) shows a window, makes it key and turns the event loop until
`stopModal()`, `stopModal(withCode:)` or `abortModal()`; it returns the response. `modalWindow` is the innermost
modal window.

- Pointer and key input reaches only the modal window and panels that `worksWhenModal`. A mouse release is let
  through to its own window.
- The main menu's key equivalents do not act, and commands from the menu bar are refused.
- `stop(_:)` inside a modal loop ends that loop with `.stop`, not the main one.
- A modal window that is closed ends its loop with `.abort`.
- A hidden application is shown before it runs a modal loop.
- Modal loops nest.

Deviations: every timer goes on firing during a modal loop (Apple's stops those not in the modal mode). There
are no modal sessions (`beginModalSession`, `runModalSession`). The raw values of `NSApplication.ModalResponse`
are unverified.

## 5. Drawers

`NSDrawer` (`NSDrawer.swift`) is a panel at the left or right side of a parent window: `open()`, `open(on:)`,
`close()`, `toggle(_:)`, `contentView`, `contentSize`, `leadingOffset`, `trailingOffset`, `state`, the delegate's
`drawerShouldOpen(_:)` and `drawerShouldClose(_:)`, and the four notifications. It uses the sheet's mechanism at
a side: the WindowServer keeps it attached (`otorongo-window-v1`, edge left or right), and it follows the
parent's frame. Its frame is the theme's `drawer.frame`.

Limits: left and right edges only (another preferred edge opens at the right); no slide animation, so `opening`
and `closing` states are not observed; the drawer is not resized by dragging.

## 6. Toolbars

`NSToolbar` and `NSToolbarItem` (`NSToolbar.swift`, `NSToolbarView.swift`) have Apple's shape and Jaguar's look.

- **The toolbar is part of the frame**, not of the content. Giving a window a toolbar, or showing and hiding it
  (`toggleToolbarShown(_:)`, the pill button when `showsToolbarButton`), keeps the content's size and moves the
  frame's foot; a zoomed window's content gives the room. The window draws the toolbar as a second view tree
  above the content.
- **Items** come from the delegate: `toolbarDefaultItemIdentifiers(_:)` and
  `toolbar(_:itemForItemIdentifier:willBeInsertedIntoToolbar:)`. They are asked for once the toolbar is on a
  window or its items are read, so the delegate may be set before or after. `insertItem(withItemIdentifier:at:)`
  and `removeItem(at:)` change them, with the will-add and did-remove notifications. The same item is not put in
  twice.
- **Standard items**: separator, space, flexible space, show colours, show fonts, print (its action is
  `printDocument:`), customize.
- **An item** has a label, an image or a view, a target and an action. A view item's control is given the item's
  target, action and enablement, and `minSize` and `maxSize` size the view.
- **Validation**: an item with `autovalidates` is enabled when its target, explicit or found along the responder
  chain, has its action, and then as `NSToolbarItemValidation.validateToolbarItem(_:)` says. It runs after
  mouse presses and releases, key releases and modifier changes; as the window becomes or resigns key or main;
  as the first responder changes; as a press on an item begins; after a command from the menu bar; and on
  `NSWindow.update()`, which `NSApp.setWindowsNeedUpdate(true)` schedules.
- **Look**: a band of 56 points under the title bar; icons of 32 points; labels of 11 points on one baseline. The
  first item is 6 points in; an item is as wide as its label or icon, whichever is more, plus 12; items touch.
  A disabled item has a faded icon and a grey label. A pressed item is darkened.

Stored and not acted on: `allowsUserCustomization` and the customisation palette
(`runCustomizationPalette(_:)`), `autosavesConfiguration`, `sizeMode`, `selectedItemIdentifier`'s highlight, `toolTip`, `menuFormRepresentation`, `visibilityPriority`,
`isBordered`, `isNavigational`, `showsBaselineSeparator` (the line is always drawn).

Limits:

- Items that do not fit are not shown, from the end, and cannot be reached: there is no overflow menu.
- Toolbars with the same identifier do not share items. There is no `NSToolbarItemGroup`.
- Tab does not reach a field in the toolbar.
- Changing an item or the toolbar runs the application's validator at once.
- Setting another delegate asks for the items afresh and drops inserted ones without a notification.
- A validation when only the application's model changes comes at the next event, or by
  `setWindowsNeedUpdate(true)`.
- `itemIdentifiers` cannot be set; there is no `NSUserInterfaceValidations`, `centeredItemIdentifier`
  (singular) or `configuration`; the standard items have no images; Show/Hide Toolbar and Customize are not
  validated as menu items.

## 7. Views

`NSView` (`NSView.swift`) is not a layer. A window draws its view tree into one bitmap.

### 7.1 Geometry and the tree

- `frame` and `bounds` can be set. A view's bounds has its frame's size; the bounds origin may move, which
  scrolls the contents. Bounds scaling and rotation, and frame rotation, are not supported.
- `isFlipped` is honoured in conversion (`convert(_:from:)`, `convert(_:to:)`), hit-testing and drawing.
- `addSubview(_:)`, `removeFromSuperview()`, `subviews` (settable), `superview`, `window`, `isDescendant(of:)`,
  `viewWithTag(_:)`, `isHidden`, `isHiddenOrHasHiddenAncestor`, `viewDidMoveToWindow()`. There is no
  `addSubview(_:positioned:relativeTo:)`.
- **Autoresizing masks** (springs and struts): a change of the superview's size is shared among the flexible
  parts in proportion to their sizes. `minYMargin` is the margin at the smaller y, flipped or not. There is no
  Auto Layout.
- `hitTest(_:)` and `isMousePoint(_:in:)` follow Cocoa's edge rule.

### 7.2 Drawing

- `draw(_:)` is called with `NSGraphicsContext.current` set; its `cgContext` is a `CGContext` in the view's
  coordinates ([CoreGraphics](coregraphics.md)).
- A view is asked to draw only what shows: its dirty rectangle is what its ancestors leave visible, and a view of
  which nothing shows is not drawn. `visibleRect` and `needsToDraw(_:)` answer for it.
- **A view clips to its bounds by default** (`clipsToBounds` is true; on macOS 14 and later it is false).
- **The window keeps no backing store.** `setNeedsDisplay(_:)` and `needsDisplay` schedule one draw at the end
  of the turn of the run loop, and that draw is of every visible view; an invalid rectangle does not narrow it.
  Frames are paced by the compositor's frame callbacks.
- The keyboard focus ring of a control is drawn by its superview, after the subviews, 3 points outside the
  control, and only in the key window.
- There is no `lockFocus()` on a view, no `NSView` caching into a bitmap, no layer and no
  `wantsLayer`.

### 7.3 Scrolling support

`scroll(_:)`, `scrollToVisible(_:)`, `autoscroll(with:)`, `adjustScroll(_:)`, `enclosingScrollView`,
`reflectScrolledClipView(_:)`, `setBoundsOrigin(_:)`, `postsBoundsChangedNotifications` and
`boundsDidChangeNotification` serve scroll views ([Controls and containers](appkit-controls.md) §3).

### 7.4 Dragging

Every view is a dragging destination and can begin a dragging session
([Data between programs](appkit-exchange.md) §2).

### 7.5 Absent

Tracking areas and rectangles, cursor rectangles, tool tips, `menu` and `menu(for:)`, gesture recognisers,
`NSViewController`, `layout()` and constraints, `print(_:)`, `dataWithPDF(inside:)`, `bitmapImageRepForCachingDisplay`.

## 8. Drawing classes

| Class | What is built | Limits |
|---|---|---|
| `NSGraphicsContext` | `current`, `cgContext`, `isFlipped`, `init(cgContext:flipped:)`, save and restore | No `shouldAntialias`, `compositingOperation` or image interpolation properties |
| `NSColor` | Device and calibrated RGB and white, `init(cgColor:)`, the named colours (black, white, grays, red, green, blue, clear) and the catalogue colours a control needs (control, control text, disabled text, text and its background, selected text and its background, window background, grid, focus indicator), `set()`, `setFill()`, `setStroke()`, `cgColor` | No colour spaces or conversion, no component getters, no pattern colours, no `withAlphaComponent`, no colour lists |
| `NSBezierPath` | Construction (move, line, curve, the relative forms, rectangles, ovals, arcs, rounded rectangles), stroke, fill, clip, line attributes and dashes, bounds, `contains(_:)`, elements, `transform(using:)`, the class defaults | No `setClip()`, `flatness`, `flattened`, `reversed`, `element(at:)` without points, or glyph methods |
| `NSAffineTransform` | Foundation's class, with AppKit's `set()`, `concat()` and `transform(_:)` of a path | |
| `NSImage` | From PNG, JPEG, GIF or TIFF data, a file or a URL; an empty image drawn into with `lockFocus()`/`unlockFocus()`; `draw(in:from:operation:fraction:)`, `draw(at:from:operation:fraction:)`; `size`, `isValid` | One picture, no representations, no `NSImage(named:)`, no template images, no `draw(in:)`. A PNG is one point to a pixel: its resolution is not read. `init(cgImage:size:)` and theme icons are SPI |
| `NSImageView` | An image in a frame, with alignment and scaling | No editing, frame styles or animation. A click passes to the view behind |
| `NSScreen` | `main`, `screens`, `frame`, `visibleFrame` (less the menu bar's 22 points), `backingScaleFactor` | One screen ([AppKit](appkit.md) §5) |
| `NSCursor` | `arrow`, `iBeam`, `crosshair`, `pointingHand`, `openHand`, `closedHand`, `resizeLeftRight`, `resizeUpDown`; `set()`, `push()`, `pop()`, `current` | A cursor is a `cursor-shape` name the compositor draws; no cursor from an image, no hot spot |

`NSRectFill(_:)` and `NSRect.fill()` fill with the current colour.

## 9. Alerts

`NSAlert` (`NSAlert.swift`) is laid out as Jaguar's alert: 417 points wide, a blank title bar, the icon at the
left, the message in bold 13 with the informative text in 11 under it, and the buttons at the lower right.

- `messageText`, `informativeText`, `alertStyle`, `icon`, `addButton(withTitle:)`, `buttons`, `window` (an
  `NSPanel`), `layout()`.
- The first button is the default and answers Return; a button titled "Cancel" answers Escape; "Don't Save",
  when it is not the first, answers Command-D. The responses are `alertFirstButtonReturn` (1000) onward.
- `runModal()` runs it in a modal loop; `beginSheetModal(for:completionHandler:)` runs it as a sheet.

Not built: `init(error:)`, `accessoryView`, the suppression button, the help button, the delegate. The three
styles look alike. With no icon set the picture is a generic application icon, because an application has no
icon of its own inside AppKit. Unverified: the width of a button with a long title, and the styles' raw values.

## 10. Open and Save panels

`NSSavePanel` and `NSOpenPanel` (`NSSavePanel.swift`) run modally (`runModal()`), as a sheet
(`beginSheetModal(for:completionHandler:)`), or on their own (`begin(completionHandler:)`).

- **The Open panel** is Jaguar's: a "From:" pop-up naming the folder and its ancestors, a column browser whose
  first column is that folder's parent (183-point columns, 19-point rows), a "Go to:" field, Add to Favorites,
  Cancel and Open. The window has no lights.
- **The Save panel** has a name field ("Save As:"), a "Where:" pop-up, the browser behind a disclosure triangle
  (`isExpanded`), Cancel and Save. Its form is composed: no reference screen shows Jaguar's.
- `directoryURL`, `nameFieldStringValue`, `nameFieldLabel`, `prompt`, `message`, `allowedFileTypes`,
  `allowsOtherFileTypes`, `showsHiddenFiles`, `url`; on the Open panel `canChooseFiles`, `canChooseDirectories`,
  `urls`.
- A file whose type is not allowed is shown grey and cannot be chosen. A package (`.app`) is a file.
- A path typed in "Go to:" goes to that folder, or chooses that file.
- A name saved with no extension, or with one the types do not allow, gets the first allowed type's extension
  after it (`note.txt` becomes `note.txt.rtf`), unless `allowsOtherFileTypes`.
- A panel starts in `$HOME` when it is set. In a Save sheet the name field is first responder with its text
  selected.

Not built: an accessory view, the file-type pop-up, the delegate (`NSOpenSavePanelDelegate`), creating a folder
(`canCreateDirectories` is stored; no button is drawn), resolving aliases, the Favorites list (the button is
drawn and does nothing), multiple selection (`allowsMultipleSelection` is stored; `urls` has one entry).

Foreign applications reach the same panel through the desktop portal's file chooser, which runs the program
`oto-filechooser` ([foreign applications](../desktop/foreign-apps.md) §3.6).

## 11. Colour and font panels

**`NSColorPanel`** (`NSColorPanel.swift`): one shared panel with a swatch, three sliders with number fields for
red, green and blue (0 to 255), and a hexadecimal field. A change goes to the panel's target and action, or up
the responder chain as `changeColor:`, and is posted as `colorDidChangeNotification`. An active `NSColorWell`
takes it, and activating a well shows the panel. `isContinuous` and `showsAlpha` are declared. Jaguar's colour
wheel, crayons, spectrum and picker toolbar are not built; the panel is composed from verified parts and is
unverified against Jaguar.

**`NSFontPanel`** (`NSFontPanel.swift`): one shared utility window, laid out as Jaguar's: lists of families,
typefaces and sizes, a size field, and a sample pane that can be shown above the lists. Choosing sets the font
manager's request and sends `changeFont:` up the responder chain, so the text view with the keyboard converts
its own font. `NSFontManager.orderFrontFontPanel(_:)` shows it. The collections column is left out, and the
"Extras…" pull-down is drawn with items that do nothing.

## 12. Documents

`NSDocument`, `NSWindowController` and `NSDocumentController` (`NSDocument.swift`).

- **A document** reads and writes one file: override `read(from:ofType:)` and `data(ofType:)` (by `Data`), or
  `read(from:ofType:)` and `write(to:ofType:)` by URL. It has `fileURL`, `fileType`, `fileModificationDate`,
  `displayName` ("Untitled", "Untitled 2", …), `writableTypes` and `fileNameExtension(forType:saveOperation:)`.
- **Change count.** `updateChangeCount(_:)` counts changes; `isDocumentEdited` is true while the count is not
  zero. The document's own `undoManager` feeds it: each closed undo group is a change, an undo takes one back and
  a redo puts it again, so undoing to the saved state clears the edited state. A save clears the count.
- **Actions**: `save(_:)`, `saveAs(_:)`, `revertToSaved(_:)`. `NSDocument` is a `@Responder` class, and the
  document of a window controller that is the key or main window's delegate is in the action chain. Save with no
  file, and Save As, ask in a Save panel as a sheet of `windowForSheet` (modally when the document has no
  window). Revert reads the file again without asking, clears the change count and empties the undo history. A
  failure to read or write is shown in an alert, as a sheet where there is a window.
- **Closing.** `canClose(then:)` asks "Do you want to save the changes…" in a sheet with Save, Cancel and Don't
  Save. A window controller's `windowShouldClose(_:)` runs it.
- **`NSWindowController`** holds one window and its document, is the window's delegate, sets the window's title
  from the document (`windowTitle(forDocumentDisplayName:)`,
  `synchronizeWindowTitleWithDocumentName()`), and answers `windowWillReturnUndoManager(_:)` with the
  document's, so a text view's edits and the document's change count meet.
- **`NSDocumentController.shared`** is a `@Responder` and the last object in the action chain: `newDocument(_:)`,
  `openDocument(_:)` (the Open panel as a sheet of the front window, or on its own; a failure shows an alert),
  `saveAllDocuments(_:)`. `openDocument(withContentsOf:display:)`, `openUntitledDocumentAndDisplay(_:)`,
  `documents`, `currentDocument`, `document(for:)`, `hasEditedDocuments` and
  `reviewUnsavedDocuments(then:)`, which asks about each edited document before a quit.

**Document types are registered in code**, which differs from Cocoa:

```swift
NSDocumentController.shared.registerDocumentType("public.rtf", extensions: ["rtf"]) { MyDocument() }
```

The controller does not read `CFBundleDocumentTypes` from the `Info.plist`. That key is what Launch Services
reads to send a file to the application ([services](../desktop/services.md)); an application keeps the two lists
in step. A file's type is told by its name's extension.

Not built: autosave and versions, printing, file wrappers, recent documents and an Open Recent menu, window
cascading (`shouldCascadeWindows` is stored), `NSUserActivity` and iCloud.

## 13. Limits

Besides the limits given with each class above:

- The edited dot in the close light is not drawn (§1.6).
- Sheets, the Save panel's form, the colour panel, the thick split-view divider and the standard About panel are
  composed from verified parts and have no Jaguar reference ([reference screens](../dev/reference-screens.md)).
- A sheet under a modal loop, and a modal loop under a sheet, are untested combinations.
- Whether an ordered-out window keeps an application from the last-window question on a Mac is unverified; here
  it does not, when it is closed.
- A `reply(toOpenOrPrint:)` and other answers made after a delegate method has returned (from a sheet answered
  later) are lost ([Data between programs](appkit-exchange.md) §5).
