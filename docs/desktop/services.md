<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Services, inter-process communication and bundles

Status: partly built

This document describes how Otorongo's processes find and talk to each other, the services of a session, application
bundles and preferences. The code is in `Packages/otorongo-ipc` (module `OtoIPC`: the client side and every wire
format), `Packages/otorongo-platform` (`OtoPlatform`: sockets, descriptors, sealed memory, process start) and
`Packages/otorongo-services` (the daemons and tools). How applications that are not Otorongo's own use these services
is in [foreign-apps.md](foreign-apps.md). How the session starts and supervises the services is in
[session.md](session.md).

## 1. Why the inter-process communication is shaped like Mach ports

In Mac OS X 10.2 a process finds a service by asking the bootstrap server for a name and getting a send right back.
After that it talks to the service directly, and can hand rights to other processes inside messages. Otorongo uses the
same model on FreeBSD primitives, so that its services can be reached through real Mach ports under AbyssBSD's macOS
personality ([macos-personality.md](../designs/macos-personality.md)) without a redesign.

| Mach concept | Otorongo |
|---|---|
| bootstrap port, `bootstrap_look_up(name)` | `bootstrapd`'s socket; `look-up {name}` returns a connected socket |
| send right | a connected `SOCK_SEQPACKET` descriptor |
| port right in a message | a descriptor sent as `SCM_RIGHTS` ancillary data |
| out-of-line memory | a descriptor of sealed anonymous memory (`SealedMemory`, §3.3) |
| audit trailer (the sender's user and process) | the kernel's peer credentials of the connection (`LOCAL_PEERCRED`, `SO_PEERCRED`) |
| dead-name notification | end of file on the descriptor |
| a message queued for a service that is not running yet | a connection held by `bootstrapd` until the service checks in (§2.6) |

**There is no message bus, and no `dbus-daemon`.** A session bus gives every process ambient authority over every
other, is a party line anyone can listen on, and puts a large parser in every process with the user's authority. So:

- a service is found by name through `bootstrapd`, and then talked to directly; `bootstrapd` never relays a message;
- distributed notifications are a service that clients subscribe to (`notifyd`, §4.3), not a broadcast medium;
- D-Bus exists only as `dbus-bridge`, which answers foreign applications for the names the desktop itself implements
  and never connects two applications to each other ([foreign-apps.md §3](foreign-apps.md)).

The cost is accepted: a foreign application that needs a real bus for an application-to-application feature loses that
feature.

## 2. `bootstrapd`, the session's name service

`bootstrapd` (`Packages/otorongo-services`, `BootstrapCore`) is the first process `loginwindow` starts. It is a name
service only. Its state is the table of who holds which name, plus the connections it holds for services that are on
their way. It starts no process: `loginwindow` does ([session.md](session.md) §2). It runs one `poll(2)` loop in which
every connection is non-blocking, so no client or service can stall it. The client side is `Bootstrap` in `OtoIPC`.

```
bootstrapd [--socket PATH] [--control-fd N] [--hold SECONDS] [--max-clients N] [--verbose]
```

### 2.1 The socket and the runtime directory

- The runtime directory is `$OTO_RUNTIME_DIR`, else `$XDG_RUNTIME_DIR/otorongo`, else `/var/run/user/<uid>/otorongo`
  (`IPC.runtimeDirPath`). A service makes it if it is missing and refuses it unless it is a directory, owned by the
  user, with mode 0700; a symbolic link at that path is refused. Its parent is not made.
- `bootstrapd` listens at `<runtime directory>/bootstrap.sock`, mode 0600. It is ready when a connection to it succeeds.
- A Unix socket path is limited to 104 bytes on the BSDs (108 on Linux). A path that does not fit is refused, never
  truncated to another socket's name.
- `bootstrapd` keeps at most 256 connections; one more is closed as it is accepted. When it has no descriptors left it
  stops accepting for 0.1 s.
- It exits when its control connection to `loginwindow` closes, or on `SIGTERM`, `SIGINT` or `SIGHUP`, and removes its
  socket. `loginwindow` ends the session if `bootstrapd` exits.

### 2.2 Names

A name is 1 to 64 bytes of `[A-Za-z0-9._-]`, not starting or ending with a dot and with no empty dot-separated part
(`Bootstrap.isValid`). Names are checked as bytes. There are two name spaces:

- A **per-process name** ends in `.<pid>`: its last part is a decimal number of at most 9 digits with no leading zero
  (`menus.com.example.converter.4242`). Only the process with that process identifier, running as `bootstrapd`'s own
  user, may claim it; the test is the peer credentials of the claiming connection.
- A **system name** is every other name (`com.otorongo.pbs`). Only a process that `loginwindow` started for that name
  may claim it, through a granted connection (§2.3).

### 2.3 Requests

Every request and reply is one message (§3) with a `method` field. A reply carries `ok` (a Boolean) and, when refused,
`error` (text).

| Request | From | Meaning |
|---|---|---|
| `check-in {name}` | a service, on a connection it keeps | Claim `name`. Answered `{ok}`. The name is released when the connection closes. A refused claim is answered and the connection closed, so a refused connection cannot try name after name. |
| `look-up {name}` | a client | Answered `{ok, connection}`: a descriptor connected to the service. |
| `list {prefix}` | a client | Answered `{ok, names}`: the names held now that start with `prefix`, sorted. `names` is a packed message whose fields are `"0"`, `"1"`, … |
| `check-in {name}` again | the connection that holds `com.otorongo.dbus-bridge` | Claim a foreign menu name too (§2.5). Answered `{method: claimed, name, ok[, error]}`; a refusal does not close the connection. |
| `release {name}` | the same connection | Give up a name so claimed. Not answered. |
| `grant {name, connection}` | `loginwindow`, on the control connection | The passed connection may claim exactly `name`, a system name. |
| `declare {name}` | `loginwindow` | `name` is started when it is first looked up (§2.6). |
| `withdraw {name}` | `loginwindow` | `name` will not be started (again). |
| `start {name}` | `bootstrapd` to `loginwindow` | A declared name was looked up, and nobody holds it or is about to. |

**Granting a system name.** `bootstrapd` gets one end of a socket pair from `loginwindow` as its control connection
(`--control-fd`, descriptor 3 in a session). For each service it starts, `loginwindow` makes another socket pair, sends
one end to `bootstrapd` with `grant {name}`, and hands the other end to the child as a descriptor named by the
environment variable `OTO_BOOTSTRAP_FD`. That connection may claim exactly that name and nothing else. Holding the
connection is the right: there is no process identifier to race and no token to steal. `Bootstrap.checkIn` takes the
grant once: it removes the variable and marks the descriptor close-on-exec, so nothing the service starts inherits it.
Without a control connection only per-process names can be claimed (development and tests).

**Look-up and peer credentials.** For a look-up `bootstrapd` makes a socket pair, sends one end to the service down its
check-in connection as `{method: connect, name, uid, gid, pid, connection}`, and returns the other end to the client.
The credentials are read from the client's own connection to `bootstrapd`. That is the only place they are true: a
descriptor that has been passed on carries the credentials of whoever made it, so a service that asked the kernel
about the connection it was handed would learn `bootstrapd`'s identity, not the client's. A service that is not
reading its check-in connection is reported as "not taking connections"; `bootstrapd` never waits for it. A name
nobody holds, is about to hold or has declared fails at once.

`Bootstrap.Registration.accept()` gives a service each client as `Accepted {fd, credentials, name}`, with a 2 s send
and receive timeout already set on `fd` (`Bootstrap.requestTimeout`). Every service of the session compares
`credentials.uid` with its own user and closes anyone else's connection.

### 2.4 Without `bootstrapd`

In a nested development run, in tests, or under another compositor there may be no `bootstrapd`. The client library
decides by whether a connection to `bootstrap.sock` succeeds. Without it:

- `Bootstrap.checkIn(name)` listens on `<runtime directory>/<name>.sock` (mode 0600) and takes each client's
  credentials from the socket itself;
- `Bootstrap.lookUp(name)` connects there;
- `Bootstrap.list(prefix:)` lists the sockets in the runtime directory that accept a connection (a socket file a crash
  left behind is not a service).

A socket file already at the path is replaced only when nobody is listening on it. A live service there is
`EADDRINUSE`: a second instance never takes over the first's clients.

### 2.5 Foreign menu names

`dbus-bridge` serves the menus of each GTK or Qt window as a MenuWire service (§4.1) under
`menus.<app>_w<window>.<pid>`, where the process identifier is the foreign application's, not the bridge's
(`ForeignMenuWire.address`). The per-process rule would refuse that, so there is one exception: the connection that
holds the system name `com.otorongo.dbus-bridge` may claim further names of exactly that shape
(`ForeignMenuWire.isAddress`) and no other, at most 256 of them. Each claim is refused if someone else holds the name,
and released by `release` or when the connection closes.

The trust is the channel's, not a process identifier's: that connection is the end of the private socket pair
`loginwindow` granted to the process it started for the name. The underscore never occurs in an application's own
MenuWire name (`MenuWire.slug` never produces one), so the bridge cannot take an application's name; and a client that
tries to claim a name of that shape still meets the per-process rule.

### 2.6 Start on demand, and a service on its way

- A service declared to `bootstrapd` (`declare`) is started at its first look-up: `bootstrapd` sends `start {name}` to
  `loginwindow`, which starts the process and grants it the name. `loginwindow` declares the services it reads from
  launch-agent property lists (`launchd.plist(5)`'s key names `Label`, `ProgramArguments`, `MachServices`, `KeepAlive`,
  `Disabled`; the reader is described in [session.md](session.md) §2.7). An installed session reads them from
  `PREFIX/share/otorongo/LaunchAgents`, which the session launcher passes as `--agents`; the reader's built-in
  default, `/usr/local/Otorongo/System/Library/LaunchAgents`, is installed by no package. A service that exits is started
  again at the next look-up, within `loginwindow`'s restart budget; one it gives up on is withdrawn. Launch Services
  (`lsd`) is started this way.
- A name is **expected** while a granted connection for it is open and not yet checked in, or from a `start` until the
  grant that answers it. A look-up of an expected name is answered at once, like any other. The client has its end
  immediately; `bootstrapd` keeps the service's end and hands it over when the service checks in. What the client sends
  meanwhile waits in the socket, as a message to a Mach service that is not running yet waits in its port.
- If the service does not come (its grant closes unused, the name is withdrawn, or 10 s pass) `bootstrapd` closes its
  end and the client reads the end of the connection. At most 32 connections are held for one name and 128 in all;
  beyond that a look-up is refused.
- A look-up therefore never waits. Each caller bounds the reply it waits for instead (MenuWire 2 s, `lsd` 5 s).
- `list` names only what is held now, not what is expected.

### 2.7 What `bootstrapd` is not

It has no broadcasts, no name-owner-changed signals, no monitoring and no routing. It does not know what a message
means, because it never sees one.

## 3. Messages and framing

### 3.1 The message (`Msg`)

A message is a small, ordered set of named, typed fields (`Msg` in `OtoIPC`). Integers are big-endian.

```
msg    := magic "OTOM" | version u8 (= 1) | count u16 | field*
field  := nameLen u16 | name (UTF-8) | kind u8 | payload
payload: kind 1 string   len u32 | UTF-8
         kind 2 uint64   u64
         kind 3 bool     u8 (0 or 1)
         kind 4 bytes    len u32 | raw
         kind 5 fd       index u8
```

- A descriptor is not in the byte stream. It travels as `SCM_RIGHTS` ancillary data with the same `sendmsg`, and the
  field records its index in that array, in field order. A message carries at most 16 descriptors.
- Setting a field of an existing name replaces it in place, so packing is deterministic.
- `pack` throws when a name, a value or the field count does not fit its length field; nothing is truncated silently.
- `unpack` takes ownership of the descriptors that arrived. On success the message owns the ones its fields name and
  closes the rest; on error it closes all of them. An index with no descriptor, or one named by two fields, is
  malformed. The reader is bounds-checked: a truncated or hostile frame is an error, never a trap.
- A sender *borrows* a descriptor it attaches (it stays open until the send returns). A receiver *owns* what arrives:
  it takes a descriptor out with `takeFD` (and then closes it) or drops them all with `closeFDs`.
- A subtree travels as a packed `Msg` in a `bytes` field. A list travels as a `Msg` whose fields are named `"0"`,
  `"1"`, … in order.
- Text that must be exact (D-Bus names, notification text, pasteboard types) is carried as `bytes` and refused by the
  reader if it is not valid UTF-8. Every wire and file format is parsed as bytes, never as `String` or `Character`.

### 3.2 Transports

`IPC` in `OtoIPC` has two framings:

- **`.seqpacket`** (the default, and what every service uses): a `SOCK_SEQPACKET` socket, one message per record, sent
  with its descriptors in a single `sendmsg` ending in `MSG_EOR`. A record is at most 64 KiB (`IPC.maxRecord`).
- **`.stream`**: a 4-byte big-endian length goes out in its own `sendmsg` carrying the descriptors, then the body
  follows. A frame is at most 1 MiB (`Msg.maxFrame`).

Rules that hold for both:

- Sockets are close-on-exec from birth, and never raise `SIGPIPE`: a vanished peer is `IPCError.closed`.
- A record that does not fit is a protocol error and the connection is shut down. FreeBSD does not set `MSG_TRUNC` on
  `SOCK_SEQPACKET` and delivers the rest of an oversized record as the next record, so reading on would misparse it.
  The receiver therefore reads one byte more than the limit to detect it on every system.
- More descriptors than a message may carry is a protocol error.
- A connection accepted from a non-blocking listener inherits `O_NONBLOCK` on the BSDs and not on Linux; the server
  sets the mode it wants explicitly.
- `IPC.Server.serveOne` accepts one connection, reads one request and replies. It waits at most 2 s for the request
  and for room to send the reply, so a client that connects and says nothing costs one connection and nothing else.

### 3.3 Large payloads: sealed memory

A payload that does not fit a record travels as a descriptor of sealed anonymous memory (`SealedMemory` in
`OtoPlatform`, made with `memfd_create` on FreeBSD and Linux). The sender seals it against writing, growing and
shrinking. The reader requires those seals and the stated length and refuses anything else (a file, a pipe, memory
that can still change), because reading something another process controls could wait for ever or change under the
reader. MenuWire uses this for long menus (§4.1.4).

Bulk data that is a stream rather than a block (pasteboard contents) goes through a pipe whose end is passed in a
message (§4.2).

### 3.4 What is not built

Not built: an interface description language from which client and server stubs are generated (the role MIG has in
Mac OS X), and a generator that emits a Mach-message variant of each interface for the personality. Each wire format
is written by hand as one file in `OtoIPC`, used by both ends, with its own tests.

## 4. The services

| Service | Name | Program | Started by `loginwindow` as |
|---|---|---|---|
| Name service | `<runtime directory>/bootstrap.sock` | `bootstrapd` | first, before the WindowServer |
| Application menus (MenuWire) | `menus.<app>.<pid>`, per process | each application | — |
| Pasteboard | `com.otorongo.pbs` | `pbs` | a shell process and a service |
| Distributed notifications | `com.otorongo.notifyd` | `notifyd` | a service |
| Launch Services | `com.otorongo.lsd` | `lsd` | a service, on demand |
| D-Bus bridge | `com.otorongo.dbus-bridge` | `dbus-bridge` | a service, kept alive |
| Notification banner | `com.otorongo.notifications` | `NotificationBanner` | a shell process and a service |
| Menu bar (menu extras) | `com.otorongo.SystemUIServer` | `SystemUIServer` | a shell process and a service |
| Dock, Finder | `com.otorongo.Dock`, `com.otorongo.Finder` | `Dock`, `Finder` | shell processes and services |

A *shell process* is one that `loginwindow` hands a connection to the WindowServer's privileged socket
([windowserver.md](windowserver.md) §4.2, [session.md](session.md) §2.4). The Dock, the Finder and SystemUIServer are described
in [shell.md](shell.md) §3 to §5; their names are listed here because they are held through `bootstrapd`.

Two root daemons are outside the session and are reached by a socket path, not through `bootstrapd`:
`auth-helper` and `settings-helper` (§6).

### 4.1 MenuWire: an application's vocabulary

Every application publishes what it can do as a MenuWire service. The menu bar draws its menus from it, the Dock and
`lsd`'s clients ask it to quit, reopen and open files, and `otomenu` (§8) scripts it. The model, the wire, the service
and the client are `MenuModel.swift`, `MenuWire.swift`, `MenuService.swift` and `MenuClient.swift` in `OtoIPC`.
AppKit's side (how `NSMenu` becomes this model) is in [appkit.md](../frameworks/appkit.md) §7.4 and summarized in
§4.1.5. The menu bar's side is in [shell.md](shell.md) §3.4.

#### 4.1.1 The name

`menus.<app>.<pid>`, a per-process name (`MenuWire.serviceName`). `<app>` is the bundle identifier or a name,
lower-cased, with every byte outside `[a-z0-9.-]` replaced by `-` and leading and trailing dots removed; an empty
result is `app`. `MenuClient.resolve` accepts what a person types: the full name, or an application (`converter`
matches `com.example.converter` by its last part) that exactly one live service carries.

#### 4.1.2 The model

| Type | Contents |
|---|---|
| `MenuBarModel` | `appName`; `menus`, the first being the application menu |
| `Menu` | `title`; `items` |
| `MenuItem` | a `Command`, a separator, or a submenu |
| `Command` | `verb` (stable, never localized: `file.duplicate`); `title`; `key` (shown) and `alternateKeys` (answered, never shown); `arguments`; `summary` (one sentence); `writes` (it writes or removes one of the person's files); `state` (`off`, `on`, `mixed`); `image` |
| `KeyEquivalent` | a key (a character stored lower-case, or `backspace`, `forward-delete`, `up`, `down`, `left`, `right`, `enter`, `escape`, `tab`) and modifiers (bit 0 command, bit 1 shift, bit 2 option, bit 3 control). Matching is exact on modifiers. |
| `Argument` | `name`; `type` (`string`, `path`, `integer`, `bool`); `summary` |
| `Enablement` | `enabled`, or `disabled(reason)`: the reason is for a script, which cannot see a greyed item |
| `CommandResult` | `ok(value?)` or `refused(reason)` |

A command is one definition with two routes: the key handler looks its key equivalent up in the model, and the menu is
drawn from the model, so the two never disagree. Enablement is not in the model: whether a command can run now is the
running application's answer.

#### 4.1.3 Requests

One request per connection, except `subscribe`. A request carries `method`; a reply carries `ok` and, when refused,
`error`.

| Method | Fields | Reply |
|---|---|---|
| `describe` | — | `{ok, app, menus}`: the whole model, with each command's enablement and mark |
| `validate` | — | `{ok, commands}`: for every command its `verb`, `enabled` (and `reason`), and `state` |
| `activate` | `verb`, `arguments` (a packed message of name → text) | `{ok, result: "ok"[, value]}` or `{ok: false, result: "refused", error}` |
| `subscribe` | — | `{ok}`; the connection is kept, and `{method: changed}` is pushed down it whenever the vocabulary changes; end of file means the application has gone |
| `opening`, `closed` | `menu` (index of a top-level menu) | The menu is about to be shown, or was put away. An application that fills a menu as it opens does it now and says `changed`. |
| `quit` | — | The application is asked to quit as its Quit command does; `ok` says the request was taken, not that it is done |
| `reopen` | — | As a click on its Dock tile |
| `open` | `files`: a packed list of 1 to 256 absolute paths, each at most 4096 bytes with no NUL | Answered once the application has handled them |
| `service` | a Services request (§4.8) | The provider's result |
| `dockmenu` | — | `{ok[, menu]}`: the items the application adds to its Dock tile's menu, at most 64 counting nested ones |
| `dockactivate` | `verb` | Chooses an item of the Dock menu last returned |

Encoding of a menu: `{title, items}`, where `items` is a packed list and each item has `kind` (`command`, `separator`
or `submenu`). A command carries `verb`, `title`, `summary`, optionally `writes`, `state` (`on` or `mixed`; absent means
off), `image`, `key` (`{mods, key, display}` where `key` is `char:<one character>` or a key's name), `alternates`,
`arguments` (`{name, type, summary}` each), and `enabled` with `reason`. A menu nests at most 16 deep; a reader refuses
more. An item's image is at most 16 points a side (premultiplied BGRA, with a scale).

What the service checks, so that no application has to (`MenuService`): that the verb exists; that the arguments are
exactly the ones the verb declares (every declared argument is required, nothing undeclared is accepted) and parse as
their types (`path` is absolute, `integer` parses, `bool` is `true` or `false`); and that the command is enabled. A
script calling a disabled command is told why, and the application's own code is never reached with something it did
not ask for. For `describe` and `validate` the service validates first and then reads the model again, because an
application sets marks and titles as it validates.

#### 4.1.4 Replies of any size, and never waiting

- A reply of at most 8 KiB goes as one record. A larger one goes as an envelope `{payload, length}`, where `payload`
  is a descriptor of sealed memory (§3.3) holding the packed reply. The largest reply sent or accepted is 4 MiB; a
  larger one is answered with an error. One small record on a fresh connection never makes the application wait for
  its reader.
- The service has no thread. An application folds `MenuService.fd` into its run loop and calls `serviceReadable()`.
  A connection whose request has not arrived is set aside (`waitingConnections`, at most 8, each for 2 s) and the
  application watches those too.
- Subscriber connections are non-blocking. One whose buffer is full is skipped, since a `changed` it has not read is
  already waiting there; one that has gone is dropped. A stalled subscriber cannot block the application.
- A client bounds every call (`MenuClient.timeoutSeconds`, 2 s; the Dock menu 0.5 s). The menu bar must never wait on
  somebody else's program, so each call has a `begin…` form that returns a `PendingReply` whose descriptor the bar
  folds into its run loop; there is a result by the deadline whatever the application or `bootstrapd` does.

#### 4.1.5 What an AppKit application publishes

- Every launched AppKit application offers one MenuWire service. `<app>` in its name is the bundle identifier, or
  the process's name when the program does not run from a bundle.
- Each menu item is a command whose verb is its action's selector name, with `#2`, `#3`, … for further items that
  share the action. A verb stays on its item however the menus change; the verb of an item that has gone chooses
  nothing. Hidden items keep their verbs and are not exported.
- An application with no main menu still offers the service, for `quit`, `reopen`, `open` and `service`.

The rules are AppKit's and are described in [appkit.md](../frameworks/appkit.md) §7.4 (and §7.7 for the Dock menu).

### 4.2 The pasteboard server, `pbs`

`pbs` holds the pasteboards of the session (`PasteboardCore`, `PasteboardServer`). AppKit's `NSPasteboard` is its
client for the general pasteboard ([appkit-exchange.md](../frameworks/appkit-exchange.md) §1); foreign applications reach the same contents
through the Wayland selection.

**Where it stands.** `pbs` is a client of the Wayland protocol `ext-data-control-v1`, which reads and sets the
selection with no window and no input. The WindowServer offers that protocol only on its privileged socket, so
`loginwindow` starts `pbs` as a shell process. The WindowServer itself talks to no service. `pbs` exits when the
WindowServer goes or when `bootstrapd` does.

**Trust.** Any process of the session's user can read and set the pasteboard through `pbs` without having the
keyboard focus, as on a Mac. That is what the privileged socket withholds on the Wayland side, and `pbs` gives it to
the user's own processes on purpose. A connection from another user is closed.

**The wire** (`PasteboardService` in `OtoIPC`). An application uses two connections: the one it looked up carries what
it asks, and a second, whose far end it sends with its first message, carries what `pbs` tells it, so neither waits
behind the other. Every message is one record with an `op`. Data goes through pipes, never in a message.

| From the application | Fields | Answer |
|---|---|---|
| `hello` | `events`: a descriptor | none |
| `open` | `name` | `{count, types}`: the change count and what is on it; the client hears of its changes from now on |
| `clear` | `name` | `{count}`: new, empty contents, owned by the client |
| `declare` | `name`, `types` | none: the client's contents now have these types too (promises) |
| `give` | `name`, `type`, `size`, `data`: a descriptor | none: `pbs` reads it to its end and keeps the data if `size` bytes came |
| `read` | `name`, `type`, `into`: a descriptor | none: whoever has the data writes it there and closes it |

| From `pbs`, on the events connection | Fields | Meaning |
|---|---|---|
| `changed` | `name`, `count`, `types` | what is on the pasteboard now |
| `send` | `name`, `type`, `into`: a descriptor | write that type's data there and close it (a promise is called in) |

A refused name is answered with no `count`. A type list is the type names each followed by a zero byte. A type name is
1 to 255 bytes of printable ASCII; a list holds at most 64.

**Lazy data.** `pbs` hands descriptors on. A reader makes a pipe and gives the writing end; it goes to whoever has the
data (the owning application, as `send`, or another program's Wayland offer), or `pbs` writes what it keeps. The only
bytes `pbs` holds are its own copy.

**What outlives its owner.** Another program's selection is read as soon as it is made, and put back as `pbs`'s own
selection when that selection goes empty, which is what the program's quitting looks like. An Otorongo application
keeps its promises while it runs and gives them over before it quits; what it had not given when it goes is lost.

**Types.** AppKit knows a type by a uniform type identifier and the Wayland selection by MIME types. `PasteboardWire`
holds the one table both sides use:

| Type | Offered as |
|---|---|
| `public.utf8-plain-text` | `text/plain;charset=utf-8`, `UTF8_STRING`, `text/plain` |
| `public.file-url`, `public.url` | `text/uri-list` |
| `public.png` | `image/png` |
| `public.tiff` | `image/tiff` |
| `com.adobe.pdf` | `application/pdf` |
| `public.rtf` | `text/rtf`, `application/rtf` |
| `public.html` | `text/html` |

A type not in the table goes by its own name in both directions. The X selection targets that are not data
(`TARGETS`, `TIMESTAMP`, `MULTIPLE`, `SAVE_TARGETS`, `DELETE`) are never types. `pbs` marks its own selections with a
MIME name `application/x-otorongo-source;pbs.<pid>.<random>`, so that it never takes its own offer for another
program's; that name is never a type.

**Limits** (`PasteboardLimits`, `TransferLimits`):

| Limit | Value |
|---|---|
| One type's data | 16 MiB |
| All data kept | 64 MiB |
| Types on one pasteboard | 64 |
| Named pasteboards | 32, the general one always there |
| A pasteboard's name | 128 bytes |
| Readers waiting for one type | 16 |
| Transfers at once | 64 |
| A transfer that moves nothing | ends after 5 s |
| A transfer in all | ends after 30 s |
| Client connections | 128 |
| Messages taken from one client per turn | 64 |

- A client that takes no messages is dropped; nothing in `pbs` waits for any peer.
- An emptied selection is held back 20 ms before the Wayland selection is emptied, so that a copy (a clearing, then
  its types) is one change of selection for other programs.
- A selection that a password manager marks with the MIME name `x-kde-passwordManagerHint` is passed on to readers but
  never copied, so it does not outlive its owner.
- The general pasteboard's name is `Apple CFPasteboard general`.

### 4.3 Distributed notifications, `notifyd`

`notifyd` (`NotifyCore`, `NotifyServer`) carries `DistributedNotificationCenter`'s notifications between processes of
one user. It is an ordinary service, not a shell process. It does not provide `notify(3)` tokens.

One connection per process; messages go one way each and none is answered (`NotifyWire`):

| Message | Fields | Meaning |
|---|---|---|
| `watch` | `name` (optional) | tell me of this name; with no name, of every name |
| `unwatch` | `name` (optional) | stop |
| `post` | `name`, `object` (optional), `info` (optional), `immediately` | post it |
| `note` (from `notifyd`) | the same | sent to every connection that watches the name, the poster's among them |

- `name` is 1 to 255 bytes and `object` at most 1024 bytes, both UTF-8 carried as bytes and refused if they are not.
  `info` is a property list of at most 48 KiB that only the programs at the two ends read; `notifyd` forwards it
  unread. A receiver reads only an XML property list from another program, and off its serving thread: a small binary
  list can name one object many times over and cost seconds and hundreds of megabytes to expand.
- Subscribers filter by name in `notifyd`, so a process hears only what it watches. A connection may watch 1024 names.
- Posting is rate-limited per connection: 200 posts a second sustained, 400 at once. A post over the rate is dropped
  and the poster is not told.
- Delivery is not promised. A connection with no room for a message misses it; nobody else waits.
- `notifyd` serves 256 connections and takes at most 32 messages from one per turn. A message that makes no sense
  costs its sender the connection.

Used by: AppKit's distributed notification centre ([appkit-exchange.md](../frameworks/appkit-exchange.md) §7, which
also holds the client's rule for connecting again after `notifyd` restarts). For example, the Dock pane of System Preferences posts
`org.otorongo.dock.prefchanged` and the Dock follows it.

### 4.4 Launch Services, `lsd`

`lsd` (`LaunchServicesCore`) is the session's one launcher and its index of applications. Its clients are anything
that opens an application: `open` (§8), the Dock, the Finder, AppKit's `NSWorkspace`, and `dbus-bridge`'s portals. It
is an ordinary service with no privileged display to pass on, started on demand from
`org.otorongo.lsd.plist` (§2.6). It answers one request at a time; a client that says nothing is dropped at 2 s.

#### 4.4.1 The index

The index is built by reading folders, in this order; where two applications have one identifier, the first found is
the one.

1. **Bundles** (`*.app`) in the application folders: `$OTO_APPLICATION_DIRS` (colon-separated absolute paths), by
   default `~/Applications`, `/usr/local/Applications`, `/Applications`, `/System/Applications`. Applications install
   in `/usr/local/Applications`, because that is where FreeBSD's packages may write.
2. **Desktop entries** (`*.desktop`) in `applications/` under `$XDG_DATA_HOME` (default `~/.local/share`) and each of
   `$XDG_DATA_DIRS` (default `/usr/local/share:/usr/share`). This is how applications from ports appear
   ([foreign-apps.md §6](foreign-apps.md)).

Folders are looked into 3 levels deep, hidden names are skipped, and at most 4096 files are examined in one scan.
The index is not watched. It is read at start, again when a look-up fails or names something that is no longer there,
and at the first page of every `list` and `services` request, so an application just installed is found.

What is read from a bundle's `Info.plist` is in §5.2.

#### 4.4.2 Requests

One request on each connection (`LaunchWire`). A reply is `{ok: true, …}` or `{ok: false, error}`.

| Request | Fields | Reply |
|---|---|---|
| `launch` | a target; `files` (absolute paths or URLs, at most 256, each at most 4096 bytes) | the process identifier of each process started |
| `find` | a target | the application: `identifier`, `name`, `path`, `icon`, `isAccessory` |
| `identify` | `pid` | which application a running process is |
| `identify-all` | up to 32 process identifiers | `app<n>` for each one known, up to `answered`: it stops early rather than outgrow a record, and is asked for the rest |
| `handler` | a file's path | which application opens it |
| `scheme` | a URI scheme in lower case | which application opens URLs of it |
| `list` | `offset` | every application, a page at a time, with `more` |
| `services` | `offset` | every `NSServices` entry every application declares, a page at a time |

A target is an identifier, a name (the name people see or the bundle's file name, whatever the case), or a path. A
path ending `.app` need not be in the index. A desktop entry's path is taken only when it is indexed, because any
other entry could name any command. A call waits at most 5 s (`LaunchWire.timeout`).

**Which application opens a document.** The type is told from the file name's extension alone, by a table in
`DocumentTypes`; no file is opened to guess. A bundle that names the extension in `CFBundleTypeExtensions` wins; then,
by media type, a bundle before a desktop entry, in the order found. A text type that nothing opens falls back to
`text/plain`. A file with no extension, or one not in the table, has no type and nothing opens it. A URL scheme is
handled by the application that lists `x-scheme-handler/<scheme>` among its media types, a bundle before a desktop
entry.

**Which application a process is.** By its executable: a bundle the executable is inside, else the one desktop entry
that runs that very program (none when several do, as for a shell or an interpreter). Failing that, what `lsd` itself
started under that process identifier.

#### 4.4.3 Launching

An application is started detached, in a session of its own, and never through a shell.

- `Spawn.detached` closes every descriptor above 2 in the child.
- `WAYLAND_SOCKET` and `OTO_BOOTSTRAP_FD` are removed from its environment, so a launched application never inherits
  the privileged display or a grant of a service name.
- It starts in the user's home folder, or in a desktop entry's `Path`.
- A bundle's program gets the files as trailing arguments, which must be absolute paths, and the variable
  `OTO_OPEN_FILES` set to their count. The program takes the variable out of its own environment once read. `lsd`
  removes it from everything else it starts, so a bundle started any other way takes none of its arguments for files.
  What AppKit does with it is in [appkit-exchange.md](../frameworks/appkit-exchange.md) §5.
- A desktop entry's `Exec` is expanded to an argument vector at each launch (one process, or one for each file when
  `Exec` takes a single file).

A running application is not started again by `lsd`'s clients: the Dock and `open` ask it to reopen or to open files
over MenuWire (§4.1.3).

### 4.5 The D-Bus bridge

`dbus-bridge` holds `com.otorongo.dbus-bridge`. On its Otorongo side it takes one-way messages from the WindowServer
that say where a foreign window's menus are (`ForeignMenuWire`: `set`, `clear`, `x11`), serves those menus as MenuWire
services under foreign menu names (§2.5), and accepts the notification banner's connection (§4.6). Everything it does
for foreign applications is described in [foreign-apps.md §2 and §3](foreign-apps.md).

### 4.6 Notifications of foreign applications

Foreign applications post desktop notifications to `dbus-bridge`, which keeps each one's life (owner, clock, signals).
The banner that shows them is the shell process `NotificationBanner` ([foreign-apps.md §3.9](foreign-apps.md)). The banner connects to
the bridge, not the other way: it looks up `com.otorongo.dbus-bridge` and says `hello`, so the bridge never looks up,
connects to or waits for anyone. One record each way, none answered (`NotificationWire`):

| Direction | Message | Meaning |
|---|---|---|
| banner → bridge | `hello {role}` | I am the banner; send me what is live |
| | `invoked {id, action}` | the person pressed an action's button |
| | `dismissed {id}` | the person clicked the banner away |
| bridge → banner | `post {id, app, summary, body, icon, image?, urgency, actions, expire, resident, category, entry}` | show this; one with an id already shown replaces it where it stands |
| | `close {id}` | take this one away |

Limits checked at both ends: application name 64 bytes, summary 256, body 1024, icon (a name or a path) 256, 4 actions
with key and label of 64 bytes each, category 64, desktop entry 128, an image of at most 64 × 64 pixels (premultiplied
BGRA), and a stay of at most 10 minutes. Text is UTF-8 carried as bytes and refused if it is not.

The banner holds `com.otorongo.notifications` only as its grant from `loginwindow`; nothing looks that name up.
Otorongo's own applications have no notification interface of their own: Mac OS X 10.2 has none.

### 4.7 Menu extras

The items at the right of the menu bar (clock, volume and others) are drawn by the menu bar for helper processes that
hold a connection to `com.otorongo.SystemUIServer` (`MenuExtraWire`). A helper sends `item` (order, title, image and
highlighted image, optional width, and a menu in MenuWire's encoding), again whole whenever any of it changes. The bar
sends `choose` (a verb), `click` (an item with no menu was pressed) and `opening`. When the connection ends the item
goes. This wire is private to Otorongo. The menu bar's side is in [shell.md](shell.md) §3.7.

### 4.8 Services (the Services menu)

An application that provides services declares them under `NSServices` in its `Info.plist`; `lsd` lists them
(`services`, §4.4.2). A request to a provider is one more MenuWire method, `service`, on the provider's
`menus.<app>.<pid>` (`ServiceWire`). It carries the `NSMessage` and `NSUserData` of the entry and what the sender put
on its pasteboard as (type, bytes) items; the reply carries what the provider left for the sender to read back, or
the provider's refusal. The pasteboard travels in the request, not by name, because a named pasteboard is a process's
own (only the general one is shared). The items of one request or reply together take at most 40 KiB, and there are
at most 16; a larger selection is refused as the sender's error rather than cut. AppKit's side is in
[appkit-exchange.md](../frameworks/appkit-exchange.md) §3; a client keeps `lsd`'s list of services for 10 seconds
and waits at most half a second for it, so the Services menu never waits on the launcher.

### 4.9 Services that are designed and not built

| Service | Design |
|---|---|
| Native portal | Not built: a service `com.otorongo.portal` that returns a file as a descriptor to a sandboxed native application. The file chooser, open-URI and settings portals exist only for foreign applications, in `dbus-bridge`. |
| Search | Not built: `com.otorongo.mds`, a per-user metadata and content index with importer plug-ins per document type, each run sandboxed in Capsicum because importers parse untrusted files; the index stays in the user's home folder and never leaves the machine. |
| Network discovery | Not built: Rendezvous through `mDNSResponder` (Apache-2.0, from ports) and `dns_sd.h`. |
| Printing | Not built as a service: the print panel is to talk to CUPS, as Mac OS X 10.2 does. |
| Fonts | There is no font server. Fonts are found in process through fontconfig ([text.md](../frameworks/text.md)). |
| Sandboxed views | Not built: a `bootstrapd` view restricted to an allowlist of names, for jailed or sandboxed applications. |

### 4.10 Names that differ only in case

The Finder has two names that differ only in the case of one letter, and they are different things:

| Name | What it is |
|---|---|
| `com.otorongo.Finder` | the system name `loginwindow` grants the Finder (`--shell-service com.otorongo.Finder=PATH`); the Finder holds it and nothing looks it up |
| `com.otorongo.finder` | the Finder's bundle identifier (`CFBundleIdentifier`), which `lsd` and the Dock know it by |
| `menus.com.otorongo.finder.<pid>` | the Finder's MenuWire service, made from the bundle identifier; `open` and the portals find the running Finder by this prefix (`MenuClient.finderService`) |

Names are compared as bytes everywhere, so the two never match each other.

## 5. Bundles

### 5.1 Layout

Every native application is a bundle with a `Contents/Info.plist`. A property list is what Mac developers expect
(`CFBundleIdentifier`, document types, `NSServices`), and the same keys mean the same things in a Mach-O bundle under
the personality, so Launch Services, the Dock and the Finder see one world.

```
Name.app/
  Contents/
    Info.plist
    PkgInfo                 "APPL????"
    FreeBSD/Name            the executable (Contents/Linux/Name on a Linux development host)
    Resources/              icons, resource bundles of the package, other resources
```

**The executable is in `Contents/FreeBSD`, not `Contents/MacOS`.** The stock Foundation of the Swift toolchain finds
an application's `Info.plist` and resources (`Bundle.main`) only from a folder named for the platform; from
`Contents/MacOS` its identifier and resources are nil. Otorongo changes no Foundation code. `lsd` launches
`Contents/MacOS/<name>` when there is nothing else, which is enough for a script. A Mach-O bundle's `Contents/MacOS`
belongs to the personality, which has its own Foundation.

Resources are found by Foundation's `Bundle`: `Bundle.main` for `Contents/Resources`, and `Bundle.module` for a
SwiftPM target's resource bundle, which `otorongo-bundle` copies into `Contents/Resources`
(`Package_Target.bundle` on FreeBSD, `Package_Target.resources` on Linux).

### 5.2 `Info.plist` keys

| Key | Read by | Use |
|---|---|---|
| `CFBundleExecutable` | `lsd` | Required: a file name (no slash). A bundle without a readable property list naming an executable that exists is not an application. |
| `CFBundleIdentifier` | `lsd`, Foundation | The application's identity; its MenuWire name is made from it. |
| `CFBundleDisplayName`, `CFBundleName` | `lsd` | The name people see, in that order, else the bundle's file name. |
| `CFBundleIconFile` | `lsd` | A file in `Contents/Resources`, as named or with `.png` or `.icns` added. |
| `LSUIElement` | `lsd` | True: an accessory, with no Dock tile and no menu bar. |
| `CFBundleDocumentTypes` | `lsd` | Each entry's `CFBundleTypeExtensions` (lower-cased; `*` is ignored, since it would take every file) and `CFBundleTypeMIMETypes`. A URL scheme is claimed as the media type `x-scheme-handler/<scheme>`. |
| `NSServices` | `lsd` | Each entry's `NSMenuItem` and `NSMessage` (required), `NSSendTypes`, `NSReturnTypes`, `NSKeyEquivalent`, `NSUserData`, `NSTimeout`. At most 32 entries an application, 16 types an entry, 256 bytes a string. |
| `NSPrincipalClass` | written by `otorongo-bundle` | `NSApplication` by default. |
| `OTOArchitectures` | written by `otorongo-bundle` | The instruction set of the executable (`amd64` or `aarch64`), the host's unless told. `OTO*` keys hold Otorongo's own facts. Nothing reads this key yet. |
| `CFBundleInfoDictionaryVersion`, `CFBundlePackageType`, `CFBundleSignature`, `CFBundleDevelopmentRegion`, `CFBundleShortVersionString`, `CFBundleVersion` | written by `otorongo-bundle` | As on a Mac. |

An `Info.plist` larger than 1 MiB is refused. XML and binary property lists are both read.

### 5.3 Making a bundle

`otorongo-bundle` (`Packages/otorongo-devtools`, `BundleCore`) turns a built SwiftPM product into `Name.app`: it
copies the executable and the package's resource bundles and writes the property list, with options for document
types, services, an icon and extra resources. See [otorongo-bundle(1)](../man/otorongo-bundle.1),
[applications.md](applications.md) §9 and [packaging.md](../dev/packaging.md) §5.

### 5.4 What is not built

Not built:

- **Fat bundles.** ELF has no fat format. The design is that `Contents/FreeBSD/Name` is either a single ELF file or a
  small stub that executes `Contents/FreeBSD/<arch>/Name`, so that one `.app` serves both instruction sets, with
  `OTOArchitectures` listing them.
- **`.framework` bundles** (`Versions/A/{Name.so, Resources}` with `Current` links, Swift modules inside).
- **`Contents/Frameworks` and `Contents/PlugIns`** (private frameworks, menu extras, preference panes and services as
  loadable bundles).
- **`CFBundleURLTypes` and `LSMinimumSystemVersion`**: neither is read.
- **Mach-O bundles**: they belong to the personality.

## 6. Privileged helpers

Anything that needs root is a small root daemon that an unprivileged program asks over a Unix socket. The rules are
the same for every helper:

- The socket is reachable by every user (mode 0666), so the helper asks the kernel who called on every connection
  (`UnixSocket.peerCredentials`) and never trusts an identity the caller sends.
- A request is a closed set of typed plans parsed from bytes with every field checked, never a command string.
- The helper is not reached through `bootstrapd`: it is outside the session and outlives it.
- Authentication appears in one place for the person: the padlock in System Preferences, which asks for a password
  through PAM once per unlock, and the login window and lock screen.

The two helpers are described in [session.md](session.md):

| Helper | Socket | Described in |
|---|---|---|
| `auth-helper` | `/var/run/otorongo/auth.sock` (`OTO_AUTH_SOCKET`) | [session.md](session.md) §4: the PAM conversation for the login window and the lock screen, each conversation in a child process |
| `settings-helper` | `/var/run/otorongo/settings-helper.sock` (`OTO_SETTINGS_SOCKET`) | [session.md](session.md) §9: who may ask (root or a member of `wheel`, checked afresh for every request and before the request is read), the padlock's keys, and the plans (`setTime`, `setTimeZone`, `setHostName`, `setSharing`). The wire types are `SettingsPlan` and `HelperRequest` in `OtoIPC`. The pane's side is in [applications.md](applications.md) §7.3. |

Neither wire uses `Msg` (§3.1): each is its own small byte format with a version, one request and one reply per
connection.

## 7. Preferences

Preferences are `UserDefaults` domains. A domain is one property list named after its identifier,
`<domain>.plist`, in `$XDG_CONFIG_HOME` when that is an absolute path and in `~/.config` otherwise. That is where the
stock Foundation's `UserDefaults` reads and writes, and Otorongo keeps that location so that it changes no Foundation
code. There is no `~/Library/Preferences`.

- There is no preferences daemon. A program reads the file; `UserDefaults` sees an external edit after
  `synchronize()`.
- A write goes to a temporary file in the same folder and is renamed over the old one, so a reader or a watcher never
  sees half a file. Programs that must follow a setting while they run watch the files they use.
- Files are read as bytes and parsed as XML or binary property lists.
- [defaults(1)](../man/defaults.1) (`Packages/otorongo-devtools`, `DefaultsCore`) reads and writes domains with Mac OS
  X's syntax: `read`, `read-type`, `write` (with `-string`, `-int`, `-float`, `-bool`, `-date`, `-data`, `-array`,
  `-array-add`, `-dict`, `-dict-add`), `delete`, `domains`, `export`, `import`. A domain that holds a slash is taken
  as a path to a property list.

Theme files are property lists too ([appearance.md](../frameworks/appearance.md) §7). `UserDefaults` as AppKit
applications use it is in [appkit-exchange.md](../frameworks/appkit-exchange.md) §8.

## 8. Command-line tools

| Tool | Package | What it does |
|---|---|---|
| [open(1)](../man/open.1) | `otorongo-services` | `open Some.app [file…]`, `open -a NAME [file…]`, `open -b IDENTIFIER [file…]` start an application through `lsd`. `open FOLDER…` shows folders in the running Finder (a MenuWire `open`). `open DOCUMENT…` asks `lsd` for the handler of each plain file and launches it with the file. |
| `otomenu` | `otorongo-services` | `otomenu list` names the applications publishing menus; `describe APP` prints the vocabulary (verbs, keys, arguments); `validate APP` prints what can run now and why not; `run APP VERB [NAME=VALUE …]` invokes one verb. Output is line-oriented. `run` exits 0 on `ok`, 1 on `refused` (the reason on standard error), 2 when the application could not be reached. |
| [defaults(1)](../man/defaults.1) | `otorongo-devtools` | Preference domains (§7). |
| [otorongo-bundle(1)](../man/otorongo-bundle.1) | `otorongo-devtools` | Makes a bundle (§5.3). |

Because every menu command is a typed verb, MenuWire is also the scripting surface: `otomenu run finder go.to-folder
path=/usr/local` does what choosing the menu item does.

## 9. Limits and open items

`bootstrapd` and the IPC:

- A service that never checks in is left running when the 10 s wait for it runs out.
- There are no per-user launch agents, and no launch agents without `bootstrapd`.
- A component looked up before `loginwindow` has reached it in its start order is not "on its way": the look-up fails.
- There is no generated-stub interface language and no sandboxed view of the name space (§3.4, §4.9).
- The limits marked as chosen in the code (`maxHeld`, the pasteboard's and `notifyd`'s limits, the 48 KiB property
  list) are first values, not measured ones.

Pasteboard:

- Only the general pasteboard goes through `pbs`. The wire carries names, but AppKit attaches only the general one;
  the find, font and ruler pasteboards are each process's own. A drag's data never goes through `pbs`: it travels on
  the application's own data-device connection.
- A program that dies, or ends without giving its promises over, loses what it had only promised. Another program's
  copy is lost if the program goes before `pbs` has read it.
- Another program emptying the selection cannot be told from its quitting, so its last copy is put back.
- Two applications each reading the other's data on their main threads at once each wait a second and get nothing.
- Types match exactly, not by conformance. A copy that mixes files and web addresses puts only one kind in
  `text/uri-list`.
- An application that has fallen back from `pbs` to the Wayland selection (when `pbs` is absent or silent for 1 s)
  does not return to it.

`notifyd`:

- One process of the user's can take every one of the 256 connections. Watching is not rate-limited. `notifyd` logs a
  line for each message that makes no sense, without bound.
- A name or object over the size limits is not delivered, even to the poster.

Launch Services:

- The index is not watched (no kqueue watch of the application folders); it is read again on demand (§4.4.1).
- There is no database of the user's choices: no "Open With" default, no `mimeapps.list`, no default-browser setting.
  The first application found that says it opens a type is the one.
- A document's type comes from its extension only.
- Localized names in desktop entries and bundles are not used.
- `lsd` answers one client at a time.
- A bundle gets its files as arguments at launch only; a URL can be given to a desktop entry's application but not to
  a bundle's program.

Bundles: see §5.4.
