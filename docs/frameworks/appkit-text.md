<!-- SPDX-License-Identifier: BSD-2-Clause -->

# AppKit: the text classes

Status: partly built

Part of the description of [AppKit](appkit.md): the text view and the Cocoa text system's classes, the field
editor, fonts, paragraph styles, rulers, the Rich Text Format (RTF) and input methods. Sources are in
`Packages/otorongo-appkit/Sources/AppKit`. Shaping, line breaking, bidirectional ordering, font matching and the
RTF reader and writer are the text engine's, in `Packages/otorongo-text` ([text](text.md): fonts §2, shaping §3,
line breaking and bidirectional text §5, RTF §8, the system fonts §10); this document
describes the AppKit classes over it.

## 1. The text network

A text view is given, or makes, the three objects Cocoa has:

| Class | Role |
|---|---|
| `NSTextStorage` | The attributed string that is edited; it tells its layout managers what changed |
| `NSLayoutManager` | Lays the storage out in a container and answers where things are |
| `NSTextContainer` | The region the text fills |
| `NSTextView` (on `NSText`) | Selection, keys, mouse, pasteboard, undo, find, drawing |

`NSTextView(frame:)` makes a network of its own, with a container that follows the view's width;
`NSTextView(frame:textContainer:)` joins one already made.

## 2. Text storage

`NSTextStorage` (`NSTextStorage.swift`) is a subclass of Foundation's `NSMutableAttributedString` and keeps its
characters and runs there, so every reader of an attributed string works on it.

- Every mutator is overridden, makes its change, and reports it once. This is necessary: on this Foundation the
  derived mutators of `NSMutableAttributedString` (`append`, `insert`, `deleteCharacters`, `addAttribute`) do not
  call the primitives, so a subclass that overrides only `replaceCharacters(in:with:)` and
  `setAttributes(_:range:)` misses edits.
- Edits between `beginEditing()` and `endEditing()` are merged; `processEditing()` runs once at the end, tells
  the delegate (`textStorage(_:willProcessEditing:range:changeInLength:)` and `didProcessEditing`), posts the
  notifications and tells the layout managers. `editedMask`, `editedRange` and `changeInLength` describe the
  merged edit.
- **`mutableString` traps**, because an edit through it cannot be seen. `fixesAttributesLazily` is false and
  cannot be turned on.
- Edits happen on the main thread, where the layout managers are.

**Hazard: attribute values.** An attributed string's attribute values must be Foundation objects or classes that
derive from `OtoAttributeValue` (`NSFont`, `NSColor`, `NSParagraphStyle` do). An application's own Swift class
used as an attribute value can crash Foundation's run storage on this platform.

## 3. Layout manager and container

`NSLayoutManager` (`NSLayoutManager.swift`) answers Cocoa's questions: glyph and character ranges for a rectangle
or a container, line fragment rectangles and their used rectangles, the bounding rectangle of a range, the
rectangles of a selection, the character index and fraction at a point, the location of a glyph, the extra line
fragment after a final newline, and it draws the background and the glyphs of a range. Coordinates are the
container's: origin at the top left, y downward.

- **A glyph index is a UTF-16 character index.** The API keeps Cocoa's two index spaces and its conversion
  methods, and they are the identity. Code that treats the two as different works unchanged.
- **Layout is eager and incremental.** An edit lays out the paragraphs it touches and their neighbours; the rest
  only move. `allowsNonContiguousLayout` is stored and not acted on.
- **Only the first text container is filled.** Text does not flow from one container to the next.
- Lines are made by `TextLayoutEngine` (`TextLayoutEngine.swift`) over the text engine: breaks by the Unicode
  line breaking rules, bidirectional runs in visual order, alignment and justification, paragraph spacing, line
  height limits, indents and tab stops.
- The delegate protocol `NSLayoutManagerDelegate` has no methods.

`NSTextContainer` (`NSTextContainer.swift`) is a rectangle: `size` (`containerSize`), `lineFragmentPadding` (5),
`widthTracksTextView`, `heightTracksTextView`, `maximumNumberOfLines`, `lineBreakMode`. `exclusionPaths` are
kept and not honoured: text does not wrap around a shape.

Limits of layout: right, centre and decimal tab stops act as left stops; the truncating line break modes clip;
there is no hyphenation, no vertical text, no glyph generation or typesetter API (`NSTypesetter`,
`NSGlyphGenerator`), and no temporary attributes.

## 4. The text view

`NSTextView` (`NSTextView.swift`) is a `@Responder` class.

### 4.1 Content and settings

`string`, `textStorage`, `selectedRange` and `selectedRanges` (one range), `typingAttributes`, `font`,
`textColor`, `alignment`, `isEditable`, `isSelectable`, `isRichText`, `isFieldEditor`, `drawsBackground`,
`backgroundColor`, `insertionPointColor`, `textContainerInset`, `minSize`, `maxSize`,
`isVerticallyResizable`, `isHorizontallyResizable`, `sizeToFit()`, `scrollRangeToVisible(_:)`,
`insertText(_:replacementRange:)`, `replaceCharacters(in:with:)`, `setFont(_:range:)`,
`setTextColor(_:range:)`. Turning `isRichText` off gives the whole text one set of attributes. New text views
type in the user font at 12 points.

**`allowsUndo` is false by default**, as in Cocoa: a text view registers undo only when it is set.

### 4.2 Keys and commands

A key press is interpreted into Cocoa's command methods, which the delegate may take first
(`textView(_:doCommandBy:)`). The commands built:

- **Moving and selecting**: left, right, up, down; by word; to the beginning and end of the line (and its left
  and right ends, for bidirectional text), of the paragraph, of the document; page up and down; each with its
  `…AndModifySelection` form where Cocoa has one. Vertical movement keeps its column.
- **Deleting**: backward and forward, by word, to the beginning and end of the line.
- **Inserting**: newline, tab, back-tab, and the forms that ignore the field editor.
- `selectAll(_:)`.

A double click selects a word and a triple click a paragraph; a drag extends by the same unit; Shift-click
extends. Dragging past the edge scrolls. In bidirectional text the caret is drawn split where one position has
two places.

### 4.3 Pasteboard

`cut(_:)`, `copy(_:)`, `paste(_:)` and `delete(_:)`, with their menu validation. **Plain text only**: a copy
writes the string and a paste reads a string and gives it the typing attributes. `pasteAsPlainText(_:)` is the
same as `paste(_:)`. A field editor pastes line breaks as spaces. The selection cannot be dragged, and a text
view takes no drop.

### 4.4 Undo

With `allowsUndo`, edits register with the view's undo manager, which is the window's
([Data between programs](appkit-exchange.md) §9). Typing coalesces: a run of typed characters is one undo, and a
move of the caret, a deletion or another command starts a new one. `undo(_:)` and `redo(_:)` are actions with
menu validation and the action names "Typing", "Cut", "Paste", "Delete", "Replace", "Replace All" and "Set Font".

### 4.5 Find

`performFindPanelAction(_:)` takes the sender's tag as an `NSFindPanelAction`: next, previous, set find string
(Use Selection for Find), replace, replace and find, replace all, replace all in selection, select all. The find
string is the find pasteboard's, which stays inside the process. **There is no built-in find panel**
(`showFindPanel` does nothing); an application provides one and writes the find pasteboard.

### 4.6 Format actions

`changeFont(_:)` (converts the selection's fonts through the font manager), `changeColor(_:)` (takes the colour
panel's colour), `underline(_:)`, `alignLeft(_:)`, `alignCenter(_:)`, `alignRight(_:)`, `alignJustified(_:)`,
the base and text writing-direction actions, and `toggleRuler(_:)`. With no selection they change the typing
attributes.

### 4.7 Delegate and notifications

`NSTextViewDelegate` (on `NSTextDelegate`): `textShouldBeginEditing`, `textShouldEndEditing`,
`textDidBeginEditing`, `textDidChange`, `textDidEndEditing`,
`textView(_:shouldChangeTextIn:replacementString:)`, `textView(_:doCommandBy:)`,
`textView(_:willChangeSelectionFromCharacterRange:toCharacterRange:)`, `textViewDidChangeSelection(_:)`. The
matching notifications are posted.

### 4.8 Services

A text view is a Services requestor for plain text: it offers its selection and takes a service's result in its
place ([Data between programs](appkit-exchange.md) §3).

### 4.9 Limits

- No rich text on the pasteboard, no font or ruler copy and paste (`copyFont`, `copyRuler`).
- No attachments (`NSTextAttachment` is absent), no images in text; `importsGraphics` is stored.
- No spelling or grammar checking, no completion, no data detection, no Quick Look, no link clicking.
- One selected range. `selectedTextAttributes`, `smartInsertDeleteEnabled` and
  `isAutomaticQuoteSubstitutionEnabled` are stored and not acted on.
- No `NSTextInputClient` protocol: input methods reach the view through AppKit's own seam (§10).
- A whole-text view holds its text in memory and lays every paragraph out; there is no viewport layout
  (TextKit 2 is not built).

## 5. The field editor

A text field edits through a field editor: a single-line `NSTextView` made for each editing session and placed
inside the field (`NSTextField.swift`). It differs from Cocoa's shared field editor of the window:

- **The field stays the window's first responder** and hands keys, clicks, the pasteboard actions and undo to
  the editor. `currentEditor()` returns the editor as `AnyObject?`. There is no
  `NSWindow.fieldEditor(_:for:)`.
- Text longer than the field scrolls sideways under the caret.
- A secure field's editor shows bullets and tells an input method the purpose is a password.
- Undo inside a field belongs to the session: ending the edit drops the field's undo actions.

## 6. Fonts

`NSFont` (`NSFont.swift`) is a face at a size: `init?(name:size:)`, `systemFont(ofSize:)`,
`boldSystemFont(ofSize:)`, `userFont(ofSize:)`, `userFixedPitchFont(ofSize:)`, `labelFont(ofSize:)`, the sizes
(system 13, small 11, label 10), `messageFont(ofSize:)`, `controlContentFont(ofSize:)`, `fontName`, `familyName`, `pointSize`, `ascender`,
`descender`, `capHeight`, `xHeight`, `leading`, `isFixedPitch`.

- **The families are the theme's.** "Lucida Grande" is the system font and "Monaco" the fixed-pitch font; the
  theme maps them to free fonts (Noto Sans and DejaVu Sans Mono in the shipped theme) with metric corrections
  ([appearance](appearance.md)). Other installed families are reached through the text engine's fallback, not by
  name.
- **String drawing is SPI**: `advance(of:)`, `lineHeight` and `draw(_:at:color:in:)` on `NSFont`
  (`NSFontDrawing.swift`) serve AppKit's own controls and the shell. The public `NSString` and
  `NSAttributedString` drawing methods are absent.

`NSFontManager` (`NSFontManager.swift`): `shared`, `availableFontFamilies`, `availableFonts`,
`availableMembers(ofFontFamily:)`, `availableFonts(withTraits:)`, `traits(of:)`, `weight(of:)` (5, or 9 for
bold), `font(withFamily:traits:weight:size:)`, the `convert` family (to have or not have a trait, to a size, to
a family, by weight), `selectedFont` and `setSelectedFont(_:isMultiple:)`, and the actions `addFontTrait(_:)`,
`removeFontTrait(_:)`, `modifyFont(_:)` (by the sender's tag) and `orderFrontFontPanel(_:)`. A change is sent as
`changeFont:` up the responder chain; the receiver calls `convert(_:)` on each of its fonts.

Limits: two families, each regular and bold; italic is a slant applied to the upright face; there are no font
descriptors, collections, or a Font menu made by the manager (`fontMenu(_:)`). The font panel is in
[Windows, views and panels](appkit-windows.md) §11.

## 7. Attributes and paragraph styles

The attribute keys AppKit declares: `font`, `paragraphStyle`, `foregroundColor`, `backgroundColor`,
`underlineStyle`, `underlineColor`, `strikethroughStyle`, `strikethroughColor`, `kern`, `ligature`,
`baselineOffset`, `superscript`, `obliqueness`, `expansion`, `link`, `toolTip`, `writingDirection`.

- Honoured by layout and drawing: font, paragraph style, foreground and background colours, underline and
  strikethrough with their colours, kern and baseline offset. Text with a `link` is drawn blue and underlined
  unless it has its own colour and underline; a click does not follow it. `ligature`, `superscript`,
  `obliqueness`, `expansion` and `toolTip` are carried and not acted on.
- **`writingDirection` is one `Int`**, not Cocoa's array of numbers ([text](text.md) §5.3).

`NSParagraphStyle` and `NSMutableParagraphStyle` (`NSParagraphStyle.swift`): alignment, first-line and head
indents, tail indent, line spacing, paragraph spacing before and after, minimum and maximum line height, line
height multiple, line break mode, base writing direction, tab stops (`NSTextTab`) and the default tab interval.
`NSTextAlignment` numbers right as 1 and centre as 2; code uses the names, which are portable, not the numbers.

## 8. Rulers

`NSRulerView` and `NSRulerMarker` (`NSRulerView.swift`) draw the horizontal ruler above a text view, as Jaguar's
text editor has it: a band of pinstripe with a scale in inches (ticks at eighths, quarters, halves and inches,
with numbers), tab-stop markers, the first-line indent and the right indent. Zero is the text's left edge. The
ruler shows the paragraph style of the text view's selection, and `toggleRuler(_:)` shows and hides the band
(`isRulerVisible`). An accessory view sits above the scale.

Limits: markers cannot be dragged or added with the mouse, so the ruler shows a paragraph's style and does not
edit it; a marker is drawn from a shape, not an `NSImage`; inches only (`measurementUnits` is stored); no
vertical ruler.

## 9. Rich Text Format

`NSAttributedString(rtf:)` (and `NSTextStorage(rtf:)`) read RTF data; `rtf(from:)` writes a range
(`NSAttributedStringRTF.swift`). The reader and writer are `OtoRTF` in `otorongo-text` ([text](text.md)); AppKit
maps its attributes: fonts with bold and italic, sizes, foreground and background colours, underline and
strikethrough, and paragraph styles with alignment, indents, spacing and tab stops.

Differences from Cocoa: the methods take and return no document attributes (page size, margins, the view mode
are dropped on reading and not written); there is no RTFD, HTML, Word or other format, and no
`NSAttributedString(data:options:documentAttributes:)`; pictures and other embedded objects are skipped.

## 10. Input methods

Composed input (East Asian input methods, dead keys the keyboard layout does not handle) reaches a text view
through the Wayland text-input protocol, version 3, over a seam of AppKit's own (`TextInputSeam.swift`,
`WaylandClient/TextInput.swift`).

- When a text view or field editor has the keyboard, the window's backend is told the text around the caret, the
  caret's rectangle and the purpose (normal, multi-line or password).
- The input method answers with batches: text to commit, characters to delete around the caret, and a preedit
  string. The view shows the preedit as marked text, underlined, and replaces it with the commit.
- An answer made for a state that has since changed is applied without its deletion.
- Text given to an input method is cut to 4,000 bytes around the caret.

The WindowServer's side, and which input methods run, is in [WindowServer](../desktop/windowserver.md) §7.5. The
`NSTextInputClient` protocol and `NSTextInputContext` are absent: a view of an application's own cannot take
composed input, except by holding a text view.

## 11. Limits

Besides the limits given with each class above:

- The caret's blink period (0.53 s) and the selection's colours when the window is not key are unverified.
- Emoji and other colour glyphs, and fonts outside the theme's two families, are drawn as the text engine can;
  what the engine cannot shape is in [text](text.md).
- Text is not printed and cannot be made into a PDF.
