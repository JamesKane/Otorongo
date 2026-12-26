<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Appearance: Aqua as data

Status: built

`Appearance` (package `otorongo-appearance`) holds Otorongo's look. The look is **data, not code**: a theme is a
directory of tokens and *draw lists*, and one interpreter turns a draw list into pixels through `CoreGraphics`.
AppKit, the shell and the WindowServer ask `Appearance` to draw *parts* ("the push button's bezel, default, in this
rectangle"). Nothing else paints Aqua.

## 1. Position

The Jaguar look is **the** look. Otorongo ships Aqua, in Blue and in Graphite as Jaguar offered, and treats
faithfulness to Mac OS X 10.2 as a requirement: pixel geometry, gradients, the pinstripe.

The look is data for three reasons. Golden images can hold every part in place. The themes for foreign toolkits are
generated from the same source (§13). And any program that links the kits draws the same parts.

Golden images only hold the line once the line is in the right place, so every part is first verified against real
Jaguar (§5).

**The line is visual, not functional.** Features from later releases (Exposé, a search field with a magnifier, fast
user switching) are welcome, but they are drawn in Jaguar's Aqua vocabulary. Excluded styles:

- **Brushed metal,** the texture that spread from iTunes and QuickTime to the Finder and Safari from 10.3. A window
  that asks for a textured background gets the standard pinstripe window. A textured window is never drawn.
- The **unified grey** title-bar-and-toolbar chrome of 10.5 to 10.9.
- The **flat** styles of 10.10 onward: vibrancy, translucent sidebars, borderless buttons.

When a later feature needs a control Jaguar never drew, the control is designed as a new draw list in Jaguar's
vocabulary. Later artwork is never borrowed. Apple's artwork is never shipped or traced.

One theme ships. The format can carry others, but a second theme is not a goal.

## 2. Layers

| Layer | Content | Format | Who reads it |
|---|---|---|---|
| Tokens | Colours, metrics, parameters, a font family per text role | `Theme.plist` (shared tokens) and `tokens/*.plist` (one file per group of parts) | everything |
| Parts | Title bars, traffic lights, pinstripes, menus, the menu bar, the Dock, buttons, fields, checkboxes, radios, pop-ups, sliders, steppers, scrollers, tabs, lists, progress bars, Finder parts | draw lists, `parts/*.dl` | `Appearance`, in every program that draws |
| Icons and cursors | 48 system, document, Preferences and Dock icons; 18 cursors | draw lists, `icons/*.dl` | `Appearance`; the WindowServer (pointer); the foreign-theme generator |
| Frames | Title bar layout, hit regions, the grow box | Swift, over the parts (`FrameArt`, `FrameMetrics`, §11) | AppKit, the WindowServer |
| Effects | Genie, sheets, Dock magnification, Exposé | compositor code and parameters | the WindowServer ([../desktop/windowserver.md](../desktop/windowserver.md)) |
| Foreign themes | GTK style sheets, an Xcursor theme, a freedesktop icon theme | generated from the layers above | foreign toolkits (§13) |

## 3. The draw-list language

A draw list is a short sequence of declarative instructions over a part's rectangle, parameterised by the theme's
tokens and the part's state. **A theme cannot run code.** There are no variables, loops, calls, scripts or loaded
libraries, and no conditions beyond choosing by state. A list is a formula, never a program. The parser is
`DrawList.swift`; the runner is `Painter.swift`.

### 3.1 Files and lists

A file is UTF-8, read as bytes, with lines ending in LF or CR LF. It holds any number of lists:

```
# a comment
list button
  rect 0 0 w h h/2
  fill vertical stops 0 buttonTop 1 buttonBottom
  when pressed fill #000000/0.1
  stroke buttonBorder 1
  text $label w/2 h/2 center
end
```

- One instruction per line. Words are separated by spaces or tabs; a `"quoted string"` and a parenthesised group
  `( … )` are each one word, so spaces are allowed inside parentheses and nowhere else in an operand.
- A word that begins with `#` and is not a hexadecimal colour starts a comment that runs to the end of the line.
- `list NAME` opens a list and `end` closes it. A name may contain dots (`gadget.close`, `button.small`). A second
  list of the same name, in the same file or another file of the theme, is refused.
- A cursor's list names its hotspot in its header: `list cursor.text hotspot w/2 h/2`. That is the one thing a list
  says that is not drawing.

Every error carries its line number, and the theme does not load.

### 3.2 Coordinates

A list draws in the part's own space: `0 0` is its top-left corner, **y grows down**, and `w` and `h` are its size
in points. The runner sets a flipped matrix on the `CGContext` to get there, so angles are in radians, clockwise on
the screen from 3 o'clock, and text is drawn upright.

### 3.3 Operands

An operand is arithmetic in the manner of CSS `calc()`.

| Form | Meaning |
|---|---|
| `12`, `-1.5`, `.25` | A plain decimal. No exponents, no `inf` or `nan`. |
| `w`, `h` | The part's width and height. |
| `pi` | π. |
| `@name` | A theme metric (`@fontSize`, `@finder.rowHeight`). A list that names a metric the theme lacks refuses the theme at load. |
| `$name` | A parameter: the value the caller passes in `PartState.parameters` (a slider's position), else the theme's parameter of that name, else 0. |
| `textw(size)`, `textw(size, role)` | The width of the part's label at that size in the role's regular face (default role `interface`). |
| `min(a, b)`, `max(a, b)` | The smaller, the larger. |
| `floor(x)` | Rounded down: whole-pixel placement (a slider's ticks). |
| `+ - * /`, unary `-`, `( )` | `*` and `/` bind tighter than `+` and `-`; both groups evaluate left to right. Division by zero gives 0. |

Examples: `w-h/2-3`, `(w - h)/2`, `min(w,h)*0.26`.

### 3.4 Colours

| Form | Meaning |
|---|---|
| `name` | A theme colour token (letters, digits and dots). A list that names a colour the theme lacks refuses the theme at load. |
| `#rrggbb`, `#rrggbb/a` | A literal, with optional alpha 0…1. |
| `rgb(r, g, b)`, `rgba(r, g, b, a)` | A literal in fractions 0…1. |
| `$name` | A colour the caller passes in `PartState.colors` (a traffic light's base); clear if it is not passed. |
| `mix(a, b, t)` | `a` and `b` mixed in OKLCH: lightness and chroma linear, hue the short way round; an achromatic end takes the other's hue. `t` is 0…1. |
| `shift(c, d)` | `d` (−1…1) added to each of red, green and blue, clamped: "a touch darker when pressed". |
| `fade(c, $p)` | `c` with its alpha multiplied by parameter `p`: a sheet's dimming as it slides. |
| `COLOUR/a` | Any colour with its alpha replaced by `a`. |

The functions nest: `mix(rgb(1, 0, 0), white, 0.5)/0.4`. Colours are resolved when the list runs, so the colour
variant (§10) reaches them.

### 3.5 Shapes

A shape instruction sets the *current shape*, which the painting instructions after it use until another shape
replaces it. A painting instruction with no current shape does nothing.

| Instruction | Shape |
|---|---|
| `rect x y w h [radius [top\|bottom\|all]]` | A rectangle, optionally with rounded corners. The radius is limited to half the shorter side. `top` or `bottom` rounds only those two corners. |
| `ellipse x y w h` | The ellipse inscribed in that box. |
| `circle cx cy r` | A circle. |
| `arc cx cy r from to` | An open arc from angle `from` to angle `to`. |
| `path x y  x y …` | A path. The first pair is a move, each later pair a line. Among the pairs, `curve x1 y1 x2 y2 x y` is a cubic curve to `x y`, and `arc cx cy r from to` is a line to the arc's start and then the arc. A final `close` closes the path. |
| `and SHAPE` | Adds one more subpath to the current shape, so one fill, stroke, clip, glow or shadow covers both. |

### 3.6 Paints

| Paint | Meaning |
|---|---|
| a colour | Solid. |
| `vertical stops …` | A gradient from the top to the bottom of the current shape's box. For a circle or an arc the box is the full circle's. |
| `linear x0 y0 x1 y1 stops …` | A gradient along that line. |
| `radial cx cy r stops …` | A radial gradient from the centre out to radius `r`. |
| `radial x0 y0 r0 x1 y1 r1 stops …` | A radial gradient between two circles. |
| `conic cx cy r stops …` | A sweep round the centre. Offsets are fractions of a turn, clockwise from 3 o'clock. Drawn as 360 wedges. |
| `stripes ANGLE W1 C1 W2 C2` | Alternating bands `W1` wide in `C1` and `W2` wide in `C2`. `ANGLE` is a plain number of degrees: at 0 the bands stand side by side, at 90 they are stacked, and any other angle rotates them. Widths are at least 1. |
| `noise SEED ALPHA` | White noise up to `ALPHA`, from a repeating 128 × 128 tile that is the same for the same seed. |
| `dots SPACING RADIUS COLOUR` | A grid of dots, one centred in each `SPACING` square (at least 2). |

`stops` is followed by at least two pairs of an offset (a plain number 0…1) and a colour. Gradients extend beyond
both ends. Gradients interpolate in sRGB.

### 3.7 Instructions

| Instruction | What it does |
|---|---|
| `fill PAINT [evenodd]` | Fills the current shape. The rule is non-zero winding unless `evenodd` is given. |
| `stroke PAINT WIDTH [round] [dash=on,off,…]` | Strokes the current shape, centred on its outline. `round` gives round caps and joins. `dash=` takes lengths in points. |
| `bevel WIDTH LIGHT SHADE` | For a `rect` only: a band `WIDTH` wide in `LIGHT` along the top and left edges and in `SHADE` along the bottom and right. |
| `innershadow COLOUR SIZE [EXTENT]` | Inside the current shape, a gradient from `COLOUR` at the shape's top to clear `SIZE` below it, limited to the top `EXTENT` points (default `SIZE`). |
| `glow COLOUR RADIUS [STRENGTH]` | A blurred copy of the shape's silhouette in `COLOUR`. `STRENGTH` (0…4, default 1) multiplies the colour's alpha. The shape itself is not painted. |
| `shadow COLOUR DX DY BLUR` | The shape's cast shadow: its blurred silhouette in `COLOUR`, moved by `DX DY`. The shape itself is not painted. |
| `rules across FROM EVERY PAINT WIDTH` | Horizontal lines across the shape's box, the first `FROM` below its top, then every `EVERY`: a pinstripe. |
| `rules slant FROM EVERY UNTIL PAINT WIDTH` | 45° lines rising from left to right across the shape's box, starting at x = `FROM`, every `EVERY`, while x is less than `UNTIL`: a progress bar's stripes. |
| `text CONTENT X Y [options]` | Draws text (§3.8). |
| `clip [evenodd]` | Restricts what follows to the current shape, until the enclosing `pop`. |
| `move DX DY` | Translates what follows, until the enclosing `pop`. |
| `rotate RADIANS` | Rotates what follows, clockwise. |
| `scale SX SY` | Scales what follows. |
| `push` … `pop` | Saves and restores the clip, the transform and the blend mode. |
| `layer [shadow COLOUR DX DY BLUR]` … `endlayer` | A transparency layer: what is drawn inside composites as one, and with `shadow` casts one shadow for the whole (an icon's). The offset is in the part's space. |
| `blend MODE` | The blend mode for what follows, until the enclosing `pop`. Modes: `normal`, `sourceatop`, `sourcein`, `sourceout`, `destinationover`, `multiply`, `screen`, `overlay`, `darken`, `lighten`, `plusLighter`, `copy`, `clear`. |

`rules` lines and `bevel` bands are not clipped to a rounded shape by themselves; a list clips first when it needs
that. A `rules` instruction draws at most 10,000 lines. For `glow`, `shadow` and a layer's shadow, the blur is a
Gaussian whose standard deviation is half the given figure.

`push`/`pop` and `layer`/`endlayer` nest, and every list must close what it opens: a list that ends with one open,
or closes the wrong one, is refused.

### 3.8 Text

`text "a string"|$label X Y [options]`. `$label` is the label the caller passes.

| Option | Meaning |
|---|---|
| `left`, `center`, `right` | Which point of the run `X` is. Default `left`. |
| `baseline` | `Y` is the baseline. Without it, `Y` is the line's middle: the run is centred on it by the font's ascent and descent. |
| `bold` | The role's bold face. |
| `upper` | Upper case. |
| `tracking=N` | Letter-spacing in points (a plain number). |
| `size=S` | The size, an operand. Default: the theme's `fontSize`. |
| `color=C` | The colour. Default: the token `bodyText`. |
| `placeholder=C` | When the label is empty and the caller passed a placeholder string, draw that string in `C`. |
| `role=interface\|chrome\|readout\|mono` | Which of the theme's font families (§6). Default `interface`. |
| `halo=C`, `halor=R` | A blurred glow of the run in `C` under it, radius `R` (default 6): a title's sheen, a display's bloom. |
| `ghost="string"\|eights`, `ghostalpha=A` | A faint run under the text, at alpha `A` (default 0.13) of the text's colour: the given string, or the text with every digit an 8 (a display's unlit segments). |

Text is shaped by `OtoText` with the role's font chain, so missing glyphs fall back and mixed-direction labels are
ordered correctly ([text.md §3](text.md)).

### 3.9 States

`when a,b INSTRUCTION` runs the instruction when the part has **any** of the states listed. `unless a,b INSTRUCTION`
runs it when the part has **none** of them. States are separated by commas with no spaces.

| State | Meaning |
|---|---|
| `normal` | None of the others; may be listed with them. |
| `hover` | The pointer is over it. |
| `pressed` | The mouse is down in it. |
| `disabled` | It cannot be used. |
| `focused` | It has the keyboard focus. |
| `selected` | It is the selected item. |
| `active` | It is the active one of its kind. |
| `default` | The default button. |
| `inactive` | Its window is not the key window. |
| `on`, `mixed` | A checkbox's or radio's value. |
| `graphite` | The Graphite variant (§10). |

An unknown state name is refused, so a typing error never silently draws the normal state. `push`, `pop`, `layer`
and `endlayer` cannot be conditional: nesting must not depend on the state.

### 3.10 Control sizes

Regular, small and mini are separate lists with their own metrics, not a scaling: `button`, `button.small`,
`button.mini`. `drawPart` with a size other than regular uses the suffixed list when the theme has one and the
plain list otherwise. Jaguar had regular and small; mini is drawn in the Jaguar style.

## 4. How programs use it

### 4.1 AppKit

Controls never paint Aqua. A button resolves its state (bezel style, highlighted, default, key window, control
size, enabled) and asks `Appearance` to draw the part in that state and rectangle; its title is drawn with the text
system in the theme's font. Window frames are drawn client-side through `FrameArt` (§11), so an AppKit window looks
right under any compositor. See [appkit.md](appkit.md).

AppKit follows the user's colour variant and highlight colour (§10): at launch it reads the preferences, and it
redraws every window when the change notification arrives.

### 4.2 The WindowServer

The WindowServer draws the frames of foreign windows (windows of programs that do not draw their own Aqua frame)
with the same `FrameArt` and `FrameMetrics`, at the output's scale, and uploads the result as textures. It draws the
pointer from the theme's cursor lists, at the hotspot the list names. It does not depend on AppKit.

### 4.3 The shell and tools

The menu bar, the Dock, the Finder's own parts, the login window and the screen lock draw parts directly.
`otorongo-refcheck` draws parts for reference checks, and `otorongo-foreign` draws them into the assets of the
foreign themes.

## 5. Fidelity process

The rule that every screen is verified against the Mac OS X 10.2 references, the procedure, the catalogue and the
handling of the reference images are in [../dev/reference-screens.md](../dev/reference-screens.md). What it means
for the theme:

- **Parts are redrawn from measurements,** as vector draw lists. Reference images are never shipped and never traced
  into assets.
- **Every measured figure is recorded** with the reference it was read from, in
  [`Themes/Aqua/METRICS.md`](../../Themes/Aqua/METRICS.md).
- **Every part has a status** in [`Themes/Aqua/PARTS.md`](../../Themes/Aqua/PARTS.md): *verified* (passes its
  reference check), *verified with deviations* (passes except for recorded, deliberate differences), *no-reference
  route* (drawn from verified parts and secondary sources, because no reference shows it), or *own artwork* (the
  icons). Both files are generated from `refcheck/parts-*.md` and `refcheck/metrics-*.md` by
  `tools/assemble-theme-docs.sh`; edit the sources.
- **A part may ship with a recorded deviation, never with an unrecorded one.**
- **Golden tests freeze each part after it passes its reference check.** `Tests/AppearanceTests/Goldens/<group>.plist`
  lists the renders of a group (part, states, size, label, parameters, width, height) and
  `Goldens/<group>/<name>.png` is the frozen image; a render must match within one level per channel. The groups
  are `chrome`, `controls`, `containers`, `icons` and `graphite`. `OTO_GOLDEN_UPDATE=<group>` rewrites one group.
- **Text is masked** in reference checks and judged by placement and baseline, since no substitute font matches
  Lucida Grande's pixels.

Facts the measurements established, which draw lists and frame code rely on:

- A regular push button is a 21 px body plus a 2 px shadow.
- The traffic lights are 13 × 14 drops in 15 × 15 boxes, with centres 22 px apart.
- The window pinstripe is a soft 4 px wave (`ff ee e6 ee`), not a hairline. Dialogs use a separate panel pinstripe
  (`pinstripe.panel`).
- Jaguar's menus have no frame line.
- A disabled control is the enabled one at about 50 % opacity.
- An inactive title bar is the active profile at 75 %, and its lights are grey.
- A segmented control draws its frame, then its segments, then the dividers, then the labels.
- A window's shadow reaches 14 px at the sides and 23 px below, with none above. The WindowServer draws it.

## 6. Fonts

The theme names a font family for each of four text roles, and ships the fonts:

| Role | For | Aqua's family |
|---|---|---|
| `interface` | Controls, menus, body text | Noto Sans |
| `chrome` | Window titles, the menu bar | Noto Sans |
| `readout` | A display, a clock | Noto Sans |
| `mono` | Fixed pitch | DejaVu Sans Mono |

A role with no family uses the `interface` family. `Appearance.fonts(_:bold:)` returns the role's face followed by
the fallback faces (DejaVu Sans, regular and bold, shipped beside the themes), which supply glyphs the system font
lacks, such as ⌘. The fonts in the theme's `Fonts/` directory are registered with fontconfig for the process when
the theme loads, so they need not be installed.

Why Noto Sans stands in for Lucida Grande and DejaVu Sans Mono for Monaco, with the measurements, is in
[text.md §10](text.md).

## 7. The theme directory

The shipped theme is `Packages/otorongo-appearance/Sources/Appearance/Themes/Aqua`. It is a package resource, copied
into each application bundle's resources by `otorongo-bundle`.

```
Aqua/
  Theme.plist          shared tokens: name, colors, metrics, parameters, fonts, fontSize
  tokens/*.plist       more colors, metrics and parameters, one file per group of parts
  parts/*.dl           draw lists of the parts
  icons/*.dl           draw lists of the icons and cursors
  Fonts/               the fonts the theme ships, with their licences
  Marks/               Otorongo's own mark as PNG, 32 and 256 px
```

| File | Lists |
|---|---|
| `parts/chrome.dl` | Window body, title bars (standard and utility), traffic lights, toolbar button, pinstripes, drawer, sheet, rules, grow box |
| `parts/controls.dl` | Focus rings, buttons, text fields, search field, checkbox, radio, slider, pop-up, stepper, disclosure |
| `parts/containers.dl` | Progress bars, scrollers, segmented control, tabs, group box, list and browser parts, list headers |
| `parts/menus.dl` | Menu body, separator, highlight, check and mixed marks, submenu arrow |
| `parts/outline.dl` | Outline disclosure triangle, sort indicator |
| `parts/shell.dl` | Menu bar, clock, status items, desktop selection, wallpaper, Dock shelf, separator, running mark, badge, label |
| `parts/finder.dl` | Finder toolbar, navigation and view buttons, headers, selection, name field, status bar |
| `icons/finder.dl`, `icons/prefs.dl`, `icons/dock.dl` | Icons (generated, §12) |
| `icons/cursors.dl` | The 18 cursors, named as the `cursor-shape-v1` protocol names them (`cursor.default`, `cursor.text`, …) |

### 7.1 `Theme.plist` and `tokens/`

| Key | Type | Meaning |
|---|---|---|
| `name` | string | The theme's name. Default: the directory's name. |
| `colors` | dictionary of strings | Colour tokens. A value is `#rrggbb[/a]`, `r g b [a]` in fractions, or `mix(a, b, t)` where `a` and `b` are colours or the names of other tokens, in any order of definition. |
| `metrics` | dictionary of numbers | Metric tokens, read by lists as `@name`. |
| `parameters` | dictionary of numbers | Default values for `$name`. |
| `fonts` | dictionary | A family name per role (§6). |
| `fontSize` | number | The default text size. Default 13. |

A file in `tokens/` may hold `colors`, `metrics` and `parameters` only. `Theme.plist` holds the tokens the
legibility check reads and the ones several groups share; a group's own tokens live in its file, so two people can
work on two groups without touching the same file.

### 7.2 What is refused at load

A theme that fails any of these does not load, and the error names the file and, for a draw list, the line:

- a property list that cannot be read, or a value of the wrong type;
- a top-level key that is not one of the six above, or a section in a `tokens/` file that is not one of the three;
- a token defined twice, in any two files;
- a colour value that is not a colour;
- a font role that is not one of the four;
- a draw-list syntax error, or a list defined twice;
- a draw list that names a colour or a metric the theme lacks;
- text that is not legible on its surface.

The legibility floor is a contrast ratio of 4.5 to 1 (WCAG relative luminance, the surface composited over white)
for these pairs, each checked when both tokens exist:

| Text | On |
|---|---|
| `bodyText` | `windowBackground` |
| `titleText` | `titleBarTop`, `titleBarBottom` |
| `menuText` | `menuBackground` |
| `menuTextOnHighlight` | `menuHighlight` |
| `menuBarText` | `menuBarBackground` |
| `fieldText` | `fieldBackground` |

Parameters are not checked: a `$name` nobody supplies is 0, and a `$name` colour nobody supplies is clear.

### 7.3 Loading

There is no compile step. The theme is loaded once per process, on first use: the property lists are read and
every list is parsed, as bytes, into an in-memory model. Parsing is fast enough that generating code from the lists
is not worth a build step.

The theme used is the bundled Aqua, unless the environment variable **`OTO_THEME_DIR`** names a theme directory.
With it set, every program and tool reads that directory, so a theme author edits the source tree, or a private
copy, and sees the result at the next launch without rebuilding. If that theme fails to load, the error is written
to standard error and the bundled Aqua is used: a theme author's mistake does not take the desktop down. A bundled
theme that fails to load stops the program.

Inside an application bundle the resources are looked for in `Contents/Resources` first, then where SwiftPM's
generated accessor looks, so a program runs from an installation with no build tree.

## 8. The interface

All of it is `@_spi(Otorongo)`: for Otorongo's packages, not for applications.

| Declaration | What it does |
|---|---|
| `Appearance.drawPart(_:state:in:context:)` | Draws part `name` in a rectangle of the context's user space (y up). Throws `UnknownPart` if the theme has no such list. |
| `PartState` | What a part is drawn as: `state` (a `DrawState` set, §3.9), `size` (`ControlSize`: regular, small, mini), `label`, `placeholder`, `parameters` (numbers for `$name`), `colors` (colours for `$name`). |
| `Appearance.partNames()` | The parts the theme can draw. |
| `Appearance.hotspot(of:size:)` | A cursor part's hotspot at a size, in the part's own space. |
| `Appearance.fonts(_:bold:)` | The font chain for a text role. |
| `Appearance.color(_:)` | A theme colour as the current variant and highlight colour draw it. |
| `Appearance.theme`, `Appearance.use(_:)` | The theme in use; replace it for this process. |
| `Theme.load(from:)`, `Theme.color(_:)`, `Theme.metric(_:)`, `Theme.partNames` | Load a theme directory; read tokens. |
| `Appearance.bundledTheme(_:)`, `Appearance.defaultThemeDirectory()` | Where the themes are. |
| `Appearance.variant`, `Appearance.followPreference(_:)`, `ColorVariant` | The colour variant (§10). |
| `Appearance.highlight`, `Appearance.followHighlightPreference(_:)`, `HighlightColor` | The highlight colour (§10). |
| `Appearance.mark(points:)` | Otorongo's own mark, which stands where Jaguar shows Apple's (the system menu, the login window). |
| `DrawListFile(parsing:)` | Parse draw-list bytes without a theme. |
| `FrameArt`, `FrameMetrics`, `Art`, `ArtBitmap` | Window frames (§11). |

`drawPart` is safe to call from any thread; the theme, the font chains and the noise tiles are guarded.

## 9. How the runner draws

- A solid fill or stroke is one `CoreGraphics` call. A non-solid fill clips to the shape and covers the clip with
  the paint. A non-solid stroke draws a solid stroke into a transparency layer and paints the paint over it with
  `sourceIn`.
- `glow`, `shadow` and a text `halo` are blurred copies made with `CoreGraphics`' `_drawBlurred`
  ([coregraphics.md §2.6](coregraphics.md)).
- `layer` is `beginTransparencyLayer`, with `setShadow` first when it has a shadow.
- At the end of a list the runner closes anything still open and restores the context, so a list cannot leak a
  clip, a transform or a blend mode into the next.

## 10. Colour variants

**Blue and Graphite** are two variants of the one look, as in Jaguar's General preferences. Graphite is not another
style: it is Blue with its colour taken out.

- The preference is `AppleAquaColorVariant`, Jaguar's key: 1 is Blue, 6 is Graphite. The string "Graphite" is also
  accepted.
- A program draws Blue until it calls `Appearance.followPreference()`. Tests and tools therefore render Blue
  whatever the user chose. AppKit calls it at launch.
- When the user changes it, the General pane posts the distributed notification `AppleAquaColorVariantChanged`
  with the variant's name as its object. Every running AppKit program takes the name from the notification and
  redraws; none re-reads the preferences file.

How a part becomes Graphite: `drawPart` adds the `graphite` state. In that state every colour a list resolves is
treated as follows.

1. A token `name` for which the theme defines `graphite.name` uses that colour outright. (Aqua defines none.)
2. Otherwise the colour, token or literal, is recoloured in OKLCH: if its hue lies between `graphite.hueFrom` and
   `graphite.hueTo` degrees, its chroma is multiplied by `graphite.chroma`. The effect fades out over
   `graphite.feather` degrees beyond each end. Lightness and alpha are kept.
3. A colour the caller passes (`$name`) is left alone.

Aqua's figures (`tokens/graphite.plist`) are chroma 0.16 for hues 205° to 310°, with a 20° feather. Aqua's blues
measure 240° to 265°. Because lightness is kept, the gel, the gradients and the shadows keep their relief; the
result is a cool grey with a faint blue cast. Reds, yellows and greens are outside the range, so the traffic lights
keep their colours. A list can also draw something different with `when graphite`.

Pictures are not recoloured: the lists from `icons/` (icons and cursors) and the `wallpaper` part never get the
`graphite` state.

**Highlight colour.** The preference `AppleHighlightColor` is an index into Blue, Gold, Graphite, Green, Purple,
Red and Silver, with the notification `AppleHighlightColorChanged` (its object is the new index). Only the selection
colours follow it: `Appearance.color` returns the chosen tint for `ctl.selection` and `ctl.textSelection`. Blue is
the theme's own colour.

## 11. Frame art

`FrameArt` and `FrameMetrics` are the one implementation of an Aqua window frame, used by AppKit for its own windows
and by the WindowServer for foreign ones. Placement, hit testing and resizing share one copy of the geometry.

Geometry (`FrameMetrics`, in points, origin top-left, y down):

| Figure | Value |
|---|---|
| Title bar | 23 rows above the client's surface: the top edge, 21 rows of profile, the line under it |
| Side and bottom borders | None. What looks like a border is the shadow. |
| Traffic lights | 15 × 15 boxes at x 8, 30 and 52, y 3 |
| Toolbar button | 20 × 10, 6 down, 9 in from the right |
| Grow box | Grip drawn in a 12 × 12 box at the body's bottom-right corner; the grab area is 15 × 15 |
| Narrowest frame | 75, which still shows the three lights whole |
| Utility window | Title bar 17 rows; lights 11 × 11 at x 7, 25 and 43, y 3 |

`FrameMetrics.region(at:frameSize:)` says what lies at a point: a light, the title bar (dragging moves the
window), the grow box (dragging resizes; Jaguar resizes only from that corner), the content, or outside. The grow
box lies over the content's corner and wins there.

Drawing (`FrameArt`): a title bar is the parts `window.titlebar`, then `gadget.close`, `gadget.minimize` and
`gadget.zoom` in their boxes, then `gadget.pill` if the window has a toolbar button, then `window.title`. A
`FrameArt.Key` holds everything a frame's pixels depend on (width, title, active, the lights' state, scale,
disabled lights, toolbar button, title icon, utility), so callers cache by it. The art is drawn at the output's
scale, so a scale-2 output gets a sharp frame.

Behaviour the frame code implements, as Jaguar has it:

- The lights show their symbols on all three while the pointer is over any one, and the pressed one darkens.
- An inactive window's lights are grey, but with the pointer over them they show in colour with their symbols.
- A light the window's style leaves out of use is drawn grey and is never lit by the pointer.
- The title is centred on the bar. If that would run into the lights it moves right of them. If it still does not
  fit before the right margin it is cut with an ellipsis; if nothing fits, no title is drawn. 8 points are kept
  between the lights and the title and at the right end.
- A title icon, when the window has one, is 16 points square, 3 before the title, and is centred with it.

`Art.canvas` makes a premultiplied BGRA canvas and `ArtBitmap` carries the result; the layout is
`DRM_FORMAT_ARGB8888`, which both the WindowServer's textures and AppKit's buffers take.

## 12. Icons and cursors

**Icons are Otorongo's own artwork.** They are generated from the Tango Icon Library 0.8.90, which is in the public
domain, and are deliberately not Apple's pixels. Their size and placement are verified against the references;
their images are not.

The pipeline:

1. `tools/icons/mapping.tsv` names, for each icon list, the draw-list file it goes in and its Tango source SVG.
2. `svg2dl` (in `otorongo-devtools`) converts an SVG into a draw list of `path`, `fill`, `stroke` and gradient
   instructions. `--grid 1000` writes coordinates as integers under a scale, which keeps the files small and fast
   to parse.
3. `--aqua` adds the Aqua pass: a 45° silhouette drop shadow, a specular gloss over the top half, and a caustic
   glow at the bottom.
4. `tools/icons/build-icons.sh [TANGO_DIR]` runs this for every row and rewrites `icons/finder.dl`,
   `icons/prefs.dl` and `icons/dock.dl`.

Those three files are generated: change the mapping or the Aqua pass, never the files. The script's header gives
the Tango archive's address and SHA-256.

**Cursors** are hand-written original drawings in `icons/cursors.dl`: Jaguar's arrow, I-beam, hands, sizing arrows
and the spinning wait disc. Each list works in a 24-unit grid scaled to the size asked for and names its hotspot.
`Appearance` has no fallback between cursor names: a caller that wants a cursor the theme has no list for
chooses a related one itself.

## 13. Foreign toolkits

The same theme is exported for programs that do not use the kits: a GTK 3 and GTK 4 theme, an Xcursor pointer
theme and a freedesktop icon theme are generated from the parts, cursors and icons by `otorongo-foreign`, with the
byte formats in the `ForeignTheme` library of this package. See
[../desktop/foreign-apps.md](../desktop/foreign-apps.md).

## 14. Open items

- **Graphite is composed, not verified.** No Mac OS X 10.2 reference shows Graphite. Real Jaguar may draw parts
  differently from "Blue with its chroma reduced"; in particular the traffic lights stay coloured here.
- **The highlight tints are composed;** no reference shows each of them.
- **No reference exists** for the barber-pole progress bar, the cursors, the small and mini control sizes, sheets,
  and several pressed and disabled states. Each is listed in `PARTS.md` under the no-reference route.
- **The WindowServer always draws Blue.** It does not follow the colour variant, so a foreign window's frame and the
  pointer are Blue under Graphite. The frame's parts are grey and the lights keep their colours in both variants, so
  the visible difference is small.
- **A running program does not notice a changed theme directory.** The theme is read once; there is no reload
  while running.
- **The default button does not pulse.** The part has a `default` state; the animation is AppKit's
  ([appkit.md](appkit.md)).
- **"Aqua" is Apple's name for its look.** The theme keeps the name as a description of what it reproduces; no
  Apple logo or artwork ships.
- A second theme (Mac OS 9's Platinum has been suggested) is possible in the format and is not planned.
- `tools/icons/build-icons.sh` defaults its scratch directory to `/tmp`; set `SCRATCH` or `TMPDIR`.
