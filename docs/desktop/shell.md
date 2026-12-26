<!-- SPDX-License-Identifier: BSD-2-Clause -->

# The shell: menu bar, Dock and Finder

Status: partly built

The shell is the set of programs that make the desktop a person sees: the menu bar across the top, the Dock, and the
Finder with its desktop and windows. All of them are in the package `Packages/otorongo-shell`, and all are ordinary
AppKit programs. This document says what each does, where it follows Mac OS X 10.2 ("Jaguar") and where it
deliberately differs, and what is missing.

`loginwindow`, the login window, the screen lock and how a session starts and ends are in
[session.md](session.md). The WindowServer's side of every protocol named here is in
[windowserver.md](windowserver.md). MenuWire, `lsd`, `bootstrapd`, `notifyd` and the bundle format are in
[services.md](services.md).

## 1. The programs

| Program | Targets | What it is | Service name |
|---|---|---|---|
| `SystemUIServer` | `SystemUIServer`, `MenuBarCore` | The menu bar: the system menu, the front application's menus, the menu extras, the idle lock | `com.otorongo.SystemUIServer` |
| `oto-menuextra-clock`, `oto-menuextra-volume` | `MenuExtras` | The two menu extras, each a small process of its own (§3.7) | none |
| `Dock` | `Dock`, `DockCore` | The Dock | `com.otorongo.Dock` |
| `Finder` | `Finder`, `FinderCore` | The desktop and the file browser windows; installed as `Finder.app` | `com.otorongo.Finder` |
| `oto-dockpost` | `oto-dockpost` | Posts one change of Dock preferences, as the Dock pane does (for scripts) | none |
| `oto-barshot`, `oto-dockshot`, `oto-finderscene` | the same names | Draw the bar, the Dock and Finder windows off screen for the reference checks ([reference-screens.md](../dev/reference-screens.md)). Development tools, not installed | none |

The package also holds `loginwindow`, `oto-greeter` and `oto-lock` ([session.md](session.md)), and
`NotificationBanner` and `oto-filechooser`, which serve foreign applications
(§1.1, §1.2).

Each program is split in two: a `…Core` library that holds the logic and is tested without a window system, and a
small executable that connects it to the session. `DockCore` depends on `FinderCore` for the Trash and for dragged
files.

`loginwindow` starts `SystemUIServer`, the Dock and the Finder as *shell services*
(`--shell-service NAME=PATH`, [session.md](session.md)). A shell service is handed two things an ordinary
application never gets: a connection to the WindowServer's privileged socket, as the descriptor named in
`WAYLAND_SOCKET`, and the right to claim its service name with `bootstrapd`. Each of the three exits if it cannot take
its place (no compositor, no `otorongo_shell_v1` on its connection, no layer surface, its name refused), and exits
when the WindowServer goes, so that `loginwindow` hears of it and starts it again.

Every shell program writes one line for each change of its state to standard output when asked, for tests and the
real-session scripts in `tools/smoke/`:

| Variable | Program | Lines begin |
|---|---|---|
| `OTO_MENUBAR_TRACE=1` | `SystemUIServer` | `menubar:` |
| `OTO_DOCK_TRACE=1` | `Dock` | `dock:` |
| `OTO_FINDER_TRACE=1` | `Finder` | `finder:` |

### 1.1 `NotificationBanner`

`NotificationBanner` (libraries `BannerCore`) shows the desktop notifications of foreign applications as cards at
the top right of the display. Mac OS X 10.2 has no notifications, so the look is composed from the theme's parts:
a sheet's pinstripe with rounded corners, Aqua push buttons and the interface font.

- **Who starts it.** `loginwindow`, as the shell service `com.otorongo.notifications`
  (`otorongo-session` passes it with `--shell-service`). It needs the privileged connection for its layer
  surface. Nothing looks its service name up.
- **Where its notifications come from.** It connects to `dbus-bridge`, which receives the notifications over
  D-Bus and owns each one's life: its identifier, its clock and its signals
  ([foreign-apps.md §3.5](foreign-apps.md)). The banner shows what the bridge posts, removes what the bridge
  closes, and tells the bridge what the person did. It times nothing out itself. The wire is `NotificationWire`
  ([services.md §4.6](services.md)).
- **The surface** is a layer surface in the top layer, anchored to the top and right edges with no exclusive
  zone, so it sits under the menu bar and over windows. It never takes the keyboard, and takes the pointer on the
  cards only. With no card to show it is not on screen.
- **A card** is 320 points wide: a 40-point picture, the summary in bold on one line (cut with an ellipsis), up
  to three lines of body, and up to three buttons for the notification's actions, at the right under the words.
  The action named `default` has no button.
- **The picture** is the image the application sent, else a theme icon chosen from the icon's name (a folder, the
  Trash, else the generic application icon). Icon files and the foreign icon theme are not read.
- **The stack.** The newest card is at the top. At most five show; the rest wait and appear as cards leave. A
  notification posted again with the same identifier replaces its card where it stands.
- **A click on a button** reports the action; the card stays until the bridge closes it (it does not, for a
  notification marked resident). **A click anywhere else on a card** removes it and reports it dismissed. A click
  counts only if the button comes up where it went down.
- **When it loses its partner.** It tries for five seconds at start to find the bridge. It exits if it finds
  none, when the bridge goes, and when the WindowServer goes; `loginwindow` starts it again
  ([session.md §2.3](session.md)), and the bridge then sends it everything still live.
- `OTO_BANNER_TRACE=1` writes a line beginning `banner:` to standard output for each change.

Limits: no history of past notifications and no way to see the ones waiting; no sound; no "do not disturb"; body
markup is not drawn; the cards do not fade in or out; Otorongo's own applications have no interface for posting a
notification.

### 1.2 `oto-filechooser`

`oto-filechooser` (library `FileChooserCore`) is the Open or Save panel a foreign application gets when it asks
the file chooser portal ([foreign-apps.md §3.6](foreign-apps.md)).

- **Who starts it.** `dbus-bridge`, once for each request, with the request on the command line. The bridge finds
  it on `PATH`, or at the path in `OTO_FILECHOOSER`. It is an ordinary application with no privileged
  connection: its panel is a window of its own with the Aqua frame, not attached to the asking application's
  window.
- **The command line** is `oto-filechooser open|save [--multiple] [--directory] [--title T] [--accept L]
  [--name N] [--folder F] [--filter SPEC]…`. A filter is a label and its glob patterns, separated by the byte
  0x01. A line it cannot parse exits with status 2.
- **What it shows.** AppKit's `NSOpenPanel` or `NSSavePanel`
  ([appkit-exchange.md](../frameworks/appkit-exchange.md)), run modally. The title is the panel's message, the
  accept label its default button, `--name` the proposed file name, `--folder` the folder it opens in.
  `--directory` chooses folders in place of files.
- **Filters.** The panel has no pop-up of filters. The extensions of every `*.ext` pattern in every filter are
  allowed together. If any pattern is more than an extension (`README*`), every file is allowed. A Save panel lets
  another extension be typed.
- **The answer** goes to standard output: `ok` and a NUL, then each chosen path and a NUL; or `cancel` and a NUL.
  Paths are bytes. The program then exits.

Limits: `tools/stage-install.sh` does not install it, so in an installed system the portal finds no chooser
unless `OTO_FILECHOOSER` names one; the panel is not tied to the window that asked for it; filters cannot be
chosen one at a time; the bridge's bounds (30 minutes, 1 MiB of answer) are its own.

## 2. Talking to the WindowServer

This section is the client's side. The protocol definitions, and the rules the WindowServer applies, are in
[windowserver.md §4](windowserver.md) (the shell-only protocols in §4.2, Otorongo's own in §4.4).

### 2.1 The privileged connection

A shell program's surfaces are layer surfaces (`wlr_layer_shell`), which only the privileged socket offers. AppKit
makes one from an ordinary borderless `NSWindow` whose private `_layerPlacement` is set before it is ordered in
(`LayerPlacement`: level, edges, exclusive zone, keyboard mode, name). `WaylandClient.LayerWindow` is the surface
behind it.

| Surface | Level | Edges | Exclusive zone | Keyboard | Name |
|---|---|---|---|---|---|
| Menu bar | top | top, left, right | 22 points | never | `menubar` |
| Dock | top | the chosen edge: bottom, left or right | the shelf's depth, or 0 while it hides (§4.9) | never | `dock` |
| Desktop | background | all four | -1 (it ignores the others' zones) | on demand | `desktop` |

Rules that follow from the WindowServer's treatment of shell clients:

- **A shell client is no application.** Its windows are never the application in front, are listed nowhere, and
  its process as the WindowServer sees it is `loginwindow`'s. So the bar's own panels (About This Computer, Log Out)
  take the keyboard without taking the front from the application behind them.
- **The bar and the Dock ask for no keyboard.** While a menu hanging from a layer surface is open, that surface has
  the keyboard; when the menu closes, the active window has it again. A press on the bar therefore takes nothing
  from the application.
- **A layer window cannot be key**, so a view on one must answer `acceptsFirstMouse(for:)` with true to hear its
  first press.
- **A layer window's size is set by `setContentSize`** (the Dock, as tiles come and go). Its input region is the
  private `_layerInputRect`: presses outside it fall through to what is below.
- **A layer window publishes no menu address.** The shell programs that use only the privileged connection set no
  main menu.

### 2.2 `otorongo_shell_v1` from the client

`Display.bindShell()` gives a `WaylandClient.ShellClient` on a connection that is offered the protocol, and nil on
any other. It is bound only when asked for, because binding changes what the WindowServer does with some keys.

| `ShellClient` | Request or event | Used by |
|---|---|---|
| `onFocus`, `front` | `focused(app, app_id, menu_address)`: the application in front, 0 for none | Bar (whose menus to show), Dock (⌘-Tab order), Finder (to take an empty front) |
| `list(_:)` | `list`, answered by `application` and `window` events and `done` | none of the three; scripts and tests |
| `watch(_:)` | `watch`: the whole listing pushed at once and after each change | Dock (tiles), Finder (to find its own number) |
| `activate(app:)` | `activate_app` | Dock (a click, ⌘-Tab), Finder (an application it opened again) |
| `activateKeepingDesktop(app:)` | `activate_app_keeping_desktop`: as `activate_app`, but the asker's desktop keeps the keyboard | Finder (§5.2) |
| `activate(window:)` | `activate_window`: also brings a minimised window back | Dock (a minimised tile, a window in a tile's menu) |
| `hide(app:)`, `hideOthers(than:)`, `showAll()` | `hide_app`, `hide_others`, `show_all` | none: applications hide themselves through `otorongo_application_v1` |
| `forceQuit(app:)`, `onForceQuitRequested` | `force_quit`, `force_quit_requested` (⌥⌘Esc) | Bar hears the event and does nothing (§7) |
| `takeSwitching()`, `onSwitchApplications`, `onSwitchEnded` | `take_switching`, `switch_applications`, `switch_ended` | Dock (§4.8) |
| `takeKeyEquivalents()`, `onKeyEquivalent` | `take_key_equivalents`, `key_equivalent` | Bar (§3.6) |
| `setMinimizeEffect(genie:)` | `set_minimize_effect` | Dock (§4.10) |

A pushed listing (`ShellApplication`) has, for each application: the WindowServer's number for it, its app id, its
process, whether it is hidden, and its windows (`ShellWindow`: number, title, whether minimised). The listing is
whole each time, so a client keeps no state that could get out of step. It names an application with no window if
that application has menus. It leaves out the shell's own processes.

**An application is a number, never an app id.** Any program may claim any app id, so nothing in the shell decides
what an application is from it. The Dock asks `lsd` what the *process* is (§4.2).

### 2.3 Other protocols the shell programs use

| Protocol | Client type | Used by | For |
|---|---|---|---|
| `wlr_foreign_toplevel_management` | `ForeignToplevelClient` (`Display.bindForeignToplevels()`) | Dock | `set_rectangle`: where each window's tile is, so a minimise flies to it (§4.6) |
| `ext_idle_notify_v1` | `IdleWatch` | `SystemUIServer` | The idle lock (§3.8) |
| `xdg_shell`, data device, `otorongo_menu_manager_v1`, `otorongo_application_v1`, `otorongo_workspace_v1` | AppKit's ordinary backend | Finder, on its ordinary connection | Its windows, drags, menus and `NSWorkspace`, as for any application |

### 2.4 The Finder's two connections

The Finder needs both worlds: its desktop is a layer surface, but its windows must behave as an application's (take
the front, be listed, have menus in the bar). So it holds two connections:

- the **ordinary** one, like any application's, for its browser windows, its menus and its drags;
- the **privileged** one, for the desktop's surface and the shell requests.

At start it takes the descriptor out of `WAYLAND_SOCKET` before AppKit connects (AppKit would otherwise use it for
everything), and gives it to AppKit as a second backend (`NSApplication._addBackend`, `NSWindow._use`). The second
backend wires nothing of the application's own. A window on it carries its drags by it, and one mark identifies the
application's own drag on both connections, so a drag from the desktop into a window never waits on itself.

Run by hand with no `WAYLAND_SOCKET`, the Finder has its windows and no desktop.

The Finder finds its own application number in the pushed listing by its process id. With nothing in front it asks
to come forward as any application does (the WindowServer grants that only while nothing is in front). It brings
another application forward with `activate_app` in exactly one case: the person opened something that is already
running (§5.9).

## 3. The menu bar (`SystemUIServer`)

### 3.1 What it shows

A strip 22 points high across the top of the main display. From the left: the **system menu**, whose title is
Otorongo's mark (a panther's head, from the theme); the **front application's menus**, the first under the
application's name in bold; and at the right end the **menu extras**.

- The application's name is the one its menus give (`MenuBarModel.appName`). An application that has described no
  menus has its name alone, made from the last part of its app id with a capital (`org.example.draw` is "Draw").
- With no application in front the name is "Finder" with no menus. That stand-in shows only while no Finder runs:
  the Finder itself comes to an empty front (§2.4).
- Titles touch each other. Each has 9 points before its text and 11 after, at 14 points in the theme's chrome face,
  the baseline 16 points down. The geometry is measured from the 10.2 references and is in `MenuBarMetrics`.
- The bar draws the theme's `menubar` part, `menubar.highlight` under the open title, and the open title's text in
  the highlight's colour.

### 3.2 The system menu

Where Jaguar has the Apple menu. Its items, in order:

| Item | State |
|---|---|
| About This Computer | Opens the panel (§3.3) |
| Software Update… | Not built: dimmed |
| System Preferences… | Starts System Preferences through `lsd` by its bundle identifier (`com.otorongo.systempreferences`); a running one is brought forward |
| Dock ▸, Location ▸ | Not built: dimmed, with an arrow and no submenu |
| Recent Items ▸ | Not built: dimmed |
| Force Quit… | Not built: dimmed |
| Sleep | Not built: dimmed |
| Restart…, Shut Down… | Ask first (§3.3), then ask `loginwindow` |
| Lock Screen | Asks `loginwindow` to lock ([session.md §7](session.md)) |
| Log Out… | Asks first (§3.3), then asks `loginwindow` |

- **Lock Screen is Otorongo's.** Jaguar's menu has none; it stands next to Log Out, where later releases of Mac OS X
  put it. There is no keyboard shortcut for it.
- The requests to `loginwindow` (`logout`, `restart`, `shutdown`, `lock`) go over its control socket,
  `loginwindow.sock` in the session's runtime directory, from a thread of their own with a two-second limit. The bar
  never waits for the answer. A refusal is written to standard error.
- That the items and their order are Jaguar's is from memory: no reference screen shows the Apple menu open.

### 3.3 The system menu's panels

Both are ordinary windows of `SystemUIServer`, made once and shown again.

**About This Computer** follows the layout of Jaguar's About This Mac (287 × 314 points of content): Otorongo's mark
where the Mac OS X logo is, the name "Otorongo", the system and its release ("FreeBSD 15.2": `uname`, the release
cut at its first "-"), "Memory: N MB" (physical memory), the processor's name (`hw.model` on FreeBSD, the first
"model name" of `/proc/cpuinfo` on Linux, else the machine type), **More Info…** and a copyright line. More Info…
starts System Profiler through `lsd` (`com.otorongo.systemprofiler`), as Jaguar's starts Apple System Profiler.

**Log Out, Restart and Shut Down** each ask in a small titled panel: "Are you sure you want to quit all applications
and log out now?" (or "restart the computer now?", "shut down the computer now?"), with Cancel (Esc) and a button
named for the action (Return). Only one question is on screen at a time. Jaguar's is a borderless alert; this one
has a title bar, because AppKit draws no borderless alert.

### 3.4 An application's menus

An application's menus reach the bar as data, over MenuWire ([services.md §4.1](services.md)). The WindowServer tells
the bar the front application's *menu address* in `focused`; the address is a `bootstrapd` service name. For an
Otorongo application the service is the application itself. For a GTK or Qt application it is `dbus-bridge`, which
serves that application's exported menus in the same form ([foreign-apps.md §2](foreign-apps.md)). The bar does not
tell the two apart.

`AppMenus` holds one address's menus:

1. It subscribes to changes, then asks for the description (in that order, so no change goes unheard).
2. `MenuMirror` builds an `NSMenu` for each described menu. A mirrored item has no action; it carries its *verb*,
   which the bar sends back when the item is chosen. The mirrors do not auto-enable: marks and enablement are what
   the application last said.
3. When the application says its menus changed, the bar describes again. A menu whose rows are the same (the same
   commands, separators and submenus in the same places) is updated in place, whatever its titles say. A menu whose
   rows changed is a new object; if it was open it is shown anew.
4. One description is in flight at a time; a change heard meanwhile asks once more.

**Opening never waits for the application.** A menu opens at once from what the bar already has. As it opens, the
bar tells the application the menu is about to show (so `NSMenu.delegate` can fill it) and asks it to validate; the
answer redraws the rows. Every call is asynchronous (`MenuCalls`, `WireMenuCalls`), and a reply for an application
that has since left the front is dropped. The bar cannot ask before a submenu shows, so opening a top menu asks
for every submenu to be brought up to date as well.

**Failures are silent.** A refused or failed choice does nothing, with no beep. After a failed description the bar
keeps what it had, and asks again when a menu is opened with none known or at the next change. If the subscription
fails, changes go unheard until another application comes to the front.

**Foreign applications.** The menu under a foreign application's bold name holds only what the application exports
as its application menu, which is often nothing. The bar adds no About, Hide or Quit of its own.

### 3.5 Tracking

`MenuBarTracker` decides which title's menu is open; AppKit's `MenuTracker` runs the open menu itself.

- A press on a title opens its menu. A press on the open title closes it.
- While a menu is open, the pointer reaching another title opens that one, with the button held (press, drag,
  release) or up (click, then point).
- ← and → open the neighbouring menu, going round the ends and skipping titles with nothing to show. A menu opened
  by an arrow has nothing highlighted.
- A press anywhere else closes the menu and does nothing more: a press on another application's window only
  dismisses, and does not reach that window.
- A title with no rows (an extra with no menu) is not opened; its helper is told it was pressed.
- When another application comes to the front, an open menu of the old one closes.

Press, drag and release depends on the WindowServer keeping the pointer with the pressed surface while a button is
down, and on its moving the focus among one client's surfaces under a menu's grab without losing the button.

That the arrows go round the ends, and that a menu opened by one has nothing highlighted, are not verified against
Jaguar.

### 3.6 ⌘ keys for an application with no window

An application with menus stays in front when its last window closes, as on a Mac. No client has the keyboard then,
so the WindowServer sends ⌘ key presses to the shell client that asked for them (`take_key_equivalents`), which is
the bar. The bar finds the first enabled mirrored item with that key equivalent and those modifiers, and chooses
it. It goes by the enablement it last heard; the application validates again as it performs the command. Keys
without ⌘ go to nobody in that state. The application's side is in
[appkit.md §3.7](../frameworks/appkit.md).

### 3.7 Menu extras

A menu extra is an item at the right end of the bar: a picture or a short title, usually with a menu.

**Extras run out of process.** Jaguar loaded `.menu` bundles into `SystemUIServer`; here each extra is a small
helper process, so that one that crashes or hangs cannot take the bar with it. A helper connects to the bar's
service (`com.otorongo.SystemUIServer`) and sends its item; the bar draws it. The item lasts exactly as long as the
connection: a helper that dies takes its item with it, and nothing else changes.

The protocol is `OtoIPC.MenuExtraWire`, one record each way:

| Direction | Message | Contents |
|---|---|---|
| helper → bar | `item` | `order` (the greater, the further right), `title`, `image` and `highlighted` image, the menu (MenuWire's form, with each command's enablement and mark), and optionally `length` (a width in points). Sent again, whole, whenever any of it changes |
| bar → helper | `choose` | The verb of the command the person chose |
| bar → helper | `click` | An item with no menu was pressed |
| bar → helper | `opening` | The item's menu is about to show; a helper that fills its menu then sends the item again |

Limits, checked by the bar: a title of at most 64 bytes; a picture of at most 128 × 22 points at up to 3 pixels a
point, as premultiplied BGRA with rows from the top; a `length` of 1 to 256 points, to which the item's content is
clipped; at most 16 helpers at once. The bar hears only processes of its own user, and any of those may add an item.
A helper that does not read loses the choice sent to it and delays nothing: the bar's socket does not block.

The bar places extras from the right, 12 points from the end, by `order`. One with a picture is as wide as the
picture plus 5 points each side; one with words, the words plus 4 each side.

**The two that ship.** `SystemUIServer` starts them from the directory it is in, detached, with no privileged
connection. `OTO_MENUBAR_EXTRAS` names others instead (paths separated by `:`; empty means none).

| Extra | Order | Shows | Menu |
|---|---|---|---|
| Clock (`oto-menuextra-clock`) | 1000 | The day and time in words: "Wed 4:10 PM". Redrawn as each minute begins | Today's date in full; View as Analog, View as Digital (checked), Open Date & Time…: all dimmed |
| Volume (`oto-menuextra-volume`) | 900 | A speaker with one wave for each third of the volume | Maximum, High, Medium, Low, Mute (100, 75, 50, 25, 0), the nearest one checked |

The volume extra reads and sets the mixer through `Platform.mixerVolume()` (the OSS mixer device on FreeBSD), and
looks again every two seconds. Where no mixer can be read, which includes Linux, the helper ends at once and there
is no item.

**Writing one.** Inside this package, conform a type to `MenuExtras.ExtraSource` (`item()`, `choose(_:)`,
`click()`, `menuWillOpen()`, `secondsUntilChange()`) and call `runHelper(_:_:)` from `main`: it connects, sends the
item whenever it differs from the last one sent, waits for the bar or for `secondsUntilChange()`, and exits when
the bar goes. It uses no run loop: one descriptor and a timeout. Outside the package, speak `MenuExtraWire`
directly; it is SPI of `OtoIPC`, not public API.

### 3.8 The idle lock

`SystemUIServer` also locks the screen when the session has been idle (`MenuBarCore.IdleLock`). It reads the Screen
Effects pane's settings ([applications.md §7.4](applications.md)) from the property list of the domain
`org.otorongo.screensaver` (`idleTime`, in seconds, and `askForPassword`), and arms an `ext_idle_notify_v1` watch for
that time. When it fires, the bar asks `loginwindow` to lock. The lock itself, and the other things that start
it, are in [session.md §7](session.md).

- It locks only when `askForPassword` is 1 and `idleTime` is between 1 second and a day. Otherwise it does nothing:
  the screen effects themselves are not built, so there is nothing else to start.
- The file is read as bytes, not through a cached `UserDefaults`, because another process wrote it. Its folder is
  watched (`DirectoryWatcher`), so a change in System Preferences applies at once.
- Anything that inhibits idling in the compositor (a video player) holds the lock back.

### 3.9 Hazards

- On FreeBSD a libdispatch timer source, and Foundation's waiting run loop, keep a processor busy until they fire.
  AppKit's run loop works around the second ([appkit.md](../frameworks/appkit.md)); code in the bar, and in
  `MenuClient`, must not use `DispatchQueue.asyncAfter` for a deadline.
- `Timer(timeInterval:repeats:block:)` fires at once on this Foundation. The shell uses
  `Timer(fire:interval:repeats:block:)` added to the run loop.
- A watch on `bootstrapd`'s connection must stop when `bootstrapd` goes: a closed connection is readable for ever,
  and a watch left on it spins. `ExtraHost` stops watching and reports "the name service has gone".

## 4. The Dock

### 4.1 Tiles and their order

A shelf at the bottom of the main display (or at the left or right edge, §4.9), centred, above the windows. Along
it, in order:

1. **The Finder**, always first. It cannot be removed or moved, and nothing goes before it.
2. **Kept applications**, in the order the person put them.
3. **Running applications that are not kept**, in the order they first appeared.
4. A **separator**.
5. **Minimised windows**, in the order they were minimised.
6. **The Trash**, last.

Nothing but the Finder is kept until the person asks: a new Dock shows the Finder, what runs, and the Trash.

A running application has a small triangle under its tile (the theme's `dock.running`). Two processes of one
application share one tile. A hidden application's tile looks the same as any other running one's.

### 4.2 How it learns of applications

- **What is kept** is `persistent-apps` in the preferences domain `org.otorongo.dock`: a list of bundle
  identifiers. At start the Dock asks `lsd` to find each (`LaunchWire.find`); one `lsd` does not know is left out.
  `lsd` is waited for up to five seconds at login.
- **What runs** is the WindowServer's pushed listing (§2.2).
- **Which application a running one is** is `lsd`'s answer about its *process* (`LaunchWire.identify`): its bundle
  identifier, its name and its icon. A running application is not shown until `lsd` has answered, because it may be
  one that is kept. One `lsd` does not know gets a tile named by its first window's title, else its app id, with the
  generic application icon; it can be quit but not kept.

Every call to `lsd` or to an application is made on a thread of its own and answered on the main run loop
(`SessionServices`), so a slow one never stops the Dock.

**Icons.** The Finder and the Trash have the theme's own. Another application has the icon file `lsd` names (a
regular file of at most 4 MiB: a port's icon is untrusted), else the theme's generic application icon. Each icon is
drawn once into a bitmap for each size it is shown at.

### 4.3 Clicks

| Tile | A click |
|---|---|
| An application that is not running | Starts it through `lsd`. The tile hops until the application is listed as running, or for 12 seconds at most (one hop is 0.7 s and 20 points high). With "Animate opening applications" off nothing moves |
| A running application | Brings it forward (`activate_app`) and sends it MenuWire's `reopen`. An application with no window on screen answers `reopen` as on a Mac (`applicationShouldHandleReopen`): the Finder opens a window on the home folder; one with every window minimised brings back the last minimised |
| A minimised window | Brings the window back (`activate_window`) |
| The Trash | Has the Finder show the Trash's window |

A click counts only if the button comes up on the tile it went down on. A pressed tile's icon is dimmed.

An application the Dock starts does not come in front of another by itself until it shows a window.

### 4.4 Tile menus

Hold a tile down for half a second, press it with the other button, or Control-click it. The menu follows the 2002
Aqua Human Interface Guidelines ("Dock Menus", Figure 3-2), in three groups with separators between:

1. **The application's windows**, by title. Choosing one brings it forward.
2. **The application's own items**, from `NSApplicationDelegate.applicationDockMenu(_:)`. The Dock asks a running
   application each time the menu is wanted (MenuWire `dockmenu`, at most half a second) and sends a chosen item's
   verb back (`dockactivate`).
3. **The Dock's items:** **Keep In Dock** or **Remove from Dock**; **Show In Finder** (the Finder opens the folder
   that holds the application's bundle, with the bundle selected); then **Quit** for a running application or
   **Open** for one that is not.

- Keep, Remove and Show In Finder appear only for an application `lsd` knows.
- The Finder's tile offers none of Remove, Show In Finder and Quit.
- **Quit** asks an application that has a MenuWire service, which may refuse or ask about unsaved documents. One
  with no service (a port) is sent `SIGTERM`.
- The Trash and minimised windows have no menu.

### 4.5 Moving and keeping tiles

Drag a kept application's tile along the Dock (more than 6 points) and let go on another kept tile: it takes that
place. The new order, and every Keep or Remove, is written to `persistent-apps` at once.

Tiles cannot be dragged out of the Dock to remove them, and nothing can be dragged into the Dock to keep it (use
the tile's menu). Documents and folders cannot be kept after the separator.

### 4.6 Minimised windows

Each minimised window has a tile after the separator, named by the window's title, showing **its application's
icon**. Jaguar shows a small picture of the window itself.

The Dock tells the WindowServer where each window's tile is with the standard `set_rectangle` of
`wlr_foreign_toplevel_management`, so the minimise effect flies to the right place. A window that is not minimised
is told where its tile *will* be: the slot after the windows already minimised, before the Trash, in the Dock as it
will then be laid out. The standard list has no window numbers, so the Dock pairs it with the shell's listing by
application, title and minimised state; windows it cannot pair one-to-one are left to the WindowServer's own
estimate.

### 4.7 The Trash tile

- The tile shows the full Trash's picture when any volume's trash holds something. Each volume is looked at on a
  thread of its own every two seconds (`FinderCore.TrashWatch`), so a volume that hangs leaves the others' answer
  standing.
- Files dragged onto it, from the Finder or from another program, are put in the Trash by the Dock itself, with
  the Finder's rules (§5.8).
- A click opens the Trash's window in the Finder.

Dragging a disk to the Trash to eject it is not built.

### 4.8 Labels and ⌘-Tab

The name of the tile under the pointer shows above it (beside it, at a side edge), in the theme's `dock.label`
part.

**⌘-Tab moves a highlight along the Dock's running applications**, as in Jaguar, which had no floating switcher.
The Dock takes the keys with `take_switching`:

- The first ⌘-Tab goes to the application used before the one in front. Each further Tab, with ⌘ still held, goes to
  the next running tile in the Dock's order; ⇧ goes back.
- Releasing ⌘ brings the chosen application forward. Esc calls it off.
- The chosen tile has the theme's `dock.chosen` behind it and its label shown.

With no Dock running, the WindowServer cycles applications itself.

### 4.9 Size, position, magnification and hiding

The shelf's geometry is measured from the 10.2 references: tiles 64 points at the default size, the separator in a
space of half a tile, 5 points of shelf at each end, the shelf 11 points deeper than a tile. When the tiles do not
fit the display, all of them shrink together so that 12 points stay free at each side.

- **Size** (16 to 128 points) is the largest a tile may be.
- **Position** is bottom, left or right. At a side the shelf is turned, the Finder is at the top, and labels show
  beside the tiles. The Dock keeps an exclusive zone of the shelf's depth at its edge, so windows do not go under
  it.
- **Magnification**: the tile under the pointer grows to the chosen large size, its neighbours less, and the shelf
  spreads to hold them. A Dock with no room to spread is shrunk and moved to fit. The surface is sized once for the
  largest state, so the pointer's moving never resizes it, and it takes the pointer above the shelf only while the
  pointer is on the Dock. Tiles change size at once: there is no animation as they grow.
- **Hiding**: the Dock slides off its edge in a quarter of a second. A strip 2 points deep at the display's edge
  takes the pointer and slides it back; 0.4 seconds after the pointer leaves, it goes again. While hiding is on the
  Dock keeps no exclusive zone, so windows have the whole display and the Dock slides over them. With
  `OTO_REDUCE_EFFECTS` set (to anything but empty or `0`) it goes and comes at once.

### 4.10 Settings

The Dock's settings are in the domain `org.otorongo.dock` (`~/.config/org.otorongo.dock.plist`), under Jaguar's
`com.apple.dock` key names. The Dock pane of System Preferences writes them
([applications.md §7.4](applications.md)).

| Key | Type | Default | Meaning |
|---|---|---|---|
| `persistent-apps` | list of strings | empty | Bundle identifiers kept in the Dock, in order |
| `tilesize` | integer, 16–128 | 64 | Dock Size |
| `magnification` | boolean | off | Magnification |
| `largesize` | integer, 16–128 | 128 | The size a magnified tile grows to; ignored unless larger than `tilesize` |
| `orientation` | `bottom`, `left`, `right` | `bottom` | Position on screen |
| `mineffect` | `genie`, `scale` | not set | Minimise using. Not set, the WindowServer's own setting holds |
| `launchanim` | boolean | on | Animate opening applications |
| `autohide` | boolean | off | Automatically hide and show the Dock |

The Dock reads them at start. An unreadable value is the default for its key, and sizes are clamped.

**A change applies to the running Dock at once.** After saving, the pane posts the distributed notification
`org.otorongo.dock.prefchanged` through `notifyd`, with the whole choice as one line of text as its object
(`tilesize=64;magnification=1;largesize=128;orientation=bottom;launchanim=1;autohide=0;mineffect=scale`). The Dock
applies what changed without reading the file again. `oto-dockpost 'key=value;…'` posts the same thing from a
script.

The minimise effect is the WindowServer's to draw. The Dock passes the person's choice on with
`set_minimize_effect`, at start and at each change.

### 4.11 Foreign applications in the Dock

A GTK, Qt or X11 program gets a tile by the same path as any other (§4.2); the Dock has no code of its own for
them.

- **The tile comes from the WindowServer's listing.** The WindowServer groups a client's windows into an
  application and gives its process ID and its app id ([windowserver.md §5.2](windowserver.md)). All X11 programs
  are one application there, so they share one tile.
- **Which application it is comes from the process, not from the app id.** `lsd` takes the process's executable
  and finds the bundle that holds it, or the one desktop entry whose program is that executable; failing both, it
  answers with what it started as that process ([services.md §4.4](services.md)). The window's app id and the
  entry's `StartupWMClass` are not used for this.
- **So a foreign program is recognised** when it runs from the executable its desktop entry names, or was started
  through `lsd`. It then has the entry's name, can be kept in the Dock, and is started again from its tile.
- **It is not recognised** when it runs through a wrapper script or an interpreter (the process's executable is
  then the shell or the interpreter), or when two desktop entries name the same program. It then has a tile named
  by its first window's title, else its app id, which cannot be kept.
- **The icon.** `lsd` gives the desktop entry's `Icon` value as it stands. The Dock draws it only when it is an
  absolute path to a picture file of at most 4 MiB. Most entries give an icon *name*, to be found in an icon
  theme; the Dock looks in no icon theme, so those applications have the generic application icon.
- **Quit** from the tile's menu is as §4.4 says: a program with no MenuWire service of its own is sent `SIGTERM`.

## 5. The Finder

### 5.1 What it is

The Finder is `Finder.app` (bundle identifier `com.otorongo.finder`, made by `tools/make-finder-app.sh`), which
`loginwindow` starts from the applications folder as the shell service `com.otorongo.Finder`. It draws the desktop
and is the application whose windows browse folders. It holds two connections to the WindowServer (§2.4).

- **It does not quit.** It has no Quit item, answers a quit request with a refusal, and its Dock tile offers none.
- **It hears requests to show things** as MenuWire's `open` on its application service
  (`menus.com.otorongo.finder.<pid>`), which arrives as `application(_:open:)`. A folder is shown in a window (one
  already at that folder is reused); any other file has its folder shown with the file selected. Nothing is ever
  run for being asked for from outside. `open`, `NSWorkspace`, the Dock (the Trash, Show In Finder) and the file
  chooser portal all ask this way.
- It reads `HOME` (required), `XDG_DATA_HOME` (the Trash), `OTO_APPLICATION_DIRS` (§5.6) and `OTO_FINDER_TRACE`.
  It parses no arguments of its own.
- The person's name, for the Computer window's title, is the first field of the account's full name, else `USER`.

Every path in the Finder is bytes (`FilePath`): a file name need not be text. A name that is not UTF-8 is listed
(with replacement characters), dragged, moved, renamed and thrown away like any other. It cannot be opened, and its
folder cannot be watched (§5.11).

### 5.2 The desktop

A surface in the background layer covering the display, on the privileged connection (§2.1).

- **The picture** is the theme's `wallpaper` part. It is not Jaguar's, and there is no setting for it: the Desktop
  pane's choices are saved and not read ([applications.md §7.4](applications.md)).
- **The icons** are the startup disk, named "Otorongo", then the contents of `~/Desktop` (no dotted files), in name
  order. Other mounted volumes do not appear, and there is no Trash on the desktop: it is in the Dock.
- **Layout.** Icons are 48 points. The first has its middle 73 points from the right edge and 59 from the top;
  slots step 80 points down the right side and then in columns of 100 points leftward, leaving the bottom 80 points
  clear for the Dock. An icon the person has put somewhere stays there (§5.10); the rest fill the free slots.
- **The mouse.** A press on an icon selects it alone; with ⌘ or ⇧ it is added to or taken from the selection. A
  press on empty desktop clears the selection. A double click opens: a disk or folder in a Finder window, anything
  else as §5.9 says. Dragging moves icons about the desktop, or carries files elsewhere (§5.7).
- **The keyboard.** Return, with one item selected, edits its name. There are no arrow keys on the desktop.
- **Which the commands act on.** The file commands in the menus act on the desktop or on a window, whichever was
  last pressed in or given the keyboard. A press on the desktop makes the Finder the application in front *and
  leaves the keyboard on the desktop*: that is what `activate_app_keeping_desktop` is for. The WindowServer also
  gives the keyboard back to the desktop after a menu, and leaves it there when the Finder's active window closes
  or is minimised. The Finder hears the keyboard arrive on two connections in no certain order, so it compares the
  keyboard-enter serials, which are one sequence for all of the WindowServer's clients.

Not verified against Jaguar, there being no reference with a second desktop icon: the 80-point step, the columns
going leftward, and how a selected icon looks.

### 5.3 Browser windows

Every Finder window is a browser window: a toolbar, a status bar and one of three views. A folder opened in a
window replaces what the window shows; **Back** returns. Jaguar's other mode, in which each folder opens a window
of its own that remembers its place and view, is not built (§7).

- **A new window** shows the home folder, at 615 × 349 points of content, in icon view. Windows cascade.
- **The title** is the folder's name, with a 16-point icon beside it: "*Name*’s Computer" for Computer, the disk's
  name "Otorongo" for `/`, "Trash" for the Trash.
- **The toolbar** has, in order: Back, Forward, the view switch (icons, list, columns), a separator, Computer,
  Home, Favorites, Applications, and a search field. It cannot be customised or hidden.
- **The search field** filters what the window shows to names containing the text, without regard to case. It does
  not search the disk. Going elsewhere clears it.
- **The status bar**, under the toolbar, says "N items, X available" (the free space of the folder's volume). It
  says "first 10,000 items" when a listing is cut (a window lists at most 10,000), "1 of N items selected" in column
  view, and "The folder couldn’t be read." when it could not.
- **History** holds up to 100 places behind. Going somewhere new forgets what was ahead.
- **Enclosing Folder** goes to the parent; above `/` is Computer.

View choice, sort order, Show All Files and the window's frame belong to the window while it is open. Nothing about
a window is remembered once it is closed.

### 5.4 The views

**Icon view.** A grid 160 points wide by 85 high, with 48-point icons (64 in Computer) and the name under each,
shortened in the middle if long. An icon the person has moved stays where it was put (§5.10); the others fill the
grid. Selection is as on the desktop. The arrow keys move a single selection. There is no selection by dragging
out a rectangle, no typing a name to select it, and no Clean Up or Arrange command.

**List view.** Columns Name, Date Modified, Size and Kind. A folder has a disclosure triangle and opens in place;
its contents are read on another thread. A click on a column's header sorts by it, and the order holds for the
other views too. Several rows can be selected. Open folders and the selection survive a reload.

**Column view.** The first column is the top of the disk, and the path down to the window's folder is selected.
Choosing a folder opens its column; choosing a file shows a preview column with its icon, name, kind, size and
date. One item can be selected. Names cannot be edited in column view and nothing can be dragged from or dropped
into it. A reload starts again from the first column.

**In all views:**

- A double click (or File ▸ Open, ⌘O) on a folder goes into it; on anything else, opens it (§5.9). With several
  things selected, only those that are not folders are opened.
- **Renaming.** Return, with one item selected, edits its name in place, all of it selected. Return, Enter, Tab or
  a click elsewhere takes the new name; Esc gives it up. A new folder starts with its name being edited. The rules
  are in §5.7.
- **Sorting** is by name unless a list header says otherwise: without regard to case, with runs of digits compared
  as numbers ("File 9" before "File 10"). By date the newest is first; by size the largest. Folders are not kept
  apart from files.
- **Dates** read "Today, 8:03 AM", "Yesterday, 8:03 AM" or "12/25/26, 8:03 AM". **Sizes** are in KB (of 1,024
  bytes, rounded up), MB or GB; a folder's is "--". **Kinds** are Folder, Application, Package, Document, Alias,
  Special File and Volume. None of this follows the International pane.

### 5.5 Menus

Only what works is in the menus.

| Menu | Items |
|---|---|
| Finder | About the Finder; Empty Trash… ⇧⌘⌫; Hide Finder ⌘H; Hide Others ⌥⌘H; Show All |
| File | New Finder Window ⌘N; New Folder ⇧⌘N; Open ⌘O; Close Window ⌘W; Duplicate ⌘D; Move to Trash ⌘⌫ |
| Edit | Cut ⌘X, Copy ⌘C, Paste ⌘V, Select All ⌘A |
| View | as Icons ⌘1; as List ⌘2; as Columns ⌘3; Show All Files ⇧⌘. |
| Go | Back ⌘[; Forward ⌘]; Enclosing Folder ⌘↑; Computer ⇧⌘C; Home ⇧⌘H; Favorites ⇧⌘F; Applications ⇧⌘A |
| Window | Minimize ⌘M; Zoom |
| Help | empty |

- **The Edit menu works on text only** (a name being edited, the search field). Files cannot be cut, copied or
  pasted. Select All selects every row in list view and does nothing in icon view or on the desktop.
- New Folder is dimmed in Computer and in the Trash. Duplicate and Move to Trash are dimmed while a name is being
  edited and for what is already in the Trash. Empty Trash… is dimmed when the Trash is empty.
- **Favorites** is the folder `~/Library/Favorites`. Nothing makes it or puts anything in it.

### 5.6 What is shown, and under what name

This is presentation only. Real paths are never disguised, and the Terminal shows them as they are.

- **Computer** shows one disk: the startup disk, named "Otorongo" (a fixed name, not the file system's label).
- **The top of the disk** shows only `Applications`, `Library`, `System` and `Users` out of what is there; `/home`
  is shown as "Users" where there is no `/Users`. The rest of `hier(7)` is hidden unless Show All Files is on.
- **The Applications folder** is the first that exists of: the entries of `OTO_APPLICATION_DIRS` that are absolute
  and outside the home folder; `/usr/local/Applications`; `/Applications`. If it is not at the top of the disk it
  is shown there anyway, as "Applications". Go ▸ Applications goes to it.
- **Ports.** A program installed from a port has a freedesktop desktop entry and no bundle. The Applications window
  lists each one `lsd` knows as an application, by the entry's name, unless a bundle of the same name is there. A
  port can be opened, and cannot be renamed, moved, duplicated or thrown away. Desktop entry files themselves are
  hidden everywhere unless Show All Files is on.
- **Dotted files** are hidden unless Show All Files is on (per window), and then drawn at half strength.
- **Names.** An application is shown without its ".app". No other extension is ever hidden.
- **Kinds.** A folder whose name ends in `.app` is an application; one ending in `.bundle`, `.framework`, `.pkg` or
  `.rtfd` is a package and is not gone into. A symbolic link is an alias and has its target's kind. Nothing is
  opened to tell what a file is.
- **Icons** are the theme's, by kind: folder, application, document, disk. An application's own icon, a document
  type's icon, a picture's thumbnail and an alias's arrow are not shown.

### 5.7 File operations

The rules, in `FinderCore.FileOperations`:

- **Nothing is ever overwritten or replaced.** If a name is taken, the operation stops and says so. There is no
  Replace, no "keep both", and no asking.
- **Emptying the Trash is the only delete.** Everything else moves or copies.
- **Links are never followed** while copying or taking something apart: a link is copied as a link.
- **Pipes, sockets and devices are not copied.**

| Operation | What it does |
|---|---|
| New Folder | Makes "untitled folder", or "untitled folder 2", "3", … if taken; selects it and edits its name |
| Duplicate | Copies beside the original as "*name* copy", then "*name* copy 2", …; the words go before the extension |
| Rename | Renames in place. An application keeps its ".app" whatever is typed. An empty name, or the same name, does nothing. A name with a "/" in it, "." or "..", or over 255 bytes: "That name can’t be used." A name another file has: "There is already something called “*name*”." A change of case alone is allowed where the file system ignores case |
| Move to Trash | §5.8 |
| A drag | Below |

**Dragging.** Files are dragged between windows (icon and list views), the desktop and the Dock's Trash, and to and
from other programs.

- A drop onto a folder's icon or row goes into that folder; a drop on a window's background goes into the window's
  folder; a drop on the desktop goes into `~/Desktop`, or onto the disk if let go on its icon.
- **Within one volume a drag moves. Between two volumes it copies.** There are no modifier keys: Option does not
  force a copy.
- A drag whose source allows only copying copies, and never moves.
- A drop is refused if the files are already there, onto one of the things dragged or inside it ("A folder can’t be
  put into itself."), into a folder in the Trash, or while the Finder does not yet know which volume an end is on:
  it asks on another thread and never guesses.
- One drag carries at most 4,096 files.
- Within a window or the desktop, a drag of its own icons rearranges them (§5.10).

**A copy** keeps each file's mode, times, the user's extended attributes, its access list, and hard links within
what is copied. Each file is synced to the disk. If anything fails, what that copy made is removed again.

**A move to another volume** is a copy followed by removal, and is cautious:

1. It refuses to cross a disk mounted inside what is moved: "A disk is mounted at *path*, which is left alone."
2. The originals go only if the copy has *all* they had: every attribute, access list, hard link and owner. A file
   that belongs to someone else, or a volume that cannot hold an access list, leaves both copies, with the notice
   "*path* was copied, but not all of it could be taken: some of the original is still there."
3. The copied folders are synced before anything is removed.
4. Each original is removed only if it is still the file that was copied: the same file, size and times. Anything
   changed or added meanwhile stays.

**Where the work runs.** Each operation runs on a thread of its own and reports on the main run loop. Operations
start in the order asked, and two run side by side unless one's files are the other's or inside them; then the
later waits. After every operation all windows, the desktop and the Trash are read again.

**Problems** are told in one small panel per operation, with the first problem; the rest of the files are still
worked on. The panel is not modal. Showing it clears every selection, so a command given again by habit acts on
nothing.

There is **no progress window, no way to stop an operation, and no Undo**.

### 5.8 The Trash

The Trash follows the freedesktop Trash specification, so a file thrown away by a GTK program and one thrown away
in the Finder are in the same place.

- **The home trash** is `$XDG_DATA_HOME/Trash` (`~/.local/share/Trash`), with `files/` and `info/`. `~/.Trash` is a
  symbolic link to its `files`, made at login if nothing of that name exists.
- **Another volume's trash** is `.Trash-<uid>` at the top of that volume, used for a file on a volume the system
  lists as mounted, so that throwing away never copies between disks. It must be a real directory the person owns;
  a link planted there is not trusted. For a file on any other device, the home trash takes a copy by the rules of
  a move between volumes. The specification's shared `.Trash/<uid>` is not used, and nor is a Mac's `.Trashes`.
- **Each thing thrown away** has an `info/<name>.trashinfo` recording where it was and when. The record is made
  first, which claims the name; a name already in the trash becomes "*name* 2", "*name* 3", ….
- **The Trash's window**, titled "Trash", shows every volume's trash together. Nothing can be renamed or made in
  it. Dragging something out moves it and removes its record.
- **Refused:** the top of the disk, the home folder or anything that holds it, anything that holds a trash, and a
  trash's own folders.
- **Empty Trash…** asks "Are you sure you want to remove the items in the Trash permanently?" ("You cannot undo
  this action."), then removes exactly what was in the Trash when OK was pressed, one volume's trash at a time. It
  never follows a link and **stops at a disk mounted inside what was thrown away**, leaving it.
- **There is no Put Back.**

The Finder looks at each volume's trash on a thread of its own, so a volume that hangs leaves the others' state
known. The pseudo file systems (`devfs`, `procfs`, `fdescfs`, `tmpfs`-like kernel ones, and Linux's) are not
counted as volumes.

### 5.9 Opening

A document's type is told from its name's extension alone, by a table in `lsd`
(`LaunchServicesCore.DocumentTypes`). No file is opened to guess its type, and nothing is ever run merely for being
opened. A file with no extension the table knows has no type, and nothing opens it.

| What is opened | What happens |
|---|---|
| A folder or disk | The window goes into it (from the desktop: a window on it) |
| An application bundle | `NSWorkspace.openApplication`: `lsd` starts it, or if it runs it is told `reopen` |
| A port | The same, by its desktop entry |
| A document | `NSWorkspace.open`: the application `lsd` names for its type is started with the file, or told to open it. A bundle that declares the extension or type comes before a port; a text type falls back to whatever opens plain text |
| A package, a file of unknown type, a broken alias | Nothing |
| A pipe, socket or device | Nothing |

- **There is no choosing which application opens a type**, and no Open With.
- **A failure to open is silent**: no alert is shown. The reason is written to the Finder's standard error.
- The call to `lsd` is made off the main thread, so a hung `lsd` does not stop the Finder.
- **When the application is already running, the Finder brings it forward**, with `activate_app` over its
  privileged connection. An ordinary application cannot bring another forward, so this is the one place where
  something other than the person's own click in the Dock or ⌘-Tab does.

### 5.10 Icon places

The only thing the Finder remembers about a file is where the person put its icon. It never writes `.DS_Store`.

- A place is an **extended attribute on the file itself**, in the user's namespace: `otorongo.place` for windows
  and `otorongo.desktop` for the desktop (`user.otorongo.…` on Linux). Its value is three numbers in ASCII: x, y,
  and the inode of the folder the file was in. The inode means a file moved to another folder has no place there.
- Where the attribute cannot be set (a file system that keeps none; on Linux, a link or a special file), the
  folder's `.otorongo-folder` file keeps the place by name. A place kept that way is lost when the file is renamed.
- A copy has no place: the Finder's own attributes are not carried by a copy.
- `.otorongo-folder` is rewritten whole through a temporary file. One that is not wholly understood is left as it
  is, and places are then not kept there.
- A temporary file left by a crash is not cleaned up: removing files by pattern in a person's folders risks theirs.
- Setting a place changes the file's change time, as setting any attribute does.

### 5.11 Reading folders, watching them, and hung disks

**The main thread asks no disk.** A window's listing, the desktop's, a list's open folders, a folder's time and a
path's volume are each read on another thread (`FinderCore.Loading`), one read in flight for each window and place,
the latest request waiting behind it. An answer for a place the window has since left is dropped.

So **a volume that hangs stops only the window showing it**. That window shows nothing, which is the honest
answer. Other windows, the desktop, the Trash and file work that does not touch the volume go on. A drag that
needs to know about the hung volume is refused, not blocked. The stuck thread is never timed out.

One exception: in column view, a folder's column is read on the main thread when it opens.

**Changes are watched, not polled.** `OtoPlatform.DirectoryWatcher` (inotify on Linux, kqueue on FreeBSD) watches
the folders shown in windows, `~/Desktop` and the Trash, through one descriptor on the main run loop; a folder that
changes is read again. A ten-second timer compares each shown folder's modification time as a safety net, for what
cannot be watched: a path that is not text, a network disk, and anything past the system's limit on watches.
Folders open inside a list, and the deeper columns of column view, are not watched.

**Volumes.** The Finder lists one volume, the startup disk. Other mounted file systems are reached as folders by
their paths. There is no mounting, unmounting or ejecting. The mount table (`Platform.mountPoints()`) is used only
for the per-volume trashes and for stopping at mounted disks.

## 6. Where the shell differs from Mac OS X 10.2

| Jaguar | Otorongo | Why |
|---|---|---|
| The Apple menu, with the Apple mark | The system menu, with Otorongo's panther | Its own mark |
| No Lock Screen in the Apple menu | Lock Screen, above Log Out | The session has a screen lock, and a PC keyboard has no key for it |
| Log Out asks in a borderless alert | A small titled panel | AppKit draws no borderless alert |
| Menu extras are `.menu` bundles loaded into `SystemUIServer` | Each is a process of its own | A crashing extra cannot take the bar down |
| The volume extra's menu is a slider | Five steps | An extra's menu is a menu, sent as data; it cannot hold a control |
| A minimised window's tile is a picture of the window | Its application's icon | Not built |
| Finder windows are spatial by default: one per folder, each remembering its frame and view | Browser windows only | No reference screen shows the spatial mode; §7 |
| Finder info is in `.DS_Store` and resource forks | Icon places in extended attributes; nothing else | No hidden files strewn about, and no format of Apple's to follow |
| `~/.Trash`, `.Trashes/<uid>` | The freedesktop trash, with `~/.Trash` a link to it | One Trash for native and foreign programs |
| The Finder shows a progress window and can replace files | No progress, never replaces | Not built; and replacing is the safe side to leave out |
| The Finder can quit (Force Quit ▸ Relaunch) | It cannot be quit from the session | `loginwindow` starts it again if it dies |

## 7. Open items

**Menu bar**

- Not built: Software Update…, the Dock and Location submenus, Recent Items, Force Quit… and Sleep in the system
  menu. They are shown dimmed.
- ⌥⌘Esc does nothing. The WindowServer sends `force_quit_requested` to the bar, which has no Force Quit window to
  show. A program can be made to quit from Activity Monitor ([applications.md §5](applications.md)).
- The bar adds no application menu (About, Hide, Hide Others, Show All, Quit) for a foreign application.
- The clock's menu can change nothing, and the clock does not follow the Date & Time pane's Menu Bar Clock
  settings, which nothing reads.
- The volume extra is not offered on Linux, and has not been run against a real mixer in the test systems.
- Extras' pictures are sent at one pixel a point. A dead extra is not started again.
- Not built: battery, network, displays and eject extras, and a public `NSStatusItem`.
- A menu keeps the width it opened with: a title that grows as the application validates (Undo) has no more room.
- A refused or failed menu choice gives no beep.
- The system menu's items, and the clock menu's, are from memory of Jaguar, with no reference screen.

**Dock**

- A minimised window's tile shows its application's icon, not the window.
- No animation as tiles magnify; the genie effect is the WindowServer's ([windowserver.md](windowserver.md)).
- A tile does not hop when its application wants attention, only while it starts.
- Nothing can be dragged into the Dock or out of it; documents and folders cannot be kept in it.
- A hidden application's tile is not marked.
- A disk cannot be ejected by dragging it to the Trash.
- A second start of a running foreign application cannot raise it.
- `lsd`'s index of applications is read again when a look-up fails; it is not watched.
- A foreign application whose desktop entry names its icon by name has the generic icon, and one started through a
  wrapper script is not recognised (§4.11).
- The Dock's Trash tile can be told a stale state last when two volumes answer together; the next look, two seconds
  on, corrects it.
- Tile menus, labels, the ⌘-Tab highlight, magnification and the side positions are composed from the theme's
  parts: no Jaguar reference screen shows them.

**Finder**

- Not built: spatial windows; window frames and view choices remembered per folder; View Options; Clean Up and
  Arrange; hiding or customising the toolbar.
- Not built: Get Info; Find and searching the disk; Go to Folder; Connect to Server; Burn Disc; Eject; colour
  labels; Make Alias and Show Original; Add to Favorites; contextual menus; spring-loaded folders.
- Not built: copying and pasting files; Undo; progress and cancelling; replacing a file of the same name; Option to
  copy; Put Back; choosing the application for a type; an alert when something cannot be opened.
- Not built: selecting by dragging a rectangle; typing to select; arrow keys on the desktop; Select All in icon
  view; renaming, dragging and dropping in column view.
- Not built: other volumes in Computer and on the desktop; mounting and ejecting; applications' and documents' own
  icons; a desktop picture the person chooses.
- Column view reads a folder's column on the main thread, so a hung disk opened there stops the Finder.
- Two operations on one file named by two paths (one through a link) may run at once: paths are compared by name,
  and resolving them would ask a disk before work can be scheduled. A move between volumes still verifies its copy.
- A move between volumes cannot see a write made through a memory map already written to, or within the file
  clock's step, before the original goes; nor a disk mounted on a folder in the instant between its look and its
  listing.
- A move between volumes drops attributes outside the user's namespace, and a second name (hard link) that lies
  outside what is moved keeps its own copy of the data.
- Another program making the same name between the Finder's look and its rename is not guarded against.
- A volume's number learnt for a drag is believed for ten seconds; a drop decided by a stale one at worst moves
  where a copy was due, and a move verifies its copy.
- On Linux a btrfs subvolume inside a thrown-away folder reads as a mounted disk, and Empty Trash leaves it.
- Empty Trash's one notice waits for every volume, so one that hangs delays the others' problems.
- A Finder with no window, brought forward from the Dock, takes the keys from its own desktop until the desktop is
  pressed; its ⌘ keys still reach it through the bar.
- `activate_app_keeping_desktop` does not check that the application is the asker's own; only the shell's clients
  can send it.
- The service name `com.otorongo.Finder` and the bundle identifier `com.otorongo.finder` differ only in case.
