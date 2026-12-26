<!-- SPDX-License-Identifier: BSD-2-Clause -->

# The text libraries

Status: built

Package `otorongo-text` holds everything about text that needs no window: fonts, shaping, glyph drawing, the
Unicode line-breaking and bidirectional algorithms, undo, the base class of attribute values, and RTF. It builds one
shared library, `OtoTextKit`.

The Cocoa text system on top of it (`NSFont`, `NSTextStorage`, `NSLayoutManager`, `NSTextContainer`, `NSTextView`,
`NSParagraphStyle`, `NSFontManager`, the ruler) and the paragraph layout engine (`TextLayoutEngine`) live in AppKit
and are described in [appkit.md](appkit.md). This document says where the line between the two runs.

## 1. Modules

| Module | Visibility | What it is |
|---|---|---|
| `OtoText` | internal (`@_spi(Otorongo)`) | Fonts, shaping with fallback, drawing shaped runs into a `CGContext` |
| `COtoText` | private C | The shim over fontconfig, FreeType, HarfBuzz and cairo-ft. Only opaque handles cross into Swift; no third-party header does. |
| `OtoTextModel` | internal | Line breaking (UAX #14), bidirectional text (UAX #9), and a plain-text editing model. Pure: no fonts, no unsafe code. |
| `OtoUndo` | public, re-exported by AppKit | `UndoManager` |
| `OtoAttributes` | public, re-exported by AppKit | `OtoAttributeValue`, the base class of AppKit's attribute values |
| `OtoRTF` | internal | RTF reader and writer over a neutral document model. Pure bytes: no AppKit, no fonts. |

`OtoTextModel`, `OtoUndo`, `OtoAttributes` and `OtoRTF` are compiled with strict memory safety as an error.

## 2. Fonts

### 2.1 Finding a font

A `Font` is one face of one font file; sizes are given when it is used. It is opened from a path and face index, or
found by `Font.matching(family:weight:italic:exactFamily:)`, which asks fontconfig. Weights are regular and bold.

**A substitute never counts as the family asked for.** fontconfig always returns some font. With `exactFamily`
(the default) the match is accepted only if one of its family names is the name asked for, compared without regard
to case; otherwise the result is nil and the caller falls back knowingly.

`FontLibrary.addDirectory(_:)` makes the fonts in a directory available to matching for this process. `Appearance`
calls it for the theme's `Fonts/` directory, so the system fonts do not have to be installed system-wide.

`Font` is `Hashable` by path and index, and `Sendable`: the C object guards its own shaping state with a lock.

### 2.2 Two FreeType faces per font

Each font holds two `FT_Face`s of the same file: one that HarfBuzz shapes with (its size is set per call) and one
that cairo rasterizes from (cairo sets its own sizes). Sharing one face lets a shape call change the size cairo is
drawing at, which shows as glyphs of the wrong size in unrelated text.

### 2.3 Metrics

`Font.metrics(size:)` returns `unitsPerEm`, `ascent`, `descent`, `leading`, `xHeight`, `capHeight` and
`lineHeight` (ascent + descent + leading, baseline to baseline). Values are unhinted and unrounded. Size is pixels
per em, which is points at scale 1.

x-height and cap height come from the font's OS/2 table. When that table is older than version 2 and has neither
(DejaVu's is), they are measured from the outlines of `x` and `H`.

## 3. Shaping

`Shaper.shape(_:size:fonts:direction:)` turns a string into a `ShapedRun`: glyphs with fractional advances and
offsets, the run's width, and the scalars no font could draw.

- **Advances are fractional and unhinted,** as Quartz and Apple Type Services positioned glyphs. HarfBuzz loads
  glyphs with hinting off. Nothing is rounded to whole pixels during layout.
- **Fallback is by coverage, a whole character at a time.** `fonts` is a chain. Each grapheme cluster goes to the
  first font that has all its scalars, else the first that has its base scalar, else the first font. A base and its
  combining marks, an emoji sequence or a Hangul syllable in jamo is therefore never split across fonts. Joiners and
  variation selectors are not looked up, because fonts' character maps do not list them.
- **Runs of characters from one font are shaped together,** so kerning and ligatures work inside a run. HarfBuzz
  chooses script and language from the text; no OpenType features are set by hand.
- **Missing scalars are reported,** not hidden: `ShapedRun.missing` lists every non-space scalar no font in the
  chain has. They shape as the first font's `.notdef` glyph.
- **A glyph's `cluster` is a UTF-8 byte offset** into the run's text. Clusters are per character, monotone.
- **Runs are cached** by the text's bytes, the size, the font chain and the direction, up to 4,096 entries; a full
  cache is emptied. The key is the bytes and not the `String`, because Swift strings compare by canonical
  equivalence and a precomposed "é" shapes differently from a decomposed one.

`ShapedRun.tracked(_:)` returns the run with letter-spacing added once per spacing unit: after the last glyph of a
cluster and of any zero-advance marks that follow it. Marks stay on their bases, and a ligature is spaced once.
`ShapedRun.positions` gives each glyph's x offset from the run's start.

### 3.1 Direction

| `Shaper.Direction` | Result |
|---|---|
| `.leftToRight` | One run, left to right. |
| `.rightToLeft` | One run, right to left. Its glyphs are in visual order (left to right on the screen) with descending clusters. |
| `.automatic` (the default) | The bidirectional algorithm (§5.2) over the whole string as one line, paragraph direction by its first strong character. Each level run is shaped in its direction and the runs are joined in visual order. Text with nothing right-to-left in it is one left-to-right run and skips the algorithm. |

So a menu title, a label or a window title shaped through the default call is correct for mixed-direction text
without its caller knowing. A caller that has resolved the levels itself, as the paragraph layout engine does,
shapes each piece with an explicit direction.

HarfBuzz mirrors paired characters (a parenthesis) itself in a right-to-left run. A caller must not substitute
mirrored characters as well, or they are mirrored twice.

## 4. Drawing

`CGContext.draw(_:at:rendering:)` draws a shaped run with its baseline starting at a point in user space, in the
context's fill colour. It goes through `CoreGraphics`' backend interface ([coregraphics.md §2.6](coregraphics.md)),
so text takes the context's alpha, clip, soft mask, blend mode and shadow like any other drawing. Glyphs are
rasterized by FreeType through cairo-ft, one draw call per stretch of glyphs from one font.

`TextRendering` chooses how glyphs are rasterized. The default, `.jaguar`, is **grayscale antialiasing with no
hinting**. There is no subpixel (LCD) antialiasing. Hinting, when asked for, is FreeType's slight hinting.

Text is shaped in the user space's units and scaled by the context's matrix, so a window at scale 2 gets glyphs
rasterized at twice the size, not stretched.

## 5. Unicode algorithms

Both live in `OtoTextModel`, are written from Unicode's public specifications, and answer in **UTF-16 offsets**,
because that is what AppKit's ranges count in. Both read scalars, never `Character`s.

### 5.1 Line breaking (UAX #14)

`LineBreaker.opportunities(in:)` returns, for a string, each UTF-16 offset before which a line may break, and
whether the break is mandatory (after a newline, and at the end of the text).

It is a subset of the algorithm, chosen to decide ordinary prose, numbers, punctuation, quotes, hyphens, no-break
characters and Chinese, Japanese and Korean ideographs: rules LB4 to LB13, LB14 to LB19, LB21 to LB25, LB28, LB29,
and LB31 for the rest. Each scalar's class comes from its general category and a few explicit ranges, which the
Swift standard library provides, so no data file is shipped.

Not implemented:

- Hangul syllable rules (LB26, LB27): jamo are treated as ideographs.
- Dictionary-based breaking for Thai, Lao, Khmer and Burmese: they break only at spaces.
- Regional-indicator pairing (LB30a) and emoji modifiers (LB30b).
- The East Asian width distinctions of LB30.

### 5.2 Bidirectional text (UAX #9)

`BidiParagraph(utf16:direction:)` resolves one paragraph. The direction is left-to-right, right-to-left, or
automatic (rules P2 and P3: the first strong character decides; left-to-right if there is none).

| Member | Meaning |
|---|---|
| `paragraphLevel`, `isRightToLeft` | The paragraph's base level. |
| `levels` | The embedding level of each UTF-16 unit. The two halves of a surrogate pair share a value. |
| `isMixed` | False when there is nothing to reorder; callers skip all bidirectional work then. |
| `lineLevels(in:)` | The levels of one line after rule L1 (trailing white space returns to the paragraph level). |
| `visualRuns(in:)` | The line's runs in visual order, left to right, each a range and a level (rule L2). |

`Bidi.mayNeedBidi(_:)` is a fast test for "this text has no right-to-left character or control"; `Bidi.mirror(of:)`
is the mirroring lookup of rule L4; `Bidi.bidiClass(of:)` gives a scalar's class.

Implemented: the paragraph level (P2, P3), explicit levels and isolates (X1 to X10, depth 125), weak types (W1 to
W7), paired brackets (N0, with a stack of 63 and U+2329/U+232A equivalent to U+3008/U+3009), neutrals (N1, N2),
implicit levels (I1, I2), and the line rules L1 and L2. Characters that rule X9 removes (embedding controls and
boundary neutrals) take the level of the character before them.

Not implemented: rule L3 (combining marks after reversal), which shaping handles.

The property data (`BidiData.swift`) is generated by `tools/unicode/gen-bidi-tables.py` from the Unicode Character
Database 18.0.0 (`DerivedBidiClass.txt` with its defaults for unassigned code points, `BidiBrackets.txt`,
`BidiMirroring.txt`). The generated file carries the Unicode licence notice. It is written from the specification alone; no other implementation is consulted.

The implementation passes every case of Unicode's `BidiCharacterTest.txt` and `BidiTest.txt` (levels and visual
order). The committed tests run a deterministic sample of each, made by `tools/unicode/make-bidi-fixtures.py`,
because the full files take seconds.

### 5.3 How layout and editing use the levels

This behaviour is in AppKit (`TextLayoutEngine`, `NSLayoutManager`, `NSTextView`); it is summarised here because it
completes the picture.

- **Layout.** Levels are resolved per paragraph, forced by the paragraph style's `baseWritingDirection` when it is
  not natural. Text is cut at level changes and each piece is shaped in its direction. Lines are filled in logical
  order, then rules L1 and L2 are applied per line. A right-to-left paragraph is laid out from the right: indents
  count from the right edge, natural alignment is right, and `.left` and `.right` mean the screen's sides.
- **Explicit direction on a selection.** The `.writingDirection` attribute becomes embedding or override controls
  in a copy of the paragraph, and the real characters' levels are read back. The attribute's value is one `Int` (0
  left-to-right embedding, 1 right-to-left embedding, 2 and 3 the overrides), not Cocoa's array of numbers.
- **Carets.** Each index has one primary insertion point, where a character of the paragraph's direction would go.
  Where the text changes direction at that index there is also a secondary one, drawn with a small flag towards its
  direction (a split caret). Hit testing uses the same points.
- **Selection.** A selection across a direction change is one rectangle per contiguous stretch on the screen.
- **Keys.** On a line with right-to-left text, Left and Right move by the screen, Option-Left and Option-Right go to
  the next word on the screen, and Command-Left and Command-Right go to the screen's ends of the line. Control-A and
  Control-E stay logical. On a line without right-to-left text all of them behave as in left-to-right text.
- **Justification** widens the gaps that end in a space, for lines of either direction.

## 6. Undo

`UndoManager` (module `OtoUndo`) exists because the toolchain's Foundation has none. Its spelling and behaviour
follow Apple's public documentation of `NSUndoManager`. AppKit's `undoManager` properties return it.

It keeps a stack of undo groups and a stack of redo groups. An action is a closure that puts one change back and,
while it runs, registers its own inverse; that is how redo comes to exist. A group is what one Undo undoes.

Built: `registerUndo(withTarget:handler:)`, `beginUndoGrouping()`, `endUndoGrouping()`, `groupingLevel`,
`groupsByEvent`, `levelsOfUndo`, `undo()`, `redo()`, `undoNestedGroup()`, `canUndo`, `canRedo`, `isUndoing`,
`isRedoing`, `disableUndoRegistration()`, `enableUndoRegistration()`, `isUndoRegistrationEnabled`,
`removeAllActions()`, `removeAllActions(withTarget:)`, `setActionName(_:)`, `undoActionName`, `redoActionName`,
`undoMenuItemTitle`, `redoMenuItemTitle`, `undoMenuTitle(forUndoActionName:)`, `redoMenuTitle(forUndoActionName:)`,
`setActionIsDiscardable(_:)`, `undoActionIsDiscardable`, `redoActionIsDiscardable`, and the eight notifications
(checkpoint, will and did undo, will and did redo, did open, will close and did close a group).

**It uses no run loop.** Apple's manager closes its implicit group at the end of the event loop through a run-loop
observer. Here the application calls `closeEventGroup()` (internal interface) once per event, which closes the
group `groupsByEvent` opened if it is the only one open. AppKit does this after each event it dispatches. A program
that uses `UndoManager` without AppKit's event loop must call it, or use explicit groups.

Deviations from Apple's:

- A nested group, when it closes, merges into its parent. `undoNestedGroup()` therefore undoes the top group of the
  stack and needs no open group.
- `prepare(withInvocationTarget:)` and `registerUndo(withTarget:selector:object:)` do not exist.
- Misuse that Apple answers with an exception (an unbalanced `endUndoGrouping()`, undo with an explicit group open,
  registering outside a group with `groupsByEvent` off) stops the program with a precondition failure.
- Menu titles are English only.
- A target is held weakly; an action whose target is gone is dropped.

## 7. Attributed strings

`NSAttributedString` and `NSMutableAttributedString` are Foundation's own, because a type of Otorongo's cannot take
a name Foundation uses ([overview.md §2.2](overview.md)). Three properties of Foundation's implementation on
FreeBSD and Linux shape everything built on it:

1. **A Swift-defined attribute value crashes it.** Foundation keeps runs in a CoreFoundation array and compares
   neighbouring runs' attribute dictionaries through CoreFoundation. When two *different* instances of a class that
   CoreFoundation has no type for meet, equal or not, the process halts with an illegal instruction. This applies
   to a plain `NSObject` subclass (with or without `isEqual` and `hash`), a Swift struct, and `NSValue(range:)`.
   Numbers, strings, dates, arrays and URLs are safe, and so is the same instance used twice.
2. **A class whose base is CoreFoundation-registered is safe.** A Swift class that subclasses `NSDate` has a
   CoreFoundation type, and the array then honours its `isEqual` and `hash`: equal values coalesce and unequal ones
   do not.
3. **A subclass's primitive methods are not what the derived methods call.** On a subclass of
   `NSMutableAttributedString`, `append`, `insert`, `deleteCharacters`, `addAttribute` and
   `replaceCharacters(in:with:)` with an attributed string do not call the subclass's overrides of the primitives.

What follows from them:

- **`OtoAttributeValue`** (module `OtoAttributes`) is the base class of AppKit's attribute values: `NSFont`,
  `NSColor`, `NSParagraphStyle`, `NSShadow`, `NSTextAttachment` and the like. It derives from an `NSDate` that is
  never used as a date. It is not API. What shows through: `NSFont is NSDate` is true. A value is immutable and is
  its own copy (`copy(with:)` returns `self`), because `NSDate`'s copy would turn a font into a plain date; a
  mutable subclass overrides `copy(with:)` to snapshot itself. A subclass with a designated initialiser of its own
  must restate `NSDate`'s two required initialisers.
- **`NSTextStorage` overrides every mutator,** not only the primitives, and reads attribute dictionaries per key,
  because Foundation's own accessors turn an `NSDate`-based value into a `Date`. This is in AppKit.
- **Known limit:** an application's own class or struct used as an attribute value still crashes when two
  different instances meet in neighbouring runs.

Under Objective-C interoperation the real Foundation's type is used and none of this applies
([overview.md §8](overview.md)).

## 8. RTF

`OtoRTF` reads and writes Rich Text Format from the published specification (1.9.1) only. It works on bytes: a file
is never turned into a `String` before it is understood.

`RTFReader.read(_:)` takes bytes and returns an `RTFDocument`, or throws `RTFError.notRTF` if the bytes do not
start with `{\rtf`. `RTFWriter.write(_:)` takes a document and returns bytes. The document model knows nothing of
AppKit:

| Type | Content |
|---|---|
| `RTFDocument` | `text` as UTF-16 units, `runs`, `paragraphs` |
| `RTFRun` | A UTF-16 range and an `RTFCharacterStyle` |
| `RTFCharacterStyle` | Font name, size, bold, italic, underline, strikethrough, foreground and background colour, baseline offset, direction |
| `RTFParagraph` | A UTF-16 range (including its newline) and an `RTFParagraphStyle` |
| `RTFParagraphStyle` | Alignment (natural, left, right, centre, justified), direction, first-line, left and right indents, space before and after, line height (multiple, minimum, maximum), tab stops (left, right, centre, decimal) |

Lengths are in points (RTF's twips divided by 20, its half-points by 2).

**Read:** the font and colour tables; `\f`, `\fs`, `\b`, `\i`, the underline words, `\strike`, `\cf`, `\cb` and
`\highlight`, `\super`, `\sub`, `\nosupersub`, `\up`, `\dn`, `\plain`; `\pard`, `\ql`, `\qr`, `\qc`, `\qj`, `\li`,
`\fi`, `\ri`, `\sb`, `\sa`, `\sl` with `\slmult`, `\tx` with `\tqr`, `\tqc`, `\tqdec`; `\ltrpar`, `\rtlpar`,
`\pardirnatural`, `\ltrch`, `\rtlch`; text as `\'hh` in Windows-1252 or Mac Roman (`\ansi`, `\mac`, `\ansicpg`),
`\uN` with `\uc`; `\par`, `\line`, `\tab` and the usual symbol words (dashes, quotes, bullet, spaces).

**Skipped without an error:** pictures, headers and footers, fields, lists, tables, the style sheet (a named style
is not applied), document information, and any `\*` destination it does not know.

**Written:** 7-bit ASCII. Windows-1252 characters are written as `\'hh`, everything else as `\uN?`. Character
styles are written as changes from the style before. Each paragraph starts with `\pard` and its own settings, so no
paragraph depends on the one before. Natural alignment and natural direction write no word at all.

`\ql` and `\qr` are the physical left and right edges. Another program may read them as leading and trailing in a
right-to-left paragraph.

AppKit's adapter between `RTFDocument` and attributed text is `NSTextStorage(rtf:)` and
`NSAttributedString.rtf(from:)` ([appkit.md](appkit.md)). The reader is on the storage and not on
`NSAttributedString`, because of §7.

## 9. The plain-text editing model

`OtoTextModel` also holds `TextModel` and `TextLayout`: a pure model of multi-line plain text being edited.

- The text is lines of `Character`s (grapheme clusters), so a caret never lands inside an "é" written as a letter
  and a combining accent. A position is a line and a column in `Character`s. Lines end at LF, CR LF or a lone CR.
- `TextModel` holds the text, an anchor and a caret, and an undo history (`UndoHistory`, 200 edits by default, with
  a saved mark for the dirty state). It offers motions (by character, word, line and document, extending or not),
  word and line ranges, insert, delete backward and forward (by character or word), replace, undo and redo with
  action names, and find (forward or backward, wrapping at both ends, case-insensitive by default).
- `TextLayout` wraps the lines to a width, given a function for each `Character`'s advance: it breaks after the last
  space that fits or, for a word longer than the row, inside it, and maps between positions and (row, x) for
  clicks, the caret and up and down movement.

Its tests include a corpus of scripted edits with expected results (`Tests/OtoTextModelTests/Fixtures/text`).

Nothing in the tree uses it for editing: AppKit's fields and text views edit through `NSTextView` and
`NSTextStorage`. It is the reference model for editing behaviour and is available to a program that wants plain
text editing without AppKit.

## 10. The system fonts

**Noto Sans** (Regular and Bold) takes Lucida Grande's role, and **DejaVu Sans Mono** takes Monaco's. **DejaVu
Sans** (Regular and Bold) is the fallback for glyphs the system font lacks, such as ⌘ and the other menu symbols.

### 10.1 Why a substitute, and what it must match

Lucida Grande and Monaco are Apple's and cannot be redistributed. Jaguar's interface type is Lucida Grande: 14 px
in the menu bar (bold for the application's name), 13 px for window titles, buttons and labels, 11 px for small
labels. Terminal uses Monaco at 10 px.

A substitute must match **widths**, so that layouts measured from the Mac OS X 10.2 references hold, and **cap
height and x-height**, which give a line of text its look. It is a match of metrics and colour, not a lookalike: no
free font reproduces Lucida Grande's letterforms.

### 10.2 The measured facts

Read from the references (ink is luminance below 140 on the light ground):

| Size | Cap-height rows | x-height rows |
|---|---|---|
| Lucida Grande 14 | 10 | 8 |
| Lucida Grande 13 | 9 | 7 |
| Lucida Grande 11 | 8 | 6 |
| Monaco 10 | 8 | 6; pitch 6 px, line 14 px |

So Lucida Grande renders with a cap height of about 0.72 em and an x-height of about 0.53 em.

The comparison renders eleven free sans-serif fonts through `OtoText` and `CoreGraphics`, exactly as Otorongo
draws, and compares their ink widths with nineteen known strings in the references (menu titles, a window title, toolbar and
icon labels):

| Font | Mean width error, regular | Bold | Rows at 14, 13, 11 |
|---|---|---|---|
| **Noto Sans** | **1.4 %** | 2.0 % | identical to Lucida Grande's |
| Inter | 1.9 % | 3.2 % | identical |
| Open Sans | 2.2 % | 1.1 % | x-height one row short at 14 |
| IBM Plex Sans, Cantarell, Liberation Sans | 4.5 to 4.7 % | | |
| DejaVu Sans | 5.1 % | 13.2 % | identical |
| Lato, Droid Sans, Fira Sans | 5.2 to 5.5 % | | |

Noto Sans is within ±5 % on every string and matches the rows exactly at all three sizes. DejaVu Sans, the usual
advice because it shares Lucida's large x-height, has the right proportions but runs 5 to 13 % wide, and its bold is
far wider than Lucida Grande Bold.

For the fixed-pitch role, every candidate keeps Monaco's 6 px pitch at 10 px, so widths cannot separate them.
Monaco's distinctive trait is a very large x-height. None reaches it; DejaVu Sans Mono has the largest x-height and
cap height of the set (0.547 em and 0.729 em).

Caveats that still hold:

- The widths are those of grayscale, unhinted rendering, compared with Jaguar's own rasterizer. Errors of one pixel are
  within the noise of the threshold.
- Stroke weight is judged by eye only. Noto Sans Regular is a touch lighter than Lucida Grande at 11 px.
- Jaguar's Monaco at 10 px is a 1-bit bitmap font; Otorongo's stand-in is antialiased.

Because no substitute matches Lucida Grande's pixels, reference checks mask text and judge it by its placement and
baseline ([../dev/reference-screens.md](../dev/reference-screens.md)).

### 10.3 Where they are

| Files | Place | Licence |
|---|---|---|
| `NotoSans-Regular.ttf`, `NotoSans-Bold.ttf` (static, version 2.015; Latin, Greek, Cyrillic) | the theme's `Fonts/` | OFL-1.1 |
| `DejaVuSansMono.ttf` (2.37) | the theme's `Fonts/` | Bitstream Vera and Arev |
| `DejaVuSans.ttf`, `DejaVuSans-Bold.ttf` | `Themes/Fallback/` in `otorongo-appearance` | Bitstream Vera and Arev |

The licence texts sit beside the files and the fonts are listed in `LICENSES.md`. The theme names a family for each
text role ([appearance.md §6](appearance.md)); `Appearance.fonts(_:bold:)` returns the role's face followed by the
fallbacks, and that chain is what is given to `Shaper.shape`.

AppKit presents these families under Jaguar's names: `NSFont` and `NSFontManager` call the interface family "Lucida
Grande" and the fixed-pitch family "Monaco", and map Helvetica and Courier to them. The theme ships no italic face;
AppKit draws italic as a slant. See [appkit.md](appkit.md).

`tools/fontstudy` holds the measuring tools (`inkwords.py` reads ink from a reference; the SwiftPM tool renders a
candidate font the way Otorongo draws and measures it). They are not part of the build or the tests.

## 11. Limits

Engine:

- No per-script font choice: fallback is by coverage in the order of the chain. Scripts that neither the system
  font nor DejaVu Sans covers (Chinese, Japanese, Korean, most Indic scripts) draw as missing glyphs unless the
  caller adds fonts to the chain.
- No font weights other than regular and bold, no italic matching in the theme's families, no variable fonts.
- No subpixel antialiasing. Whether Jaguar's rasterizer hinted at 10 to 13 px is not settled against the
  references; the default is unhinted.
- No OpenType feature selection, no vertical text.
- Line breaking is a subset (§5.1). There is no word segmentation (UAX #29): AppKit's "word" is a run of letters
  and digits.
- A `CoreText` API over this engine does not exist.

Bidirectional text:

- No Jaguar reference screen shows bidirectional text, so none of it is checked against a reference; the split
  caret's look is not checked against anything.
- Moving by word on the screen is "the next word on the screen" and is not claimed to match Cocoa's word boundaries
  in mixed text. When two indices share the x of a selection's edge, the collapse prefers the index whose natural
  caret it is, not Cocoa's affinity.
- An empty paragraph takes a new base direction only for the typing attributes: layout reads a paragraph's style
  from its first character.
- An Arabic word wider than a whole line is broken between characters and each piece is shaped alone, so joining
  is lost at the break.
- Justification does not space out characters, and a line with a tab is not justified.
- The ruler does not show or set a selection's writing direction. `text-input-v3` is not given right-to-left
  cursor rectangles.

Attributed text and RTF:

- An application's own attribute value class crashes Foundation's attributed string (§7).
- RTF: no tables, lists, pictures, headers, fields, named styles, or character sets other than Windows-1252 and
  Mac Roman; `\rtlsect` is not read; an override direction is written as its embedding.
