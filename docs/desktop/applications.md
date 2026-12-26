<!-- SPDX-License-Identifier: BSD-2-Clause -->
# The applications

Status: partly built

The applications that come with the desktop: TextEdit, Terminal, Preview, Activity Monitor, System Profiler and
System Preferences. Each follows the program of the same name in Mac OS X 10.2 (Jaguar) as far as it goes. This
document says what each does, the file formats it reads and writes, its menus and settings, and what it leaves
out. It also covers the sample programs and how an application is made into a bundle and installed.

The Finder, the Dock and the menu bar are in [shell.md](shell.md). The bundle format, Launch Services and the
Services menu are in [services.md](services.md). The toolkit the applications are written with is in
[../frameworks/appkit.md](../frameworks/appkit.md).

## 1. The applications

All six are in `Packages/otorongo-apps`. Each is a library (`TextEditCore`, `TerminalCore`, …) that holds the
documents, windows and menus, and an executable of a few lines that sets the application delegate and runs.

| Application | Bundle | Identifier | Installed in |
|---|---|---|---|
| TextEdit | `TextEdit.app` | `com.otorongo.textedit` | `Applications` |
| Terminal | `Terminal.app` | `com.otorongo.terminal` | `Applications` |
| Preview | `Preview.app` | `com.otorongo.preview` | `Applications` |
| Activity Monitor | `Activity Monitor.app` | `com.otorongo.activitymonitor` | `Applications` |
| System Preferences | `SystemPreferences.app` | `com.otorongo.systempreferences` | `Applications` |
| System Profiler | `System Profiler.app` | `com.otorongo.systemprofiler` | `Applications/Utilities` |

Common to all of them:

- **They use the public toolkit**, and menus and windows are built in code. There are no nib files.
- **They parse no command line.** A file reaches an application through Launch Services (`lsd`), which starts the
  bundle with the files, or tells the running application to open them. A program started by hand takes none of
  its arguments for files.
- **No application has an icon of its own.** The Dock and the Finder draw the theme's application icon.
- **Help menus are empty or dimmed.** There is no help system.
- A menu item whose action nothing answers is dimmed. Below, "dimmed" means that.

## 2. TextEdit

A text editor for rich text and plain text. It is a document application (`NSDocument`): each document has a
window, and the close button shows a dot while the document has unsaved changes.

### 2.1 Formats

| Type | Extensions | Read | Written |
|---|---|---|---|
| Rich Text Format (`public.rtf`) | `rtf` | yes | yes |
| Plain text (`public.plain-text`) | `txt`, `text` | yes | yes, as `txt` |

**Plain text, read.** A UTF-8 byte-order mark means UTF-8. A UTF-16 mark means UTF-16 of that byte order. With no
mark, bytes that are valid UTF-8 are UTF-8, and anything else is read as Latin-1, one character a byte. A file
from a Mac of Jaguar's day may be Mac Roman, which no test of the bytes can tell from Latin-1; Latin-1 is the
choice that loses no byte. CR, LF and CRLF line ends all become LF.

**Plain text, written.** Always UTF-8, with no byte-order mark and LF line ends. There is no choice of encoding. A
file read as UTF-16 or Latin-1 is saved as UTF-8.

**Rich text, read.** The reader (`OtoRTF`, [../frameworks/text.md](../frameworks/text.md)) follows the RTF 1.9.1
specification and works on bytes. It reads:

- the font and colour tables;
- character styles: font, size, bold, italic, underline, strike-through, text and background colour, superscript
  and subscript, raised and lowered text;
- paragraph styles: alignment, indents, spacing before and after, line height, tab stops (left, right, centre,
  decimal);
- writing direction, of a paragraph and of a run of characters;
- text in Windows-1252 or Mac Roman, Unicode characters (`\u`), and the named symbols (dashes, bullets, quotes).

It skips, without an error: pictures, headers and footers, fields, lists, tables, the style sheet, the document's
information, embedded objects, and any destination it does not know. Every kind of underline becomes a plain
underline. A file that does not start as RTF does is refused: "The document “*name*” could not be opened."

**Rich text, written.** Seven-bit ASCII. Characters in Windows-1252 are written as `\'hh`, the rest as `\u`. Each
paragraph carries its own settings. A font is written under the name it was given: Helvetica stays Helvetica in
the file, though the theme draws it in its own face. Writing direction is written, for paragraphs and for runs.
What the reader skips is not written, so a file with a picture or a table loses it when saved here.

### 2.2 The window

- A new document is rich text, in Helvetica 12. Plain text is in Monaco 10. Text is black on white.
- The window is 475 × 473 points with its title bar, and can be resized. The text wraps to the window's width;
  there is a vertical scroller only. Windows cascade. The title is the document's name ("Untitled", "Untitled 2").
- **The ruler** shows for rich text only (Format ▸ Show Ruler, ⌘R). It is in inches, with marks for the first-line
  indent, the right indent and the tab stops. The marks cannot be dragged, and tab stops cannot be added with the
  mouse.
- **Above the ruler** are four buttons: align left, centre, justify, align right. The one for the paragraph the
  selection starts in is shown pressed. Jaguar's line-spacing and tab-type controls are not there.
- **Format ▸ Make Plain Text** (⇧⌘T) keeps the characters, puts them all in Monaco 10, hides the ruler and forgets
  the undo history. It does not ask first. The same item then reads **Make Rich Text**, which does the reverse in
  Helvetica 12. The document's file name does not change with its type: a document opened from an `.rtf` file,
  made plain and saved, puts plain text in that `.rtf` file. Save As… gives it a `.txt` name.

### 2.3 Menus

| Menu | Items |
|---|---|
| TextEdit | About TextEdit; Services ▸; Hide TextEdit ⌘H; Hide Others ⌥⌘H; Show All; Quit TextEdit ⌘Q |
| File | New ⌘N; Open… ⌘O; Close ⌘W; Save ⌘S; Save As… ⇧⌘S; Revert to Saved |
| Edit | Undo ⌘Z; Redo ⇧⌘Z; Cut ⌘X; Copy ⌘C; Paste ⌘V; Delete; Select All ⌘A; Find ▸ |
| Edit ▸ Find | Find… ⌘F; Find Next ⌘G; Find Previous ⇧⌘G; Use Selection for Find ⌘E |
| Format ▸ Font | Show Fonts ⌘T; Bold ⌘B; Italic ⌘I; Underline ⌘U; Bigger ⌘+; Smaller ⌘-; Show Colors ⇧⌘C |
| Format ▸ Text | Align Left ⌘{; Center ⌘\|; Justify; Align Right ⌘}; Writing Direction ▸ |
| Format | Show Ruler ⌘R; Make Plain Text / Make Rich Text ⇧⌘T |
| Window | Minimize ⌘M; Zoom |
| Help | TextEdit Help ⌘? (dimmed) |

- **Writing Direction** sets a paragraph's direction (Natural, Left to Right, Right to Left) and the selection's.
- **The Find panel** has Find and Replace fields and the buttons Replace All, Replace, Replace & Find, Previous
  and Next. Searching ignores case, and beeps when nothing is found. There are no options in the panel.
- **Open…** offers `rtf`, `txt` and `text` files. **Save As…** has no pop-up for the format: the format is the
  document's, changed only by Make Plain Text and Make Rich Text.
- **Closing a changed document** asks, in a sheet: "Do you want to save the changes you made in the document
  “*name*”?", with Save, Cancel and Don’t Save. **Quitting** asks about each changed document in turn; Cancel
  stops the quit.
- TextEdit starts with one untitled document. It keeps running when its last window closes. A click on its Dock
  tile then opens an untitled document.

### 2.4 Services

TextEdit **provides** one service, "TextEdit ▸ New Window Containing Selection": the text selected in another
application becomes a new untitled rich-text document. It **uses** services: its Services menu offers what other
applications provide for the selected text. How services are found and called is in [services.md](services.md).

### 2.5 Settings and limits

TextEdit has no settings and no Preferences window. Setting `OTO_TEXTEDIT_TRACE` to a path makes it append a line
to that file for each read, write, close and service call; the tests use it.

Not built: Page Setup and printing; Open Recent; spelling; lists, tables and pictures; Wrap to Page; kerning,
ligature and baseline items; Copy Style and Paste Style; saving automatically; a choice of encoding; dragging the
ruler's marks.

## 3. Terminal

A shell in a window. Each window has one pseudo-terminal and one shell. There are no tabs.

### 3.1 The shell

- The shell is `$SHELL -l` when `SHELL` is an absolute path to a program that can be run, and `/bin/sh -l`
  otherwise. It starts in the home folder.
- The environment adds `TERM=xterm-256color` and `COLORTERM=truecolor`.
- If the shell cannot be started, the window says "could not start a shell:" and why.
- **When the shell ends**, the window stays and shows `[Process completed]`, as Jaguar's did. A preference closes
  it instead (§3.6).
- **Closing a window ends whatever runs in it, without asking.** Quitting does not ask either.
- Closing the last window quits Terminal.

### 3.2 What it emulates

Terminal answers to the name `xterm-256color` and emulates the subset of xterm that full-screen programs use. The
parser is the VT500 state machine; UTF-8 is decoded, and a bad byte becomes U+FFFD.

| Area | Supported |
|---|---|
| Cursor | Movement by every usual sequence, save and restore, origin mode, tab stops (every 8 columns; set and cleared) |
| Editing | Insert and delete characters and lines, erase in line and display, insert mode, scroll up and down, a scroll region, repeat |
| Text styles | Bold, dim, underline, inverse, invisible, strike-through; the 16 colours and their bright forms, 256 colours, direct (24-bit) colour |
| Character sets | DEC special graphics (line drawing) in G0 and G1 |
| Screens | The alternate screen (modes 47, 1047, 1049) |
| Modes | Application cursor keys, autowrap, cursor shown or hidden, bracketed paste |
| Reports | Device status, cursor position, device attributes (a VT100 with the advanced video option) |
| Title | OSC 0 and OSC 2 set the window's title |
| Reset | Soft and full reset |

Left out, and ignored when a program asks: characters two columns wide (every character takes one column),
combining marks, mouse reporting, double-height lines, 132-column mode, reverse video of the whole screen, the
cursor's shape and blinking, window operations, and every OSC but the title (so no clipboard access and no colour
queries). Italic and blink are remembered and not drawn. The bell is counted and neither heard nor seen.

Limits: 32 parameters in a control sequence, 4,096 bytes in an OSC string.

### 3.3 The window

- A new window is 80 columns by 24 rows. Resizing the window resizes the screen and tells the pseudo-terminal.
- The font is the fixed-pitch user font at 10 points (Monaco). Text is black on white. Neither can be changed.
- The cursor is a grey block while the window has the keyboard and an outline when it does not. It does not blink.
- The title is what the program set, or else "Terminal — " and the terminal device's name.
- **Scrollback** keeps 10,000 lines of the main screen. The alternate screen keeps none. The view follows new
  output while it is at the bottom, and stays where it is when scrolled up.

### 3.4 Keys, selection and the pasteboard

- Text is sent as UTF-8. Control with a letter sends the control character.
- **Option is Meta**: it sends ESC before the key. This cannot be turned off, so Option does not type accented
  characters in Terminal.
- Arrow keys, Home, End, Insert, Delete, Page Up, Page Down and F1–F12 send xterm's sequences, with xterm's forms
  for modifiers. Backspace sends DEL; Control-Backspace sends BS.
- ⌘ chords stay with Terminal's menus.
- **Selecting.** A drag selects text across the screen and the scrollback. A double click selects a word (letters,
  digits and the characters of paths and addresses); a triple click, the line. Typing clears the selection and
  scrolls to the bottom. There is no Shift-click to extend, no rectangular selection, and a drag past the window's
  edge does not scroll.
- **Copy** puts plain text on the pasteboard, without the spaces at the ends of lines; a line the terminal wrapped
  is one line.
- **Paste** sends the pasteboard's text with line ends as carriage returns. When the program has asked for
  bracketed paste, the text is marked as pasted, and any end mark inside it is removed.
- Terminal uses services: the selection can be sent to one, and text a service returns is typed in.

### 3.5 Menus and the inspector

| Menu | Items |
|---|---|
| Terminal | About Terminal; Preferences… ⌘,; Services ▸; Hide Terminal ⌘H; Hide Others ⌥⌘H; Show All; Quit Terminal ⌘Q |
| Shell | New Shell ⌘N; Close Window ⌘W |
| Edit | Copy ⌘C; Paste ⌘V; Select All ⌘A |
| Scrollback | Clear Scrollback ⌘K |
| Window | Minimize ⌘M; Zoom; Show Info ⌘I; Bring All to Front (dimmed) |
| Help | Terminal Help ⌘? (dimmed) |

**Show Info** opens the Terminal Inspector, a floating panel about the front Terminal window. A pop-up chooses
one of seven panes. The inspector changes only what the emulator can change; the rest is shown, and what is not
built is shown dimmed.

| Pane | Shows | Can change |
|---|---|---|
| Shell | The shell, its arguments, folder, terminal device, and whether it runs or how it ended | |
| Processes | The shell's process ID | |
| Emulation | Terminal type, title, bell count, and the state of the modes | |
| Buffer | Lines kept and lines held | The number of lines kept (0 to 1,000,000); Clear Buffer |
| Display | Font, size, cell size, cursor | |
| Color | Text and background colours, the palette | |
| Window | Columns and rows | Columns (20 to 300) and rows (4 to 120), with Set Size |

A change in the inspector is for that window only and is not kept.

### 3.6 Preferences

Terminal ▸ Preferences… opens one window. Each change is saved at once, in Terminal's preference domain, and
applies to windows opened afterwards.

| Setting | Key | Values | Default |
|---|---|---|---|
| On startup: open a shell window, or execute a command | `OtoTerminalStartup` | `shell`, `command` | `shell` |
| The command | `OtoTerminalStartupCommand` | text | empty |
| When the shell exits | `OtoTerminalExitBehavior` | `keepOpen`, `close`, `closeIfClean` | `keepOpen` |
| New windows: columns | `OtoTerminalColumns` | 20 to 300 | 80 |
| New windows: rows | `OtoTerminalRows` | 4 to 120 | 24 |
| Scrollback lines | `OtoTerminalScrollbackLines` | 0 to 1,000,000 | 10,000 |

The command is split at spaces and tabs, with no quoting: a command that needs quoting belongs in a script. It
runs in place of the shell in every new window.

### 3.7 Limits

Not built: a File menu (saving and opening `.term` files, saving the text, printing); a Font menu and any choice
of font or colours; Find; sending a break or a reset from a menu; a window title set by the person; asking before
a window with a running program closes; tabs.

## 4. Preview

A picture viewer. It never writes a file.

### 4.1 Formats

| Format | Extensions | What is read |
|---|---|---|
| PNG | `png` | Everything |
| JPEG | `jpg`, `jpeg` | Everything; shown as stored (the EXIF orientation is not applied) |
| GIF | `gif` | The first picture only; no animation |
| TIFF | `tif`, `tiff` | The first image of a baseline TIFF: 1, 2, 4 or 8 bits of grey or palette, or 8-bit RGB with or without alpha; uncompressed, PackBits or LZW; in strips |

- The format is told from the file's first bytes, not from its name.
- A picture of more than 100,000,000 pixels is refused, as is a damaged file: "The document “*name*” could not be
  opened."
- TIFF files in tiles, with 16-bit samples, in separate planes, or with JPEG, Deflate or fax compression are not
  read.
- PDF is not read.

### 4.2 The window

- The window opens at the picture's size, or smaller when the picture would not fit in 900 × 640 points; a
  picture is never enlarged to fill it. The picture is centred on a grey background, with scrollers when needed.
- **Zoom** goes by steps: 5, 10, 25, 50, 75, 100, 150, 200, 300, 400, 800 and 1600 percent. Zoom to Fit fits the
  window and does not go above 100 percent.
- **Rotate** turns the view by quarter turns. It changes only what is shown: nothing is saved, and the turn is
  forgotten when the window closes.
- The window does not change size on zoom or rotation.

### 4.3 Menus

| Menu | Items |
|---|---|
| Preview | About Preview; Hide Preview ⌘H; Hide Others ⌥⌘H; Show All; Quit Preview ⌘Q |
| File | Open… ⌘O; Close ⌘W |
| Edit | Copy ⌘C (dimmed); Select All ⌘A (dimmed) |
| View | Actual Size ⌘0; Zoom In ⌘+; Zoom Out ⌘-; Zoom to Fit ⌘9 |
| Tools | Rotate Left ⌘L; Rotate Right ⌘R |
| Window | Minimize ⌘M; Zoom |

Started with no file, Preview shows no window: File ▸ Open… is the way in. It keeps running when its last window
closes. It has no settings.

### 4.4 Limits

Not built: PDF; more than one page or picture in a document; thumbnails; copying the picture; saving, exporting
or converting; printing; flipping; applying a JPEG's orientation.

## 5. Activity Monitor

The list of running processes, after Jaguar's Process Viewer. Its window is titled "Process Listing".

### 5.1 The window

- **Find** filters the list as it is typed, by process name or user name, ignoring case.
- **Show** chooses All Processes, My Processes, Other Users’ Processes, Active Processes (using any processor
  time) or Inactive Processes. Jaguar's reference shows only the first; the others are Otorongo's.
- **The table** has the columns Name, User, Status, % CPU and % Memory. A click on a header sorts by it. One row
  can be selected, and stays selected as the list is sampled again. There is no process ID column: the ID is
  under More Info.
- **Status** is Running, Stopped or Zombie. A sleeping process shows as Running.
- **% CPU** is the processor time used since the last sample over the time passed. 100 is one whole processor, so
  a process on several can show more. **% Memory** is the resident size over the machine's memory.
- Under the table are the count of processes shown and **Sample every *n* seconds** (1 to 3,600; 20 at first).
  The interval is not remembered.
- **More Info** opens the lower part, with two tabs about the selected process. *Process ID* gives the process,
  parent, process group and saved user IDs. *Statistics* gives the total processor time and the virtual and
  resident sizes.

At most 4,096 processes are read. On FreeBSD the facts come from `sysctl` (`kern.proc.proc`); on Linux from
`/proc`.

### 5.2 Quitting a process

Process ▸ Quit Process… (⌘K) sends the selected process `SIGTERM`, which asks it to quit. Force Quit Process…
(⌥⌘K) sends `SIGKILL`, which it cannot refuse. Each asks first.

- Process 1 and Activity Monitor itself cannot be chosen: "That process can’t be quit from here."
- A process that belongs to someone else is refused by the system: "You don’t have permission to quit that
  process." Activity Monitor never asks for more rights.

### 5.3 Menus

| Menu | Items |
|---|---|
| Activity Monitor | About Activity Monitor; Hide Activity Monitor ⌘H; Hide Others ⌥⌘H; Show All; Quit Activity Monitor ⌘Q |
| Process | Sample Now ⌘R; Quit Process… ⌘K; Force Quit Process… ⌥⌘K |
| Window | Minimize ⌘M; Process Listing ⌘1 |

Closing the window quits Activity Monitor. It has no settings.

### 5.4 Limits

Not built: graphs of processor, memory, disk and network use; a meter in the Dock tile; the process tree; a
process's open files and threads; sampling a process; finer states than the three.

## 6. System Profiler

A report of the machine, after Jaguar's Apple System Profiler. About This Computer's More Info… button opens it
([shell.md §3.3](shell.md)).

### 6.1 The report

One window with two tabs, each an outline of items and values. The facts are gathered on another thread; until
they arrive a tab says "Gathering information…". **A fact the system does not give is left out**, never shown
blank or as zero.

| Tab | Group | What it lists | Source on FreeBSD |
|---|---|---|---|
| System Profile | Hardware Overview | Maker, model, firmware version, processor, number of processors, speed, memory, architecture | `kenv` (SMBIOS), `sysctl` |
| | Software Overview | System version, kernel, kernel configuration, computer name, time since boot | `sysctl` |
| | Network Overview | Each interface: up or down, hardware address, IPv4 and IPv6 addresses | `getifaddrs` |
| Devices and Volumes | Device Tree | The tree of devices and their drivers; USB devices are under their controllers | `devinfo` |
| | PCI | Each device: vendor, device, class, IDs, address, driver | `pciconf -lv` |
| | Disks | Each disk, its size, and its partitions with type and label | `sysctl kern.geom.conftxt` |
| | Volumes | Mounted file systems: type, source, capacity, space available | the mount table |

- `devinfo` and `pciconf` are run from `/usr/sbin` only, never by a search of the path, and no other program is
  run.
- **On Linux** only Network Overview and Volumes appear: the other groups come from FreeBSD's interfaces.
- Pseudo file systems and empty drives are left out.

### 6.2 Menus

| Menu | Items |
|---|---|
| System Profiler | About System Profiler; Hide System Profiler ⌘H; Hide Others ⌥⌘H; Show All; Quit System Profiler ⌘Q |
| File | Close ⌘W |
| Edit | Copy ⌘C |
| Commands | Refresh ⌘R |
| Window | Minimize ⌘M; System Profiler ⌘1 |

**Copy** puts the selected rows on the pasteboard as text, each with everything under it, indented by level. With
nothing selected it copies the whole tab. Closing the window quits the application. It has no settings.
`OTO_PROFILER_TRACE`, set to a path, records which groups were shown, for the tests.

### 6.3 Limits

Not built: saving or printing a report; Jaguar's other tabs (Frameworks, Extensions, Applications, Logs). No
reference screen of Jaguar's profiler exists, so the window is composed from the toolkit's verified parts.

## 7. System Preferences

One window that shows all the preference panes, or one of them.

### 7.1 The window

- **Show All** lays the panes out as icons in four groups: Personal, Hardware, Internet & Network, System. A
  click on an icon shows that pane; the window takes the pane's height and its name as title. View ▸ Show All
  Preferences (⌘L) and the toolbar's Show All go back.
- **The toolbar** holds Show All and four panes: Displays, Sound, Network and Startup Disk. It cannot be changed.
- The window is 595 points wide and cannot be resized. Closing it quits System Preferences.
- A pane can open another: Energy Saver's Screen Effects… button, for instance.
- **Menus:** System Preferences (About, Hide ⌘H, Hide Others ⌥⌘H, Show All, Quit ⌘Q); Edit (Cut, Copy, Paste,
  Select All); View (Show All Preferences ⌘L); Window (Minimize ⌘M, Close ⌘W).
- There is no way to open a named pane from outside, and the application remembers nothing about itself (not the
  last pane, not the window's place).
- `OTO_PREFS_TRACE`, set to a path, records each pane shown, for the tests.

Classic has no pane: running Mac OS 9 programs is not a goal ([../overview/vision.md](../overview/vision.md)).

### 7.2 The pane framework

`PrefPaneKit` is the library a pane is written against. Its shape is that of Apple's PreferencePanes framework.

- **`NSPreferencePane`** is the class a pane subclasses. A pane overrides `loadMainView()` to build its view (595
  points wide), and may override `mainViewDidLoad()`, `willSelect()`, `didSelect()`, `willUnselect()`,
  `didUnselect()` and `unlockedDidChange()`. `isUnlocked` says whether the padlock is open. `openPane` asks the
  window to show another pane by its identifier.
- **`PaneDescriptor`** names a pane: identifier, title, group, icon (a theme icon; three panes have none) and a
  closure that makes it. **`PaneRegistry`** is the ordered list of descriptors; `register` replaces the one with
  the same identifier or adds one.
- **`PreferenceStore`** is a small wrapper over `UserDefaults` for typed values, on the standard domain or a named
  one.
- **`PaneCanvas`** places controls by the coordinates of a reference screen.

When a pane is chosen, the window calls, in order: the old pane's `willUnselect()`; the new pane's `willSelect()`,
`loadMainView()` and `mainViewDidLoad()`; then, once the new view is shown, the old pane's `didUnselect()` and the
new pane's `didSelect()`. **A pane is made anew each time it is chosen** and holds no state of its own between
visits.

**Where settings are kept.** A preference domain is one property list, `<domain>.plist`, in `$XDG_CONFIG_HOME` or
`~/.config`. A control saves its value as soon as it changes; only Date & Time has a Save button. The `defaults`
tool ([../man/defaults.1](../man/defaults.1)) reads and writes the same files.

Not built: panes as `.prefPane` bundles, and panes from other makers. All 24 panes are compiled into System
Preferences and run in its process. The design is for a pane to be a bundle loaded into a process of its own, so
that a pane's crash cannot take the window with it; the pane class is already the shape that needs.

### 7.3 The padlock

Settings that change the system for everyone are behind a padlock. **Date & Time** and **Sharing** have one.

- The lock is shut each time a pane is shown. Shut, the pane's system controls are dimmed.
- A click on the lock asks, in a sheet, for an administrator's name and password. An administrator is root or a
  member of the group `wheel`.
- The name and password go to `settings-helper`, a root process, over its socket
  (`/var/run/otorongo/settings-helper.sock`). The helper checks the password through PAM and answers with a key of
  32 random bytes. The byte copies of the password are wiped as soon as it is sent; the string the sheet's text field holds is not ([session.md §12](session.md)).
- The key is what opens the lock: each change the pane then asks for carries it. **Being an administrator is not
  enough**: the helper refuses a change without a key, so a program running as an administrator cannot change
  the system without the person typing a password.
- The helper ties the key to the user and the process that asked. The key lives in memory only, in the pane.
  Leaving the pane, clicking the lock shut, or restarting the helper ends it.
- A wrong password takes at least a second to refuse. The refusals read "The name or the password is not right.
  Try again." and "*name* is not an administrator of this computer."

What the helper can be asked to do is a closed list, never a command line: set the clock, set the time zone, set
the computer's name, and turn Remote Login on or off. The helper is described in
[session.md §9](session.md), and the rules every root helper follows in [services.md §6](services.md).

### 7.4 The panes

A setting has an effect only when something reads it. The table says, for each pane, what takes effect; "kept
only" means the choice is saved and nothing reads it yet. Unless a domain is named, a setting is saved in System
Preferences' standard domain.

**Personal**

| Pane | What takes effect | Kept only, or not built |
|---|---|---|
| Desktop | Nothing | The collection, the folder chosen, and the changing of pictures are kept only. The desktop shows the theme's picture |
| Dock | Everything, at once: size, magnification and its size, position (left, bottom, right), the minimise effect (genie or scale), the hop of a starting application, hiding | |
| General | Appearance (Blue or Graphite) and Highlight Color, at once in every running application | Scroll arrow placement, the click in a scroll bar, the numbers of recent items, and font smoothing are kept only. Highlight Color's "Other…" opens no colour picker |
| International | Nothing | Languages, region, date, time and number formats, and the keyboard layouts are kept only. No application's menus, dates or numbers change. The Edit… and Options… buttons do nothing |
| Login Items | Nothing | The list is kept only: the session does not start the items |
| My Account | Shows the name and short name from the account database | Changing the password, name or picture is not built |
| Screen Effects | The idle time, the password choice and the four hot corners (see below) | The effects themselves are not built: the list of effects, Configure and Test do nothing |

- **Dock** settings are in the domain `org.otorongo.dock` (keys `tilesize`, `magnification`, `largesize`,
  `orientation`, `mineffect`, `launchanim`, `autohide`). The pane also posts the distributed notification
  `org.otorongo.dock.prefchanged`, which the Dock follows ([shell.md §4.10](shell.md)).
- **General** saves `AppleAquaColorVariant` (1 for Blue, 6 for Graphite) and `AppleHighlightColor` (0 to 7), and
  posts `AppleAquaColorVariantChanged` and `AppleHighlightColorChanged`. Every running application redraws its
  windows on hearing them ([../frameworks/appearance.md](../frameworks/appearance.md)).
- **Screen Effects** settings are in the domain `org.otorongo.screensaver`: `idleTime` (seconds; 0 for never),
  `askForPassword` (0 or 1), and `cornerTopLeft`, `cornerTopRight`, `cornerBottomLeft`, `cornerBottomRight` (0 for
  nothing, 1 to start the effect, 2 to hold it off). There being no effects, **what starts is the screen lock, and
  only when the password is asked for**. The menu bar's process watches the idle time
  ([shell.md §3.8](shell.md)); the WindowServer watches the corners ([windowserver.md §6.2](windowserver.md)). A corner
  value of 3, set by hand with `defaults`, shows all windows (Exposé); the pane does not offer it. The pane reads
  any value above 2 as 2, and writes all four corners back with its next change, so a corner set to 3 by hand is
  lost when anything in the pane is changed.

**Hardware**

| Pane | What takes effect | Kept only, or not built |
|---|---|---|
| CDs & DVDs | Nothing | The three choices are kept only; nothing reads discs |
| ColorSync | Nothing | The default profile is kept only; there is no colour matching |
| Displays | Nothing | Shows the current resolution as the only choice. Colours, profile and "show in menu bar" are kept only. The display's mode cannot be changed. Calibrate does nothing |
| Energy Saver | Nothing | The sleep times and options are kept only; there is no power control. Its padlock is a picture and locks nothing |
| Keyboard | Nothing | Key repeat rate, the delay, and full keyboard access are kept only. Keys repeat at the WindowServer's rate |
| Mouse | Nothing | Tracking speed and double-click speed are kept only |
| Sound | Nothing | Output volume and Mute are kept only, and do not change the sound. Alert sounds, the choice of device, and input are not built |

The keyboard layout is the WindowServer's, from `XKBLayout`, `XKBVariant` and `XKBOptions` in its own domain
([windowserver.md §7.2](windowserver.md)); no pane sets it. The volume that works is the menu bar's
([shell.md §3.7](shell.md)).

**Internet & Network**

| Pane | What takes effect | Kept only, or not built |
|---|---|---|
| Internet | Nothing | The e-mail address and home page are kept only. iTools and iDisk are Apple's services and are not offered |
| Network | Shows the network interfaces by name and kind | Nothing can be changed. No addresses are shown |
| QuickTime | Nothing | Two choices are kept only; there is no media player |
| Sharing | **Computer Name** and **Remote Login**, behind the padlock | No other service |

- **Computer Name** is set now and for later starts. A name must be letters, digits and hyphens.
- **Remote Login** turns the secure shell server (`sshd`) on or off, now and for later starts. On, the pane shows
  how to log in from another computer and the fingerprint of the machine's key. If the server cannot be started
  or stopped, the setting is put back and the pane says so.
- On Linux the computer's name is set until the next restart only, and Remote Login is refused.

**System**

| Pane | What takes effect | Kept only, or not built |
|---|---|---|
| Accounts | Shows the current user: name, short name, user ID, home, shell, and whether an administrator | Only the current user is listed. Making, changing and removing accounts are not built |
| Date & Time | **The date, the time and the time zone**, behind the padlock | Network time and every Menu Bar Clock choice are kept only. Set Time Now does nothing |
| Software Update | Nothing | There is no update service, and the pane uses no network |
| Speech | Nothing | Voice and rate are kept only; nothing speaks or listens |
| Startup Disk | Nothing | The choice is kept only. Restart… is dimmed |
| Universal Access | Nothing | Zoom, contrast, grey scale, screen flash, Sticky Keys, Slow Keys and Mouse Keys are kept only. The shortcuts the pane lists are not registered |

- **Date & Time.** The date and time are edited on the calendar and in the time field, and set by Save. The time
  zone is chosen from a list of 39 cities and set as soon as it is chosen. The map is a picture and cannot be
  clicked. The pane's clock shows the time it was opened or last edited; it does not run.
- The time zone is set by pointing `/etc/localtime` at the zone's file. The clock is set with `clock_settime`.

### 7.5 Limits

- Most panes keep choices that nothing reads (§7.4). A pane is there because Jaguar had it; a control is live
  only where the table says so.
- Date & Time shows no message: a refused or failed Save looks like a successful one.
- A change in Sharing or Date & Time is sent on the main thread, so the window does not answer until the helper
  has (up to a minute for Remote Login).
- The Date & Time zone list shows its first city when the system's zone is not one of the 39.
- A key left open by leaving a pane stays in the helper until it holds 32 newer ones or restarts.
- The 15 panes without a Jaguar reference screen are composed: Desktop, Dock, My Account, Accounts, Login Items,
  Sound, Network, Sharing, Software Update, Startup Disk, CDs & DVDs, ColorSync, Internet, QuickTime and Speech.
  The menus, the padlock's picture and the password sheet's words are Otorongo's own too.
- Universal Access's key names follow Jaguar's from memory and are not verified.

## 8. Samples and development tools

**The samples** are four small applications in `Packages/otorongo-samples`. They use only public AppKit that
existed in Mac OS X 10.2, and the same sources build against Apple's AppKit on a Mac. That is their purpose: they
test that code written for one builds for the other. They are not installed.

| Sample | What it shows |
|---|---|
| CurrencyConverter | A form built in code: fields, a default button, a controller object |
| Tally | A document application: an `NSDocument` subclass, a table, undo, and its own `.tally` file type (JSON) |
| Scribble | Drawing with CoreGraphics in a view, the mouse, undo, and files and text dropped on the view |
| TextTools | A provider of services (Make Uppercase, Make Lowercase, Sort Lines, Count Words) and a Dock menu |

The differences between the two toolkits that the samples meet are listed in the package's `README.md` and in
[../guide/coming-from-cocoa.md](../guide/coming-from-cocoa.md).

**Development tools** in `Packages/otorongo-apps` are not installed either. The `oto-*scene` programs show one
application's window with fixed contents, for comparing with a reference screen
([../dev/reference-screens.md](../dev/reference-screens.md)). `oto-terminalsmoke` and `oto-servicessmoke` are run
by the scripts in `tools/smoke` ([../dev/build-and-test.md](../dev/build-and-test.md)).

## 9. Making and installing application bundles

An application is installed as a bundle: a folder `Name.app` that holds the executable, an `Info.plist` and
resources. The format, and how `lsd` finds bundles, is in [services.md](services.md). This section is about the
tools that make one.

### 9.1 `otorongo-bundle`

`otorongo-bundle` makes a bundle from a built SwiftPM product. Its manual page is
[../man/otorongo-bundle.1](../man/otorongo-bundle.1).

```sh
otorongo-bundle --build-dir .build/release --product Tally --identifier org.example.tally \
    --document-type "name=Tally List;ext=tally;role=Editor" --output ~/Applications
```

It writes:

| Path in the bundle | Contents |
|---|---|
| `Contents/Info.plist` | The property list: name, executable, identifier, version, document types, services |
| `Contents/PkgInfo` | `APPL????` |
| `Contents/<platform>/<executable>` | The program. `<platform>` is `FreeBSD` or `Linux`, the system it was built on |
| `Contents/Resources/` | The folder given with `--resources`, and the package's SwiftPM resource bundles |

- `--identifier` is required. The name defaults to the product's, the version to 1.0, the output to the current
  folder. A bundle of the same name already there is replaced.
- `--document-type` and `--service` may be repeated. Each takes fields separated by semicolons; the manual page
  lists them.
- `--info-plist` gives a property list to start from. The tool adds to its document types and services and fills
  the keys it lacks.
- `--icon-file` names an icon expected in `Contents/Resources`; it does not copy one.
- `--link-resources-into DIR` keeps one copy of each resource bundle in `DIR` and links to it from the bundle,
  for an installed system where many applications share the same resources.
- `--architecture` (`amd64` or `aarch64`) records the architecture when the bundle is made for another machine.

The package also has a SwiftPM command plugin: `swift package otorongo-bundle --product Name --identifier ID`
builds the product and bundles it.

### 9.2 The scripts for the desktop's own applications

`tools/make-<name>-app.sh BUILD_DIR APPLICATIONS_DIR` bundles one of the desktop's applications from a build
already made, and prints the path of the executable in the bundle. There is one script each for the Finder,
TextEdit, Terminal, Preview, Activity Monitor, System Profiler and System Preferences. They share
`tools/lib-bundle.sh`, which finds `otorongo-bundle` (building it if it is missing or stale) and honours:

| Variable | Meaning |
|---|---|
| `OTO_BUNDLE_TOOL` | The `otorongo-bundle` to use |
| `OTO_LINK_RESOURCES_INTO` | Passed as `--link-resources-into` |
| `OTO_BUNDLE_ARCHITECTURE` | Passed as `--architecture` |

TextEdit's script adds its two document types and its service (from `tools/bundles/TextEdit-Info.plist`);
Preview's adds its four picture types. System Profiler goes into `APPLICATIONS_DIR/Utilities`.

### 9.3 Installing

`tools/stage-install.sh [-c debug|release] [-p PREFIX] DESTDIR` lays out a whole installation from builds already
made. It empties `DESTDIR` first.

| Under `PREFIX` | Contents |
|---|---|
| `bin/` | `otorongo-session`, `loginwindow`, `WindowServer`, `open`, `defaults`, `otorongo-bundle` |
| `lib/otorongo/` | The frameworks as shared libraries, one copy for every program |
| `libexec/otorongo/` | The shell's programs and the session's services, and one copy of each resource bundle |
| `share/otorongo/LaunchAgents/` | The launch agent for `lsd` |
| `Applications/` | The seven application bundles, System Profiler under `Utilities/` |

The FreeBSD port `x11/otorongo` runs this script; `devel/otorongo-devel` carries `otorongo-bundle` and the
development kit ([../dev/packaging.md](../dev/packaging.md)). The samples, the scene tools and the manual pages
are not installed by the script.

**An application of one's own** goes into a folder that `lsd` indexes: the entries of `OTO_APPLICATION_DIRS`,
which `otorongo-session` sets to `~/Applications` and `PREFIX/Applications` unless it is already set. `lsd`
reads the folders again each time it is asked to open something, so a new application is found at once.

## 10. Open items

- No application has an icon in its bundle; none of the scripts gives one.
- `SystemPreferences.app` is named without a space, though its menus and window say "System Preferences".
- The manual page of `otorongo-bundle` does not list `--architecture`.
- Bring All to Front is dimmed in every Window menu that has it: the toolkit does not implement it.
- There is no help system, no printing and no spelling in any application.
- Not built: a calculator, a mail program, an address book, a web browser, a media player and Jaguar's other
  applications. Programs from FreeBSD's ports fill those places ([foreign-apps.md](foreign-apps.md)).
- The limits of each application are in its own section: §2.5, §3.7, §4.4, §5.4, §6.3 and §7.5.
