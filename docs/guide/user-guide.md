<!-- SPDX-License-Identifier: BSD-2-Clause -->
# User guide

Status: reference

For someone who used Mac OS X 10.2 (Jaguar) and sits down at Otorongo. It says what the desktop does, and says
plainly where it does not do what Jaguar did. The details behind each part are in the documents this guide links
to.

## 1. Starting a session

The login manager, or you from a console, runs `otorongo-session`
([otorongo-session(8)](../man/otorongo-session.8)). It starts `loginwindow`, which starts the WindowServer, the
session's services, the menu bar, the Dock and the Finder.

You first see the **login window**: a panel with the computer's name and the people who can log in. Pick
yourself, type your password and press Return. A wrong password is refused and the window stays; after three
refusals in a row it goes back to the list.

- `OTO_AUTOLOGIN=1 otorongo-session` logs the current user in at once, with no login window.
- `loginwindow` runs as the person who started it, so the login window can log only *that* person in. Logging in
  as somebody else from the login window is not built.
- **Restart** and **Shut Down** end the session and run `shutdown(8)`, which needs you to be in the group
  `operator`. For anybody else the login window comes back.

More: [../desktop/session.md](../desktop/session.md).

## 2. The screen

![The desktop](../images/desktop.png)

The **menu bar** is across the top: the **system menu** (the panther mark) at the left, the front application's
menus after it, and the volume and the clock at the right. The **Dock** is at the bottom, with the Finder first.
The **desktop** shows the disk and what is in `~/Desktop`. Windows have the Aqua frame, the same for programs
written for Otorongo and for foreign ones (GTK, Qt, X11).

### 2.1 The menu bar

The bar belongs to the application in front. A GTK or Qt program's menus appear in the bar too, when the program
exports them; one that exports none shows only its name there.

The **system menu** stands where the Apple menu stood. These items work:

| Item | What it does |
|---|---|
| About This Computer | A panel with the system's version, processor and memory. More Info… opens System Profiler |
| System Preferences… | Opens System Preferences |
| Restart…, Shut Down… | Ask first, then end the session and restart or shut down |
| Lock Screen | Locks the screen at once. Jaguar's menu had no such item |
| Log Out… | Asks first, then ends the session |

Software Update…, Dock, Location, Recent Items, Force Quit… and Sleep are drawn dimmed and do nothing.

- **⌥⌘Esc does nothing**: there is no Force Quit window. To make a stuck program quit, use Activity Monitor
  (§6), or the program's Dock menu.
- **The volume** (the speaker) offers five steps, not a slider.
- **The clock** shows the day and the time ("Wed 4:10 PM"). Its menu changes nothing.

### 2.2 The Dock

- **Tiles.** The Finder is first, then the applications you have kept, then those running that are not kept, a
  separator, minimised windows, and the Trash. Nothing is kept until you ask: a new Dock shows the Finder and
  what is running. A running application has a triangle under its tile.
- **Click a tile** to open the application or bring it forward. While it starts, its tile hops.
- **A tile's menu** opens when you press the tile with the other mouse button, Control-click it, or hold the
  press. It lists the application's windows, any items the application adds, **Keep In Dock** or **Remove from
  Dock**, **Show In Finder**, and **Quit** (or **Open**). The Finder cannot be quit.
- **Click the Finder's tile** with no Finder window open, and it opens one on your home folder. Click an
  application whose windows are all minimised, and the last one minimised comes back.
- **Move a tile** by dragging it along the Dock. The order is remembered.
- **Minimise** a window (the yellow button, or ⌘M) and it goes to the Dock; click its tile to bring it back. The
  tile shows the application's icon, not a picture of the window.
- **⌘-Tab** goes to the next application, ⇧⌘-Tab to the one before.
- **The Trash** tile opens the Trash's window. Files can be dragged onto it.
- **Settings** are in the Dock pane of System Preferences: size, magnification, position (bottom, left or right),
  the minimise effect (genie or scale), and hiding. A change shows at once.

You cannot drag an application, a document or a folder into the Dock. To keep an application there, open it and
choose Keep In Dock from its tile's menu.

More: [../desktop/shell.md §4](../desktop/shell.md).

### 2.3 The Finder

Finder windows are browser windows with a toolbar. A folder opened in a window replaces what the window shows,
and Back returns.

- **Views** (View menu): as Icons ⌘1, as List ⌘2, as Columns ⌘3. Show All Files ⇧⌘. shows hidden files.
- **Go:** Back ⌘[, Forward ⌘], Enclosing Folder ⌘↑, Computer ⇧⌘C, Home ⇧⌘H, Favorites ⇧⌘F, Applications ⇧⌘A.
- **File:** New Finder Window ⌘N, New Folder ⇧⌘N, Open ⌘O, Close Window ⌘W, Duplicate ⌘D, Move to Trash ⌘⌫.
  **Empty Trash…** ⇧⌘⌫ is in the Finder menu.
- **Rename** something by selecting it and pressing Return.
- **The search field** in the toolbar narrows the window to names that contain what you type. It does not search
  the disk.
- **Dragging** files to a folder on the same disk moves them; to another disk, copies them. Option does not
  change a move into a copy: use Duplicate. Files can be dragged to and from other programs.
- **Nothing is ever replaced.** If something of the same name is already there, the Finder says so and leaves
  both alone. Rename one and try again.
- **A window keeps up** with what other programs do in its folder, without your asking.
- **The Trash** holds what you throw away on every disk, and one window shows it all. Drag something out to get
  it back; there is no Put Back.
- **The top of the disk** shows Applications, Library, System and Users. The rest of the FreeBSD file system is
  there, hidden; Show All Files shows it, and the Terminal always sees real paths.
- **Applications** (⇧⌘A) is where the system's applications are, normally `/usr/local/Applications`. Programs
  installed from FreeBSD's ports appear there too. Your own go in `~/Applications`.
- **Where you put an icon** is remembered, in the file's extended attributes. The Finder writes no `.DS_Store`
  files.

Things a Jaguar user will miss:

- Windows that open one per folder and remember their size, place and view. Nothing about a window is remembered
  once it is closed.
- Get Info, Find, Go to Folder, Connect to Server, labels, Make Alias, and menus under Control-click.
- Copy and Paste of files, and Undo.
- A progress window for a long copy, and a way to stop one.
- Other disks in Computer and on the desktop. A mounted disk is reached as a folder, by its path.
- Each application's and document's own icon: every application has the same icon, and every document.
- Choosing a desktop picture.
- A message when a document cannot be opened. A document opens only if its name ends in an extension an
  application has declared; otherwise nothing happens.

More: [../desktop/shell.md §5](../desktop/shell.md).

## 3. Windows and Exposé

- **Press F9** and every window is shown at once, smaller, side by side. Click one to bring it forward. Esc goes
  back without choosing. Minimised windows are left out. There are no F10 and F11 forms.
- The key can be changed with `OTO_EXPOSE_KEYS` in the WindowServer's environment.
- **Sheets** slide out of the title bar, and menus fade away, as Jaguar's did.
- `OTO_REDUCE_EFFECTS=1` in the session's environment turns every effect off, for a slow machine.

More: [../desktop/windowserver.md](../desktop/windowserver.md).

## 4. System Preferences

Open it from the system menu, or from Applications. It opens on **Show All**: 24 panes in four groups. Click a
pane to see it; Show All in the toolbar, or ⌘L, goes back. Classic has no pane.

**Most panes do not change anything yet.** They are laid out as Jaguar's were, and they remember what you
choose, but only these have an effect:

| Pane | What works |
|---|---|
| Dock | Everything in it, at once |
| General | Appearance (Blue or Graphite) and Highlight Color, at once in every running application |
| Screen Effects | The time, the password choice and the hot corners: together they lock the screen (§5). There are no screen effects to watch |
| Date & Time | Setting the date, the time and the time zone. There is no network time |
| Sharing | The computer's name, and Remote Login (logging in from another computer with `ssh`) |

In every other pane, a choice is kept and nothing reads it: Desktop, International, Login Items, CDs & DVDs,
ColorSync, Displays, Energy Saver, Keyboard, Mouse, Sound, Internet, QuickTime, Speech, Startup Disk and
Universal Access. My Account, Accounts and Network show facts and change nothing. Software Update has nothing to
offer. In particular:

- **Key repeat and mouse speed** do not follow the Keyboard and Mouse panes.
- **The volume** is set from the menu bar, not from the Sound pane.
- **Login Items** are not opened at login.
- **The display's resolution** cannot be changed.
- **The computer does not sleep.**

**The padlock.** Date & Time and Sharing change the system for everyone, so their controls are dimmed until you
click the padlock and type an administrator's name and password. An administrator is a member of the group
`wheel`. The lock shuts again when you leave the pane.

More: [../desktop/applications.md §7](../desktop/applications.md).

## 5. Locking the screen

Choose **Lock Screen** in the system menu. Or let the screen lock itself: in **Screen Effects**, set a time and
choose "Use my user account password". After that long with no key pressed and the mouse still, the screen is
covered. To get back, type your password; a wrong one is refused and the screen stays locked.

- A **hot corner** marked with a check, in the same pane, locks the screen when the pointer rests there for a
  moment. A corner marked with a minus holds the lock off while the pointer rests there. Both need the password
  choice to be on.
- A film player, or any program that tells the WindowServer not to go idle, holds the lock off.
- There is no key for locking.
- If the lock program itself dies, the screen stays locked. That is deliberate. Log in from a console to end the
  session.

More: [../desktop/session.md](../desktop/session.md).

## 6. The applications

| Application | What it is for | Know this |
|---|---|---|
| TextEdit | Rich text (RTF) and plain text | Pictures, lists and tables in an RTF file are dropped when it is saved. Plain text is always saved as UTF-8. No printing, no spelling |
| Terminal | A shell in a window | Closing a window ends what runs in it, without asking. Option is the Meta key. The font and colours cannot be changed. Show Info (⌘I) and Preferences (⌘,) set the size and the scrollback |
| Preview | Looks at PNG, JPEG, GIF and TIFF pictures | No PDF. It saves nothing |
| Activity Monitor | Lists the running processes | Its window is titled "Process Listing". Process ▸ Quit Process… and Force Quit Process… end a program |
| System Profiler | Reports on the machine | In Applications ▸ Utilities, or from About This Computer |
| System Preferences | §4 | |

There is no help in any of them: the Help menus are empty.

More: [../desktop/applications.md](../desktop/applications.md).

## 7. Installing applications

**An application is a folder whose name ends in `.app`.** Put it in `~/Applications` (yours) or
`/usr/local/Applications` (everyone's), and it is found at once. Open it from the Finder, the Dock, or a shell
with `open` ([open(1)](../man/open.1)):

```sh
open ~/Applications/Foo.app
open -a Foo document.txt           # by the application's name
open ~/Documents                   # a folder opens in the Finder
```

**Preferences** are property lists in `~/.config`, one file for each domain (`~/.config/<domain>.plist`), not in
`~/Library/Preferences`. `defaults` reads and writes them ([defaults(1)](../man/defaults.1)). Quit an application
before changing its preferences by hand.

**Foreign programs** (GTK 3 and 4, Qt, X11) from FreeBSD's ports run as they are. `tools/foreign/install.sh`
installs the GTK theme, the icons and the pointers that make them look at home. X11 programs run only when the
WindowServer is started with `OTO_XWAYLAND=1`; all of them then count as one application. What a foreign program announces (a finished download, a new
message) shows as a card at the top right of the screen, under the menu bar; click a card to send it away. A
foreign program's tile in the Dock often has the plain application icon in place of its own. More:
[../desktop/foreign-apps.md](../desktop/foreign-apps.md).

**To write an application**, see [coming-from-cocoa.md](coming-from-cocoa.md), and
[otorongo-bundle(1)](../man/otorongo-bundle.1) for making the `.app`.

## 8. Where to go next

- How the desktop is put together: [../overview/architecture.md](../overview/architecture.md).
- What is planned: [../overview/roadmap.md](../overview/roadmap.md).
- The screens compared with Jaguar's: [../dev/reference-screens.md](../dev/reference-screens.md).
- Every document: [../README.md](../README.md).
