<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Foreign applications

Status: partly built

A *foreign* application is anything not built on Otorongo's AppKit: GTK, Qt, SDL, Electron, X11 and terminal
applications from FreeBSD's ports. Compatibility with them comes before purity
([vision.md](../overview/vision.md)). The goal is that each one looks as if it belongs, behaves like a Mac OS X 10.2
window, and puts its menus in the menu bar where its toolkit allows it.

The parts are: the WindowServer, which frames foreign windows and learns where their menus are
([windowserver.md](windowserver.md) §5.4, §4.1 and §12); `dbus-bridge`, which is what a foreign application takes for its session bus
(`Packages/otorongo-services`, `DBusBridgeCore` on the codec `DBusWire`); Launch Services, which lists and starts
them ([services.md §4.4](services.md)); and the themes generated from the Aqua theme (§5).

## 1. Windows

- A foreign window that asks for server-side decorations gets an **Aqua frame drawn by the WindowServer**: the title
  bar, the three lights, the shadow and the resize corner. Two protocols are answered "server-side" when asked:
  `xdg-decoration` (used by Qt, foot and others) and KDE's `org_kde_kwin_server_decoration`, which is the only way
  GTK 3 and GTK 4 ask (and so Firefox). wlroots implements the KDE protocol itself; no KDE protocol text is in the
  tree for it.
- A client that asks for client-side decorations keeps its own frame and gets only the shadow from the WindowServer.
  That is how an Otorongo application draws its own Jaguar frame, and it is what GTK 4 applications with header bars
  and libadwaita applications do. The WindowServer does not fight them; the GTK theme (§5) makes their frames
  Aqua-like, with the lights on the left.
- Firefox draws its tab strip in the title bar unless `browser.tabs.inTitlebar` is 0. The port
  `ports/x11/otorongo-foreign` installs a Firefox policy (`distribution/policies.json`) that sets it to 0 as a default
  the user may change, so Firefox asks for a server-side frame and gets the Aqua one with its tabs below it.
- Grouping of windows into applications, Hide, ⌘-Tab, Dock tiles and minimising work as for native applications
  ([shell.md](shell.md) §4.2). A foreign application's Dock tile shows the icon file `lsd` names for it; when its desktop
  entry's `Icon` is a theme name and not a file, the tile shows the theme's generic application icon.

## 2. The global menu bar

A foreign window's menus reach the menu bar in three steps. The window tells the WindowServer, through a Wayland
protocol, where on D-Bus it exports its menus. The WindowServer tells `dbus-bridge` (a one-way `ForeignMenuWire`
message). The bridge reads the menus from the application's D-Bus connection and serves them as a MenuWire service
([services.md §4.1](services.md)), where the menu bar finds them like any application's.

| Toolkit | How the window names its menus | What the bridge reads | State |
|---|---|---|---|
| GTK 3 and 4 with a `GMenuModel` menu bar | `gtk_shell1`: `gtk_surface1.set_dbus_properties` | `org.gtk.Menus`, `org.gtk.Actions` | built |
| Qt 5 and 6 on Wayland with KDE's platform integration | `org_kde_kwin_appmenu.set_address` | `com.canonical.dbusmenu` | built (Qt 5 not run) |
| Qt on X11 (under XWayland) | `com.canonical.AppMenu.Registrar.RegisterWindow` with its X11 window id | `com.canonical.dbusmenu` | built |
| Qt on Wayland without KDE's integration | nothing names a surface | — | no menus in the bar (§8) |
| GTK applications that draw a `GtkMenuBar` widget, Electron, SDL, others | none | — | the menus stay in the window |

### 2.1 The identifiers

- **The window number** is the WindowServer's own number for the toplevel.
- **The process** is the client's process identifier as the kernel gives it for its Wayland connection. For an X11
  window it is the client's `_NET_WM_PID`, which is a claim, never a fact.
- **The menu address** of the window is `menus.<app>_w<window>.<pid>` (`ForeignMenuWire.address`): the application id
  made into a slug (`gtk` when there is none), the window number, and the process. It is at most 64 bytes; the
  application id gives way when it is too long. Both the WindowServer and the bridge compute it from the same three
  values, so no reply is needed: the WindowServer gives the window its address (which the menu bar hears with the
  focus) before the bridge has made the service, and a menu bar that asks too soon is told the name is not there, as
  for any application that is still starting.
- **The D-Bus connection** is named by the unique name (`:1.N`) the bridge gave the application. A window is served
  only from the connection whose process, as the kernel reports it for the bridge's socket, is the process the
  WindowServer named. One application cannot have the bridge read another's menus.

When one surface has several addresses, the order is: one set through Otorongo's own `otorongo_menu_manager_v1`, then
GTK's, then Qt's. A foreign address is the window's alone: it never stands for the application once the window has
gone.

### 2.2 `ForeignMenuWire`: the WindowServer to the bridge

The WindowServer sends one-way messages to `com.otorongo.dbus-bridge`; none is answered.

| Message | Fields | Meaning |
|---|---|---|
| `set` | `window`, `pid`, `app-id`, `unique-name`, `app-menu`, `menubar`, `window-path`, `app-path`, optional `kind` | This window's menus are on that D-Bus connection at these object paths (empty for one the application did not give). `kind` is `gtk` (the default, and what a `set` with no `kind` is) or `dbusmenu`, where `menubar` is the menu's object path and the other paths are empty. |
| `clear` | `window` | The window is gone or no longer exports menus. Exactly one per `set`. |
| `x11` | `window`, `x11-window`, `pid`, `app-id` | This window is the X11 window `x11-window`, of a client that says it is process `pid` (§4). A `clear` ends it. |

Each string is at most 255 bytes, carried as bytes and refused if it is not UTF-8. A `set` needs a unique name and a
menu bar path. An unknown `kind` refuses the whole `set`. The WindowServer sends from a worker thread
(`BridgeSender`), never from the compositor's thread, keeps only the latest message for each window, and tries again
at the next change when one cannot be delivered.

A client's bad string (not printable ASCII, longer than 255 bytes, a path not starting with `/`) is not a protocol
error: it costs that window its global menus, and the toolkit then keeps them in the window.

### 2.3 GTK

`Protocols/gtk-shell1.xml` is Otorongo's own BSD-2-Clause description of `gtk_shell1` (version 5) and `gtk_surface1`,
written from the interface's facts (names, order and argument types); no implementation of it under the GPL is read.

- `gtk_shell1.capabilities` says `global_menu_bar` only while a menu bar is running, and says so again to every
  binding when the bar comes or goes. **GTK hides its in-window menu bar when the desktop says it shows one**, so
  advertising the capability without a bar would lose the user their menus.
- `global_app_menu` is never offered: `ForeignMenuWire` carries no window that has an application menu and no menu
  bar, so such a window would lose its menu where nothing serves it.
- `set_dbus_properties` becomes a `set`; withdrawing the properties, or the toplevel, the surface, the
  `gtk_surface1` or the client going, becomes a `clear`. The other requests of the interface are accepted and ignored.

Rules for reading GTK's menus (the bridge's side is §3.4):

- `win.*` actions resolve only through the window's own object path; `app.*` actions through the application's.
- The bus name is never derived from the application id, because GTK 3 sets the application id from the program name.
- GTK does not export key equivalents set with `set_accels_for_action`: they are not in the menu model. Only an item
  with an `accel` attribute shows one. The others show without a shortcut, and their keys still work in the
  application.
- `<Primary>` in a GTK accelerator is shown as ⌘, because it is GTK's own word for the platform's command key.

### 2.4 Qt

`Protocols/org-kde-appmenu.xml` is Otorongo's own BSD-2-Clause description of `org_kde_kwin_appmenu_manager` and
`org_kde_kwin_appmenu` (both version 1), written from the interface's facts.

- Qt exports its menu bar as `com.canonical.dbusmenu` only if somebody owns the name
  `com.canonical.AppMenu.Registrar` on its session bus when it starts; otherwise it draws the menu bar in the window.
  The bridge owns that name from its start (§3.3).
- With KDE's platform integration (`QT_QPA_PLATFORMTHEME=kde`), Qt names the menu by surface:
  `org_kde_kwin_appmenu.set_address(unique name, object path)`. The WindowServer checks the two strings and sends a
  `set` with `kind: dbusmenu`. A second appmenu object for a surface replaces the first.
- **The KDE appmenu global exists only while a menu bar runs.** The interface has no capabilities event, so the global
  itself comes and goes. Qt reads the registry once, at start, so a Qt application started with no menu bar keeps its
  menus in its window.
- Qt's shortcuts keep Control (`⌃Q`): the application listens for Control, and showing ⌘ would show a key that does
  nothing. Key equivalents of foreign menus are shown, not intercepted.
- The application's name in the bar is the last part of its application id (`org.kde.kcalc` is shown as `kcalc`), as
  for GTK.

## 3. `dbus-bridge`: a bridge, never a bus

There is no `dbus-daemon` and no libdbus ([services.md §1](services.md)). A foreign application finds a session bus
address in `DBUS_SESSION_BUS_ADDRESS`, and what is listening there is `dbus-bridge`. It answers only for names the
desktop implements. Applications never reach each other through it, nothing is started by name, and nobody can
monitor it.

```
dbus-bridge [--listen PATH]
```

`loginwindow` starts it as a kept-alive service holding `com.otorongo.dbus-bridge`, before any application, and gives
every process of the session `DBUS_SESSION_BUS_ADDRESS=unix:path=<runtime directory>/bus`. The bridge is one thread
and one `poll(2)` loop; every connection is non-blocking, and nothing waits for anybody. On `SIGTERM` it tells every
application it has finished with its menus (`End`) and removes its sockets.

**Hazard:** an application built on GDBus exits when its bus connection closes. Stopping the bridge therefore ends
every GTK application connected to it, as stopping `dbus-daemon` would. `loginwindow` restarts the bridge, but there
is nothing left to resynchronize.

### 3.1 What it speaks, and to whom

- **Transport:** a Unix stream socket at `--listen PATH`, by default `<runtime directory>/bus`.
- **Authentication:** the D-Bus authentication protocol with one mechanism, `EXTERNAL`, accepted only for the user id
  the kernel reports for the socket; a claim of any other user is rejected. `NEGOTIATE_UNIX_FD` is agreed. The whole
  conversation before `BEGIN` is at most 2048 bytes and 16 commands; a peer that keeps trying is refused.
- **Codec:** `DBusWire` is written from the D-Bus Specification and works on bytes. It enforces the specification's
  limits (message 2^27 bytes, array 2^26, signature 255, nesting 64) and two of its own: at most 2^18 decoded values
  and 16 descriptors a message. Whatever a peer sends is refused with an error or becomes a value; it never traps.
- **Descriptors:** each message's descriptors are closed as soon as it is read. The bridge forwards nothing, so
  nothing it was sent can be sent on. A message that declares descriptors that did not come ends the connection.
  On FreeBSD a GDBus client sends `SCM_CREDS` with its first byte, so the receive buffer has room for control data
  other than descriptors and keeps only `SCM_RIGHTS`.
- **Limits** (`DBusServerLimits`): 64 connections; a message of at most 4 MiB; 8 MiB of unsent output for one
  connection, past which it is dropped as not reading; 256 calls from the bridge waiting on one connection.

### 3.2 The driver, and the names the bridge owns

The bridge answers `org.freedesktop.DBus` on each connection (`Driver`):

| Call | Answer |
|---|---|
| `Hello` | a unique name `:1.N`; the bridge itself is `:1.0` |
| `RequestName` | always granted for a name the desktop does not own, to that connection alone (at most 32 names a connection). Nobody else sees it, so two copies of a single-instance application each think they are the only one. A name the desktop owns is answered "exists". |
| `ReleaseName`, `GetNameOwner`, `NameHasOwner`, `ListNames` | the connection's own names, the driver's, and the bridge's |
| `AddMatch`, `RemoveMatch` | kept (at most 256 rules of 1024 bytes) and never acted on |
| `GetId`, `GetConnectionUnixUser`, `GetConnectionUnixProcessID`, Peer, Introspectable | about the connection itself and the bridge |

A message to any other destination is answered `org.freedesktop.DBus.Error.ServiceUnknown` at once, so nothing waits
on a service that is not there. There is no `NameOwnerChanged` and no signal from one application to another.

The names the bridge owns are served through one seam, `BusService`. To an application the name is owned by `:1.0`,
which is also the sender of every reply and signal. A service answers at once or later and never blocks; a call whose
connection has gone is dropped. A service also declares the object paths it has, because GDBus proxies (libnotify,
GTK's portal calls) look up the owner of a well-known name and then address calls to the owner's unique name: a call
to `:1.0` at such a path, or under it, goes to that service.

| Name | Object path | Section |
|---|---|---|
| `com.canonical.AppMenu.Registrar` | `/com/canonical/AppMenu/Registrar` | §3.3 |
| `org.freedesktop.Notifications` | `/org/freedesktop/Notifications` | §3.5 |
| `org.freedesktop.portal.Desktop` | `/org/freedesktop/portal/desktop` | §3.6 |
| `org.freedesktop.FileManager1` | `/org/freedesktop/FileManager1` | §3.7 |

Each answers the standard Peer, Introspectable and Properties interfaces.

### 3.3 Qt menus: the Registrar and `com.canonical.dbusmenu`

**The Registrar** (`AppMenuRegistrar`): `RegisterWindow(u windowId, o menuObjectPath)`, `UnregisterWindow(u)`,
`GetMenuForWindow(u) → (s, o)`. Registrations are kept per connection (64 each, 1024 in all), end with the connection,
and are answered to that connection alone, because on Wayland the window id is the application's own number and two
processes may use the same one. A registration is never mapped to a window by its id alone. Qt with KDE's integration
needs only that the name exists and never calls `RegisterWindow`.

**The reader** (`DbusMenu`, `DbusMenuWindow`):

- It calls `GetLayout(0, -1, [the properties used])` and keeps a copy. `ItemsPropertiesUpdated` is applied in place;
  `LayoutUpdated` reads the layout again (one read in flight, one queued). The menu bar reads the copy.
- Properties used: `label` (`_` mnemonics stripped, `__` becomes `_`), `enabled`, `visible`, `type` (`separator`),
  `toggle-type` and `toggle-state` (a check or a radio; -1 is mixed), `shortcut` (the first chord only), and
  `children-display` (`submenu`).
- Limits against a hostile layout: 8 levels deep, 2000 nodes, 512 children a node, labels cut at 256 bytes. A reply
  of the wrong shape is refused whole; one over the limits is cut.
- A submenu that says it has children and shows none is asked `AboutToShow`, then the layout is read again. The
  re-read is compared with the copy and nobody is told if it is the same, and the asks are budgeted (128 at a start,
  32 more each time the application itself says `LayoutUpdated`), so an application that answers every ask with an
  update cannot loop. When the bar opens a menu, `AboutToShow` goes for that top-level menu.
- A verb is the menu path (`settings.science-mode`), not the item's id, with each part cut at 24 bytes; the id is
  looked up from the current copy at activation. Activation sends `Event(id, "clicked", …)` without waiting.
- A call not answered in 2 s leaves the window's menus empty until the application speaks again.

### 3.4 GTK menus: `org.gtk.Menus` and `org.gtk.Actions`

For each `set` of kind `gtk` (`GtkMenus`, `WindowMenus`):

- The bridge calls `Start` on the menu bar (and the application menu) and follows `org.gtk.Menus`' `Changed` signal.
  It reads `org.gtk.Actions` with `DescribeAll` at the application path for `app.*` and at the window path for
  `win.*`, and follows its `Changed` signal.
- It keeps a copy, and the menu bar reads the copy: `validate` reflects enabled flags; checks and radios become a
  command's state; `activate` sends `Activate` without waiting.
- A targeted item is bridged with its target: the verb is `app.x::value`, or `app.x#n` for a target that is not a
  string. GTK gives no description (the summary is the label) and no argument types.
- Limits: 8 levels, 2000 commands, 512 items a menu, 64 groups a tree, labels of 256 bytes, action names and targets
  of 128 bytes.
- A call not answered in 2 s leaves the window's menus empty until the application speaks again (a signal, or the
  late answer).
- A `set` that comes before its connection has said `Hello` waits up to 5 s for it (at most 64 waiting).
- `clear`, or the connection ending, withdraws the service; `clear` also sends `End`.

The bridge serves at most 512 windows, 64 for one connection. Each is a `MenuService` under the window's menu address,
which `bootstrapd` lets the bridge claim ([services.md §2.5](services.md)). Without `bootstrapd` each is a socket in
the runtime directory.

### 3.5 Desktop notifications

Foreign applications call `org.freedesktop.Notifications` (`NotificationService`, written from the Desktop
Notifications Specification 1.2). The person sees a floating banner at the top right, under the menu bar, drawn by
the shell process `NotificationBanner` (§3.9). Mac OS X 10.2 has no banners; the look is composed.
`notifyd` has no part in this: it carries distributed notifications only.

- Methods: `Notify`, `CloseNotification`, `GetCapabilities` (`actions`, `body`, `icon-static`),
  `GetServerInformation` (`Otorongo`, `Otorongo`, `0.1`, `1.2`). Signals: `NotificationClosed` (1 expired, 2
  dismissed, 3 closed by the call, 4 undefined) and `ActionInvoked`, sent **to the owner only**.
- An application sees its own notifications and nobody else's. Ids start at 1 and the service gives them.
  `replaces_id` reuses an id only for the caller's own notification. `CloseNotification` of another's id does nothing.
- **The bridge keeps every clock.** A timeout of -1 means five seconds, except at urgency 2 (critical), which stays
  until dismissed; 0 means never; a positive timeout is honoured up to ten minutes. The banner never times anything
  out, so a stuck banner cannot make an application wait.
- **A notification outlives the connection that sent it**, because `notify-send` and similar tools post and exit. It
  is then an orphan: nobody hears its signals, and it ends by its clock or by the person.
- Bounds: 16 notifications a connection (the 17th ends that connection's oldest, with reason 4) and 64 in all.
  Orphans do not count against a connection's share, and the oldest orphan is the first to go when all 64 places are
  taken; only then is a call refused (`LimitsExceeded`). A call may carry 32 hints and 16 action strings.
- Text: summary 256 bytes, body 1024, application name 64, cut only at a character boundary; control codes become
  spaces. The body's tags are dropped and its five entities read; markup is not drawn and not claimed.
- Hints honoured: `urgency`; `image-data` (also `image_data` and `icon_data`: 8-bit RGB or RGBA, checked against the
  bytes sent; a source up to 1024 pixels a side is reduced to at most 64 × 64, a larger one is ignored); `image-path`
  and the `app_icon` argument, as a name or a path (the bridge reads no file); `resident`; `category`;
  `desktop-entry`. A hint of the wrong type is ignored.
- A click on a card with a `default` action invokes it and then dismisses the notification. A button invokes its
  action, and the bridge then closes the notification unless it is `resident`.
- With no banner running, notifications are accepted, held within the bounds and ended on expiry; critical and
  never-expiring ones wait for a banner. A banner that connects is sent everything still live. The wire between the
  bridge and the banner is in [services.md §4.6](services.md).

### 3.6 Portals

`org.freedesktop.portal.Desktop` (`PortalService`) offers three interfaces and no others. An application that finds
an interface missing uses its own dialog or fallback.

| Interface | Version | What it does |
|---|---|---|
| `org.freedesktop.portal.Settings` | 2 | `ReadAll`, `ReadOne`, the deprecated `Read`, and the signal `SettingChanged` |
| `org.freedesktop.portal.OpenURI` | 4 | `OpenURI`, `SchemeSupported` |
| `org.freedesktop.portal.FileChooser` | 4 | `OpenFile`, `SaveFile`, answered with Otorongo's own Open and Save panels |

**Settings.** The values are a constant table (`AquaSettings`) checked by a test against the Aqua theme's
`Theme.plist`, so that `dbus-bridge` does not depend on the Appearance package:

| Namespace | Key | Value |
|---|---|---|
| `org.freedesktop.appearance` | `color-scheme` | 2 (light: Aqua is always light) |
| | `accent-color` | the theme's menu highlight, `#3973c1`, as three doubles |
| | `contrast` | 0 |
| `org.gnome.desktop.interface` | `font-name` | `Noto Sans 13` |
| | `monospace-font-name` | `DejaVu Sans Mono 13` |
| | `color-scheme` | `prefer-light` |

In `ReadAll` an empty pattern matches every namespace, a trailing `*` is a prefix and anything else is exact; a call
takes at most 16 patterns of 256 bytes. `SettingChanged` goes to the connections that have read settings (at most
64). The GTK theme name, the cursor theme and a document font are not offered.

**Requests.** `OpenURI` and the file chooser use the portal's Request objects
(`/org/freedesktop/portal/desktop/request/<sender>/<token>`, with `Close` and one `Response(u, a{sv})`). A
`handle_token` is 1 to 64 bytes of `[A-Za-z0-9_]`; a duplicate is refused. A connection may have 16 requests open.
Limits on arguments (`PortalLimits`): a URI of 4096 bytes, a parent window or startup id of 256, 32 options with keys
of 64 bytes and string values of 4096.

**OpenURI.** Only `http` and `https` (with a host), `mailto`, and `file:` URIs of an existing plain file or folder on
this machine are opened; anything else is response 2. A link goes to the application Launch Services names for the
scheme; a document to the handler of its type; a folder is shown in the Finder. Response 0 means Launch Services
started it. `OpenFile` and `OpenDirectory` take a descriptor, which the bridge never forwards, so they answer
`NotSupported`.

**FileChooser.** The bridge parses the request and builds the answer; the panel is a program of its own,
`oto-filechooser` (an AppKit application in `Packages/otorongo-shell`, found on `PATH` or at `$OTO_FILECHOOSER`), run
with the request on its command line. It writes its answer on its standard output: `ok` or `cancel` and a NUL, then
each chosen path and a NUL. Paths are bytes throughout, since a file name is not always UTF-8; the answer to the
application is `file://` URIs with the bytes percent-encoded. Options honoured: the title, `accept_label`, `multiple`
and `directory` (for `OpenFile`), `current_name`, `current_folder`, `current_file`, and glob filters (at most 16
filters of 32 patterns reach the panel). A person may take 30 minutes over a panel; its answer is at most 1 MiB. Not
offered: `SaveFiles`, `choices`, MIME-type filters (there is no MIME database to ask) and the `current_filter`
answer. GTK uses the portal's chooser when `GTK_USE_PORTAL=1` is set.

**How the portals act** (`LaunchServicesBackend`): never blocking. Each step is one non-blocking request to `lsd`
(`scheme` or `handler`, then `launch`) or to the running Finder's MenuWire `open`, collected by the bridge's loop and
ended at 3 s; at most 16 are under way at once; a connection that closes cancels its steps. The Finder is reached by
its MenuWire service, as `open` reaches it, because a second Finder process would not reach the first; `lsd` starts
the Finder only when none runs.

### 3.7 `org.freedesktop.FileManager1`

`ShowFolders`, `ShowItems` and `ShowItemProperties` ask the Finder to open the paths (at most 32 URIs a call; only
`file:` URIs of paths that exist). `ShowItems` on an item shows its parent folder without selecting the item, and
`ShowItemProperties` does the same.

### 3.8 What an application loses

- Single-instance applications that rely on owning a bus name fall back to their own mechanism, or run twice.
- Media keys (MPRIS), accessibility (AT-SPI) and status notifier items (tray icons) have no bridge. Each is to get its
  own narrow bridge when needed, never a general bus.
- Anything that needs one application to call another over the bus.

### 3.9 The two programs that draw for the bridge

`dbus-bridge` draws nothing itself. Two programs of the shell draw for it, and [shell.md](shell.md) describes them:

- `NotificationBanner` shows the cards of desktop notifications (§3.5): [shell.md §1.1](shell.md).
- `oto-filechooser` shows the Open or Save panel of a portal request (§3.6), once per request:
  [shell.md §1.2](shell.md). `tools/stage-install.sh` does not install it, so in an installed system the portal
  finds a file chooser only where `OTO_FILECHOOSER` names one.

## 4. XWayland

XWayland is **opt-in**, because X11 has no isolation: any X client can read the others' input. It exists because the
ports tree still has X11-only applications that people use, and because Mac OS X 10.2 users ran X11 applications too
(Apple's X11.app).

**Enabling it.** Off unless, in this order: `WindowServer run|headless --xwayland 1`, the environment variable
`OTO_XWAYLAND` set to `1`, `true`, `yes` or `on`, or the `xwayland` key of the `org.otorongo.WindowServer` preference
domain (`defaults write org.otorongo.WindowServer xwayland -bool true`). Anything but a clear yes is off. Off, there
is no Xwayland process, no X socket, and no `DISPLAY` is made or handed on.

**How it runs.** On, wlroots' XWayland is lazy: its socket exists at once and the X server starts with the first X
client. It sits behind a small C interface (`CWlroots/xwayland.c`) that keeps xcb out of Swift and compiles to stubs
on a wlroots built without XWayland; the policy is `XWindowPolicy` in `WindowServerCore/XWayland.swift`.

**`DISPLAY`.** The WindowServer writes the display's name to a file (`--x-display-file`; in a session
`<runtime directory>/x-display`). `loginwindow` removes the `DISPLAY` it was started under from everything the session
starts ([session.md](session.md) §10), and once the WindowServer is up gives every later process the published one, read as data (digits only, no
symbolic links).

**What works.**

- A managed X window (an ordinary, dialog or utility window) is a toplevel like any other: a server-drawn Aqua frame,
  shadow, cascade, focus, zoom, minimise, the close light, and a place in the Dock. A splash window is managed and
  unframed.
- Override-redirect windows (menus, tooltips, combo boxes) and the window types that are never framed are shown where
  the client put them, above the windows, hit-tested, never focused and never listed.
- Every configure request is answered; a managed window's place stays the WindowServer's.
- All X windows share Xwayland's one Wayland connection, so they are **one application**, "X11".
- Force Quit of an X window uses the client's `_NET_WM_PID` claim only when it names none of Xwayland, the
  WindowServer or process 1.

**Menus of X11 windows.** A Qt application on Qt's xcb platform registers its menu with the Registrar by its X11
window id. The WindowServer sends the bridge an `x11` message for each managed X window (§2.2). The bridge pairs the
two **only when the registering connection's process, as the kernel reports it, is the process the window claims**,
then serves the pair as any dbusmenu window. Either half changing, the window clearing or the connection ending
re-pairs or withdraws. The window gets its menu address whenever its client names a process, so a plain X window
shows no foreign menus rather than another X application's.

**Where the claimed process comes from.** wlroots takes an X window's process identifier from the X server's
resource extension, which asks the socket's peer credentials. The X server of FreeBSD's package does not fill it in,
so there the shim (`tw_xsurface_pid` in `CWlroots/xwayland.c`) reads the window's `_NET_WM_PID` property over its own
xcb connection. Either way the value is the client's word, which is why the bridge compares it with the process the
kernel names for the registering D-Bus connection before pairing. The compositor's side is in
[windowserver.md](windowserver.md) §12.

## 5. Making foreign applications look Aqua

Three themes are generated from the one Aqua theme ([appearance.md](../frameworks/appearance.md) §13), so a GTK
application wears the same buttons, pointer and icons as a native one.

| Theme | Name | Installed at | What it is |
|---|---|---|---|
| GTK 3 and GTK 4 | `Otorongo-Aqua` | `share/themes/Otorongo-Aqua/gtk-{3,4}.0/` | `gtk.css` and `assets/*.png` |
| Icons | `Otorongo` | `share/icons/Otorongo/<size>x<size>/<Context>/` | the Aqua icons at 16, 22, 24, 32, 48, 64 and 128 pixels; `Inherits=hicolor` |
| Pointer | `Otorongo` | `share/icons/Otorongo/cursors/` | Xcursor files at 24, 32, 48 and 64 pixels |

None of it goes into an application bundle: the themes are files under a prefix that toolkits are pointed at.

### 5.1 Building and installing

```sh
tools/foreign/install.sh /usr/local              # builds with swift, installs
tools/foreign/install.sh --stage ~/.cache/x      # only builds, into ~/.cache/x/share
```

- `tools/foreign/build-gtk-theme.sh OUTDIR` is the build. It runs `otorongo-foreign` (`Packages/otorongo-devtools`;
  subcommands `assets`, `cursors`, `icons`, `check`, `sheet`) and then reads the result back: every `url()` in both
  CSS files names a written image, every cursor parses and carries every size, and every directory in the icon
  theme's `index.theme` exists. `OTO_THEME_DIR` names a private copy of the Aqua theme, as for every theme tool. The
  scripts are POSIX `sh`.
- The names (cursor aliases, icon contexts and sizes) and the Xcursor writer are the library `ForeignTheme` in
  `Packages/otorongo-appearance`.
- `install.sh` copies the themes under `PREFIX/share`, an example `settings.ini` to
  `PREFIX/share/otorongo/foreign/`, and refreshes the icon cache when `gtk-update-icon-cache` is there.
- The port `ports/x11/otorongo-foreign` installs the same themes, the Firefox policy (§1) and notes for Qt.

### 5.2 Selecting the themes

GTK reads some settings only from the user, never from a theme. `tools/foreign/settings.ini` holds them; a user
copies it to `~/.config/gtk-3.0/` and `~/.config/gtk-4.0/`:

| Setting | Value | Why |
|---|---|---|
| `gtk-theme-name` | `Otorongo-Aqua` | |
| `gtk-icon-theme-name` | `Otorongo` | |
| `gtk-cursor-theme-name`, `gtk-cursor-theme-size` | `Otorongo`, 32 | |
| `gtk-font-name` | `Lucida Grande 11` | the system font's name; fontconfig substitutes where it is not installed |
| `gtk-decoration-layout` | `close,minimize,maximize:` | Jaguar's lights are on the left |
| `gtk-overlay-scrolling` | `false` | GTK 4's overlay scroll bars would hide the Aqua channel |

The environment does the same for programs that read it: `XCURSOR_THEME=Otorongo`, `XCURSOR_SIZE=32`,
`XCURSOR_PATH=$PREFIX/share/icons`, `GTK_THEME=Otorongo-Aqua`. The session does not set these variables or install
`settings.ini` for the user (§8).

### 5.3 The GTK theme

- `tools/foreign/assets.tsv` lists each image: the Aqua part, its states and its size. `otorongo-foreign assets` draws
  every row with `Appearance.drawPart`, so each image is exactly what AppKit paints. Rows named `@name` are small
  compositions (the focus-ringed entry, the slider's knob and trough cut from the one slider part, the progress bar's
  body).
- GTK's `border-image` does not paint the middle of a nine-slice, so every part that stretches also has a
  `*-fill.png` strip (one column or row of the part's middle) set as a background clipped to the padding box.
- The CSS (`tools/foreign/gtk-4.0/gtk.css`, `gtk-3.0/gtk.css`) is original. Node names come from GTK's documentation
  and geometry from Aqua's measurements (`refcheck/metrics-*.md`): a button is 23 pixels high with 12-pixel caps, a
  check box 18, a scroll bar 15, a title bar 22, a menu item 19. No other theme's text is read or copied.
- The GTK 3 file is GTK 4's with GTK 3's node names.

### 5.4 The icon theme

Icons are drawn from the Aqua icon draw lists (`Themes/Aqua/icons/*.dl`, themselves rebuilt from Tango by
`tools/icons/build-icons.sh`). The freedesktop names are the Tango names in `tools/icons/mapping.tsv` plus a few
aliases. Only the icons the desktop itself has exist; anything else falls back to `hicolor`.

### 5.5 The cursor theme

Each `cursor.<css-name>` list in `icons/cursors.dl` is drawn at four sizes with the hotspot its header names and
written as an Xcursor file by `ForeignTheme/Xcursor.swift` (the `Xcur` header, a table of contents, image chunks of
premultiplied ARGB). The legacy X names (`left_ptr`, `xterm`, `hand2`, `watch`, `sb_h_double_arrow`, …) and the hashed
names that GTK on X11 asks for are symbolic links to those files (`CursorNames.aliases`). The wait and progress
cursors are still frames, not animations.

### 5.6 Qt

Nothing is built for Qt. A Qt widget does not get the gel buttons. Stock Qt follows as far as it can by environment:

- `QT_STYLE_OVERRIDE=Fusion` (or `-style Fusion`) gives a neutral widget style that honours the palette.
- `QT_QPA_PLATFORMTHEME=gtk3` follows the GTK settings (fonts, icon theme and cursor theme from
  `~/.config/gtk-3.0/settings.ini`). Alternatively `qt5ct` or `qt6ct` with Aqua's colours: window `#e6e6e6`, text
  `#000000`, base `#ffffff`, highlight `#3973c1` with text `#ffffff`, disabled text `#7f7f7f`, alternate base
  `#edf0f7`.
- The Xcursor and icon themes work for Qt unchanged (`XCURSOR_THEME`, `QT_QPA_ICON_THEME` or `icon_theme` in the
  `qt5ct`/`qt6ct` configuration).
- `QT_QPA_PLATFORMTHEME=kde` is what gives a Wayland Qt application its menus in the bar (§2.4); it and `gtk3` cannot
  both be set.

Not built: a `QStyle` plugin, which is the faithful route. It is a Qt plugin in C++ against LGPL Qt, so it would live
in a package of its own.

### 5.7 Fonts

The portal's Settings give GTK the interface and monospace fonts (§3.6) and `settings.ini` names the system font.
Not built: fontconfig defaults installed by Otorongo that make the system font the default for every foreign
application.

### 5.8 What has been looked at

The look of foreign widgets is *composed*: Mac OS X 10.2 has no GTK window to compare with, so nothing here is a
reference check ([reference-screens.md](../dev/reference-screens.md); the record is
`refcheck/foreign-gtk-composed.md`).

- Tested (`swift test --filter ForeignTheme`): Xcursor bytes round-trip and are refused when damaged; the manifest
  parses; both CSS files name only rendered images; both `index.theme` files are well formed; every mapped icon has a
  destination; every cursor name is drawn.
- GTK 4 loads the theme with no CSS parser errors, and the window, buttons (normal, default, pressed, disabled),
  entries, checks, radios, scale, progress bar, tabs, list rows and the three lights draw as intended
  (`tools/foreign/qa/widgets-gtk4.ui`).
- `tools/smoke/gtktheme.sh` runs a GTK 3 application in a session with the theme installed in a private prefix and
  checks that GTK reports the three themes and that a real menu and a popover are themed.
- Not looked at: scroll bars; the cursors in a running session; the icon theme in a file chooser; anything in Qt.

## 6. Foreign applications in Launch Services

A foreign application is known to the desktop by its freedesktop desktop entry, read directly by `lsd`
([services.md §4.4](services.md)). **No `.app` bundle is written for it, and nothing goes through a shell**: `lsd`
works out the arguments from the entry at each launch. The Dock and the Finder never show `.desktop` files as such;
they show the application the entry stands for.

The reader (`DesktopEntry` in `LaunchServicesCore`) is written from the Desktop Entry Specification 1.5 and treats the
file as untrusted bytes.

- A file is refused when it is larger than 256 KiB, is not UTF-8, holds a NUL, does not start with `[Desktop Entry]`,
  or has that group or one of its keys twice.
- Keys read: `Type`, `Name`, `Exec`, `Icon`, `TryExec`, `Path`, `StartupWMClass`, `NoDisplay`, `Hidden`, `Terminal`,
  `OnlyShowIn`, `NotShowIn`, `MimeType`. Localized values (`Name[fr]`) are passed over.
- The identifier is the desktop file ID (the path under `applications/` with slashes made dashes) without `.desktop`.
  Of entries with one ID, the first in the order the data directories are searched is the one, even when it hides the
  others.
- An entry is not an application a person sees when: its `Type` is not `Application`; it is `Hidden` or `NoDisplay`;
  it has no `Name` or `Exec`; `OnlyShowIn` does not list `Otorongo` or `NotShowIn` does; its `TryExec` program is not
  installed; or it has `Terminal=true`.
- `Exec` becomes an argument vector by the specification's quoting rules. What the specification calls invalid is
  refused (an unknown field code, two file codes, a code inside quotes, `%F`, `%U` or `%i` not standing alone, no
  program), with one leniency: a reserved character in an unquoted argument is taken as itself, since with no shell
  it can do nothing else.
- Field codes: `%f` and `%F` take local files (a `file:` URL of this machine becomes its path; any other URL is
  refused); `%u` and `%U` take paths or URLs; `%c` is the name; `%k` the entry's location; `%i` becomes
  `--icon` and the entry's `Icon`; the deprecated codes (`%d`, `%D`, `%n`, `%N`, `%v`, `%m`) are dropped. With `%f` or `%u` one process is started for each file. An application with no file
  code is started without the files.
- A file handed to an application must be an absolute path or a URL with a scheme, so that no name can be taken by
  the program for an option.
- `MimeType` gives the document types the application opens, and `x-scheme-handler/<scheme>` the URL schemes.
- The entry's `Icon` (a name or a path) is what `lsd` reports as the application's icon.

## 7. What a foreign application does not get

- The Services menu, `NSDocument` behaviour, or AppKit's undo.
- The Jaguar Open and Save panels inside its own windows. It gets them only through the file chooser portal (§3.6).
- Menus in the menu bar, unless its toolkit exports them in one of the ways in §2.
- Access to the pasteboard without the keyboard focus: it uses the Wayland selection, which `pbs` keeps in step with
  the general pasteboard ([services.md §4.2](services.md)).
- A session bus on which it can reach other applications (§3.8).
- Pixel-perfect Aqua. Close is good enough; the test is whether a Jaguar user would notice that it is foreign.

## 8. Limits and open items

Menus:

- A Qt application on Wayland without KDE's platform integration names no surface, so it has no menus in the bar.
  Having found the Registrar's name owned, it also shows no menu bar of its own. The same risk exists for a GTK
  application whose export the bridge cannot read. A design exists and is not built: the WindowServer would tell the
  bridge which menu-less windows each process has, and a registration from a process with exactly one such window
  would be paired with it, never guessed across processes.
- A GTK window that has only an application menu and no menu bar has no global menu (`global_app_menu` is not
  offered).
- Foreign menu items have no icons (`icon-name`, `icon-data` and `disposition` are not read). `GetGroupProperties`
  is not used.
- Key equivalents of foreign menus are shown, not intercepted.
- Qt 5 has not been run; its interfaces are the same as Qt 6's.
- A surface that gives both a GTK and a Qt address sends the bridge two `set`s for one window number; the bridge
  keeps the last.

`dbus-bridge`:

- Match rules are kept and never acted on; there is no `NameOwnerChanged`.
- Stopping the bridge ends every GDBus application (§3).
- `stat(2)` of a `file:` URI is done in line, so a path on a hung mount can stall the bridge (one path a URI, at most
  32 a call). Look-ups in `bootstrapd` are in line too, bounded by its 2 s timeout.
- `SettingChanged` is never sent in practice: the settings are constant, and nothing changes them when the appearance
  or highlight colour changes.

Notifications:

- No markup, sound, action icons, persistence, history, do-not-disturb or per-application settings.
- An icon name maps to a handful of theme icons or the generic application icon; `desktop-entry` is carried and not
  used to fetch the application's icon.
- Urgency has no look of its own. A banner's clock does not pause while the pointer is over it.
- Whether the banner's layer surface is placed under the menu bar's exclusive zone is not established.

Portals:

- Not built: Screenshot, Inhibit, the Notification portal, Account, Camera, Print and the rest; `OpenFile` and
  `OpenDirectory` of OpenURI; `SaveFiles`.
- `ShowItems` does not select the item, and `ShowItemProperties` shows no Get Info window.

XWayland:

- All X applications are one application, "X11"; grouping by process is not built.
- Not exercised: X keyboard focus by key events; the X clipboard and drag between X and Wayland clients (wlroots
  provides them); clicking in an override-redirect menu; the menu bar and the Dock with an X window.
- XWayland is started lazily, possibly after the WindowServer has other threads.
- There is no System Preferences setting for it; the preference key is set with `defaults`.
- There is no "X11" entry in the Applications folder.

Firefox:

- The policy is installed only under `lib/firefox/distribution`. Firefox ESR reads `lib/firefox-esr/distribution`
  and gets no policy.
- On an installed session on hardware Firefox has been seen drawing its own title bar instead of taking the Aqua
  frame ([platforms.md](../dev/platforms.md)); the cause is not established.
- Nothing themed for Qt has been run in a session (§5.6).

Look:

- The session does not select the themes: a user copies `settings.ini` and sets the cursor variables.
- The themes are not regenerated when the appearance or highlight colour changes (Graphite, a highlight tint).
- GTK 3's rendering is checked only by colour in the theme smoke; scroll bars are not checked in either GTK.
- No Qt style, and no fontconfig defaults (§5.6, §5.7).

Launch Services:

- An application that needs a terminal (`Terminal=true`) is not listed.
- Localized names are not used.
- No bundle is synthesized for a foreign application, so it has no `Info.plist` and no place in an Applications
  folder; it is found only through `lsd`.
