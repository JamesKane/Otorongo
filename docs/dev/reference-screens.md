<!-- SPDX-License-Identifier: BSD-2-Clause -->
# Reference screens: verifying the look against real Jaguar

Status: reference

This rule applies to every screen Otorongo draws. The reference set is the Guidebook Gallery's
Mac OS X 10.2 collection: <https://guidebookgallery.org/screenshots/macosx102/>.

## 1. Why this exists

A desktop can look "similar to Jaguar" and still be visibly not Jaguar: proportions, gradients, spacing,
type and colour are each a little off. Golden images of one's own renders only prove that the program
keeps drawing *the same thing*. They never prove that the thing is Jaguar. The look of ADE, the earlier
desktop that part of Otorongo's code comes from ([engineering.md §2.3](engineering.md)), is not a
reference for that reason.

**The rule: no screen, window, panel, menu or control is done until it has been compared side by side
with its Guidebook Gallery reference and the differences are either fixed or written down as
deliberate.** Otorongo's own golden images are taken *after* that comparison passes, and from then on
they guard against regressions ([build-and-test.md §7](build-and-test.md)). They are never the reference
themselves.

## 2. How a screen is verified

1. **Map** the screen to its reference(s) in §4. If none exists, see §5.
2. **Reproduce the scene**: the same window, the same content where possible (the Date & Time pane on the
   same tab, the Finder in the same view mode), at 1×, with Aqua Blue, the reference's window size (the
   gallery gives view sizes; System Preferences panes are 623 px wide), and the reference's screen size
   (1024×768 or 800×600).
3. **Compare** with `otorongo-refcheck` ([refcheck/README.md](../../refcheck/README.md),
   [build-and-test.md §6](build-and-test.md)). It shows the reference and the Otorongo render side by
   side, as an overlay and as a difference image. It measures geometry (edges of title bars, controls,
   gaps) where it can, and lists the rectangles that differ.
4. **Judge.** Pixel equality is not expected: fonts differ (Lucida Grande is not shipped), and some
   references come from emulators without Quartz Extreme. The bar, with its figures in
   `refcheck/TOLERANCES.md`:
   - **Geometry exact**: positions, sizes and spacing of chrome and controls match to the pixel at 1×,
     apart from text-width differences caused by the font.
   - **Colour and gradient close**: sampled points on every gradient (buttons, scrollers, title bars,
     menu highlight, pinstripe period and contrast) match within a small ΔE in OKLab. The tolerance is
     recorded in the check.
   - **Nothing extra, nothing missing**: no shadow, border, gloss, icon or label that Jaguar lacks, and
     none that it has left out.
5. **Record** the result in `refcheck/<screen>.md` (`otorongo-refcheck record`): the reference ID, what
   differs, and the deliberate deviations with their reasons (for example "font: substitute; widths
   +3 %"). A screen without a passing record cannot be called done.

   Deliberate deviations are **checked by the tool, not just written down**. A scene recipe lists
   `accepted` regions, each a tight rectangle around one element that cites the part record whose
   Deviations section accepts it. The tool refuses a citation of a record that does not exist. It judges
   each difference separately and accepts it only if the difference lies wholly inside such a region.
   Verdicts are **PASS** (no differences), **PASS with N accepted**, or **FAIL**. Never add an accepted
   region for a difference that no part record accepts: fix the part, or record the deviation on the
   part first, with evidence. The cited part record must document the deviation; its own strict verdict
   may be FAIL.
6. **Freeze** a golden image of the passing render for regression testing.

Every draw-list part (bezels, scrollers, tabs, traffic lights and so on) is verified the same way, by
cropping it from the reference screens where it appears. `Themes/Aqua/PARTS.md` lists every part and its
status, and is generated ([build-and-test.md §8](build-and-test.md)).

## 3. Copyright and handling

- The site's only notice is "Copyright © 2002-2006 Marcin Wichary, unless stated otherwise". The
  screenshots show Apple's software. **They are used as references only.** They are not committed to the
  repository (`.gitignore` excludes them), not shipped, and not traced or sampled into assets. Parts are
  redrawn as vector draw lists from measurements.
- `tools/fetch-references.sh` downloads the set into a local cache
  (`~/.cache/otorongo/reference/macosx102/`, or `OTO_REF_CACHE`) for `otorongo-refcheck`. It fetches
  politely: one request a second, nothing fetched twice, a generic user agent. A file that is not a PNG
  is discarded.
- Measurements taken from the references (metrics, sampled colours) go in `refcheck/metrics-*.md`, from
  which `Themes/Aqua/METRICS.md` is generated, with the reference ID as each figure's source.
  `tools/survey/refpx.py` reads pixels, runs and periods from a reference.

## 4. The catalogue, mapped to Otorongo

Image URLs are `https://guidebookgallery.org/` + the path shown. A multi-view entry's view N is the same
path with its last number replaced by N (`…/macosx102-1-1.png`, `…-1-2.png`, …).
`tools/fetch-references.sh` lists every file, and
[`refcheck/references.tsv`](../../refcheck/references.tsv) records each one's URL, SHA-256, byte size,
real dimensions and fetch date. There are **102 images**, all PNG. Every one is 1× Aqua Blue; there is no
Graphite in the set. Measurements and crop rectangles read from them are in `refcheck/SURVEY-NOTES.md`.

IDs are the gallery's section slugs with the view number.

### 4.1 Startup, login, logout

| Ref ID (views, real size) | Gallery caption | Image path | Otorongo screen |
|---|---|---|---|
| `splash1-1` 1024×768, `splash1-2` 1024×768 | Welcome splash (gray Apple logo, the first Mac OS without the Happy Mac) | `pics/gui/startupshutdown/splash/macosx102-1-1.png` | boot splash (Otorongo's own mark, same layout and spinner) |
| `splash2-1…17`, all 1024×768 | Welcome splash, the 17-frame progress sequence | `pics/gui/startupshutdown/splash/macosx102-2-1.png` | "Starting Otorongo" progress panel |
| `login-1` 1024×768, `login-2` 1024×768, `login-3` 1024×768 | Login screen | `pics/gui/startupshutdown/login/macosx102-1-1.png` | `loginwindow` greeter (list and name/password variants) |
| — | Wrong password: "shakes the login window" (no image) | — | `loginwindow` failure animation |
| `logout` 445×174 | Logout screen | `pics/gui/startupshutdown/logout/macosx102.png` | Log Out confirmation |
| `shutdownwindow-1` 483×178, `shutdownwindow-2` 483×178 | Shutdown window (two separate images, not views) | `pics/gui/startupshutdown/shutdownwindow/macosx102-1-1.png`, `…/macosx102-2-1.png` | Restart / Shut Down dialogs; **the default-button reference** |
| `shuttingdown` 1024×768 | Shutting down | `pics/gui/startupshutdown/shuttingdown/macosx102.png` | shutdown screen |

### 4.2 Desktop, Dock, Finder

| Ref ID (views, real size) | Gallery caption | Image path | Otorongo screen |
|---|---|---|---|
| `empty` 1024×768 (also the gallery's `firstrun`: the same file) | First run / Empty desktop (no Quartz Extreme) | `pics/gui/desktop/empty/macosx102.png` | default desktop: wallpaper, menu bar, Dock, hard-disk icon |
| `full` 1024×768 | Desktop with applications | `pics/gui/desktop/full/macosx102.png` | a full session: window layering, shadows, translucent inactive title bars, **the only open menu in the set**. (Its Address Book window is brushed metal, the excluded style.) |
| `applicationmanager-1` 874×75, `applicationmanager-2` 1000×59 | Dock | `pics/gui/system/managers/applicationmanager/macosx102-1-1.png` | Dock: icons, running triangles, separator, scaling as it fills |
| `filemanager-1…7`, all 643×451 | Finder | `pics/gui/system/managers/filemanager/macosx102-1-1.png` | Finder windows: icon, list and column views, toolbar, status bar, spatial window |
| `trashcan` 643×451 | Trash | `pics/gui/system/features/trashcan/macosx102.png` | Trash window and Dock icon states |
| `search-1` 528×264, `search-2` 643×451 | Find; Search Results (two images) | `pics/gui/system/features/search/macosx102-1-1.png`, `…-2-1.png` | Finder Find window and results (and the starting point for Spotlight's look) |
| `aboutgui` 315×360 | About This Mac | `pics/gui/interface/dialogs/aboutgui/macosx102.png` | About This Computer |
| `tasks-1` 552×457, `tasks-2` 552×649, `tasks-3` 552×649 | Process Listing (three views) | `pics/gui/system/managers/tasks/macosx102-1-1.png` | Activity Monitor (the Jaguar-era Process Viewer layout) |

### 4.3 System Preferences

| Ref ID (views, real size) | Pane | Image path | Otorongo pane |
|---|---|---|---|
| `menu-1` 623×496, `menu-2` 623×404 | Show All | `pics/gui/settings/menu/macosx102-1-1.png` | System Preferences main window |
| `appearance-1` 623×504 | General | `pics/gui/settings/appearance/macosx102-1-1.png` | General (Blue/Graphite, highlight colour, scroll arrows) |
| `appearance-2` 623×451 | Desktop (a separate image, not a view) | `pics/gui/settings/appearance/macosx102-2-1.png` | Desktop |
| `display-1` 623×434, `display-2` 623×434 | Displays | `pics/gui/settings/display/macosx102-1-1.png` | Displays |
| `screensaver-1` 623×450, `screensaver-2` 623×450, `screensaver-3` 623×450 | Screen Effects | `pics/gui/settings/screensaver/macosx102-1-1.png` | Screen Effects |
| `keyboard-1` 623×568, `keyboard-2` 623×568 | Keyboard | `pics/gui/settings/keyboard/macosx102-1-1.png` | Keyboard |
| `mouse` 623×325 | Mouse | `pics/gui/settings/mouse/macosx102.png` | Mouse |
| `timedate-1…4`, all 623×530 | Date & Time | `pics/gui/settings/timedate/macosx102-1-1.png` | Date & Time |
| `international-1…5`, all 623×550 | International | `pics/gui/settings/international/macosx102-1-1.png` | International |
| `accessibility-1…4`, all 623×609 | Universal Access | `pics/gui/settings/accessibility/macosx102-1-1.png` | Universal Access |
| `power-1` 623×460, `power-2` 623×460 | Energy Saver | `pics/gui/settings/power/macosx102-1-1.png` | Energy Saver |

### 4.4 Dialogs and panels

| Ref ID (views, real size) | Gallery caption | Image path | Otorongo |
|---|---|---|---|
| `openfile` 478×396 | Open | `pics/gui/interface/dialogs/openfile/macosx102.png` | `NSOpenPanel` (and the portal file chooser foreign apps get) |
| `font-1` 312×232, `font-2` 312×232 | Font selection (a utility window) | `pics/gui/interface/dialogs/font/macosx102-1-1.png` | `NSFontPanel` |
| `aboutapplication` 312×312 | About application | `pics/gui/interface/dialogs/aboutapplication/macosx102.png` | standard About panel (`orderFrontStandardAboutPanel`) |
| `volume` 175×176 | Volume level | `pics/gui/applications/multimedia/volume/macosx102.png` | volume feedback overlay and the volume menu extra |
| `help` 623×524 | Mac Help | `pics/gui/system/features/help/macosx102.png` | Help Viewer |

### 4.5 Applications

| Ref ID (views, real size) | App | Image path | Otorongo app |
|---|---|---|---|
| `texteditor` 503×496 | TextEdit | `pics/gui/applications/office/texteditor/macosx102.png` | TextEdit |
| `commandprompt` 531×388 | Terminal | `pics/gui/system/utilities/commandprompt/macosx102.png` | Terminal |
| `calculator-1` 210×274, `calculator-2` 374×274, `calculator-3` 534×274 | Calculator (basic, advanced, paper tape) | `pics/gui/applications/office/calculator/macosx102-1-1.png` | Calculator |
| `clock-1` 126×126, `clock-2` 122×123 | Clock (Dock and floating) | `pics/gui/applications/office/clock/macosx102-1-1.png` | menu-bar clock / Dock clock |
| `addressbook-1` 570×299, `addressbook-2` 310×299 | Address Book | `pics/gui/applications/office/addressbook/macosx102-1-1.png` | three-column browser **layout only**: 10.2's Address Book is brushed metal (see `full`) |
| `mail-1` 838×539, `mail-2` 638×539 | Mail | `pics/gui/applications/internet/mail/macosx102-1-1.png` | reference for drawers, toolbar and table styling |
| `mediaplayer` 425×423 | QuickTime Player | `pics/gui/applications/multimedia/mediaplayer/macosx102.png` | Preview/media player chrome (QuickTime Player is **brushed metal**, the excluded style; use it only for layout) |
| `keyboardmap` 448×236 | Key Caps | `pics/gui/applications/accessibility/keyboardmap/macosx102.png` | Key Caps-style keyboard viewer |
| `browser` 860×670 | Internet Explorer 5.2 | `pics/gui/applications/internet/browser/macosx102.png` | how a third-party app in Aqua looked: the target for foreign-app styling |

### 4.6 Installer: AbyssBSD's, not Otorongo's

Otorongo is installed as packages ([packaging.md](packaging.md)) and ships no installer. AbyssBSD's
installer (`installer/` in AbyssBSD's repository, its `docs/system/installer.md`) is built on Otorongo's
AppKit and follows Jaguar's Installer, so the gallery's installer shots are **its** references, kept with
these: `welcome`, `licence-1…3`, `copying-1…6` and `complete` (all 800×600, emulator-rendered, the whole
screen with the window in it). Its refcheck records are in `installer/refcheck/` there.

`copying-1…6` also hold the gallery's only views of the determinate **progress bar** (empty in
`copying-1`, partly filled in the others), which Otorongo uses as crops of that control. **No barber pole
appears in any view**, so the indeterminate progress bar needs a second source (§5).

## 5. Screens with no gallery reference

The gallery has no images of these: sheets, the colour panel, the indeterminate (barber-pole) progress
bar, the Apple menu and contextual menus, the Dock's click-and-hold menu, minimise (genie), ⌘-Tab, Force
Quit, toolbars in customisation mode, and the later features (Exposé, Spotlight). It has only one open
menu (the application menu in `full`), one drawer (`mail-1`), and alert-style dialogs only in `logout`
and `shutdownwindow-*`.

For each one, in this order:

1. **Find a second Jaguar source.** Other Guidebook Gallery sections (the GUIs / Icons pages for Mac OS
   X), Apple's *Aqua Human Interface Guidelines* (2002), and screenshots in period books and reviews.
   Record each source in `refcheck/<screen>.md`.
2. **Capture our own**, from Mac OS X 10.2.8 running on period hardware or in an emulator from a legally
   owned copy. These are kept as local references under the same handling rules (§3).
3. **Compose** from verified parts. Later features have no Jaguar reference by definition, so they are
   built only from parts that already passed §2, in Jaguar's layout conventions, and reviewed against the
   full-desktop reference (`full`) for consistency. A part or screen made this way has the status
   "no-reference route" in `Themes/Aqua/PARTS.md` and in its record.

Some menus do appear inside the `full`, `filemanager` and app references: crop them from there first.

## 6. Rules of the process

- Code and data taken from ADE (draw lists, colour values, golden images) are **candidates to be
  checked**, never references ([engineering.md §2.3](engineering.md)).
- A feature with a visible screen is not complete until the screen is verified against its reference.
- Check translucent parts (shadows, disabled controls, overlays) on a clean background, not drawn over
  the reference: over the reference, translucency counts twice, and a missing overlay goes unnoticed.
  `otorongo-refcheck part` takes `--background reference|white|clear` for this.
- When references disagree (the tab pane's bottom line), keep the majority and record the outlier with
  the readings.
- What looks like a disagreement may not be one: check that two readings measure the same dimension (a
  width in one screenshot against a height in another is not a conflict).
- When two references agree against the render, the part is wrong: fix the part, do not accept the
  difference.
- Rebuild `otorongo-appearance`, `otorongo-appkit`, `otorongo-windowserver`, `otorongo-integration` and
  `otorongo-devtools` before running live scenes. A stale `RefCheckApp` or `WindowServer` binary carries
  an old theme and fails falsely.
- Each part gets a bounded effort. After two passes that do not converge, record the remaining
  deviation as known and move on. A part may ship with a recorded deviation, never with an unrecorded
  one.
