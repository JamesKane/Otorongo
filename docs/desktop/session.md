<!-- SPDX-License-Identifier: BSD-2-Clause -->

# The session

Status: partly built

How an Otorongo session starts, runs and ends: `loginwindow`, the login window, authentication, the
session on a virtual terminal, the rc scripts, the screen lock, and the two root helpers. The compositor
is in [windowserver.md](windowserver.md); the services a session runs are in [services.md](services.md);
the shell is in [shell.md](shell.md). The command a person or rc runs is `otorongo-session`
([man page](../man/otorongo-session.8)).

## 1. The parts

| Part | Runs as | Where | What it does |
|---|---|---|---|
| `otorongo_session` (rc script) | root, then the user | `ports/x11/otorongo/files/otorongo_session.in` | Takes the virtual terminal, starts `otorongo-session` as the user (§6) |
| `otorongo-session` | the user | `tools/install/otorongo-session.in` | Names the installed components and replaces itself with `loginwindow` (§2.1) |
| `loginwindow` | the user | `Packages/otorongo-shell`, targets `loginwindow` and `LoginWindowCore` | The session leader: starts, supervises and ends everything (§2) |
| `oto-greeter` | the user | `Packages/otorongo-shell`, `oto-greeter` and `GreeterCore` | The login window (§3) |
| `oto-lock` | the user | `Packages/otorongo-shell`, `oto-lock` and `LockCore` | The screen lock (§7) |
| `auth-helper` (`otorongo_authd`) | root | `Packages/otorongo-services`, `auth-helper` and `AuthHelperCore` | Answers the PAM conversation (§4) |
| `settings-helper` (`otorongo_settings_helper`) | root | `Packages/otorongo-services`, `settings-helper` and `SettingsHelperCore` | Applies system-wide settings behind the padlock (§9) |
| seatd | root | the system's package | Gives the session's WindowServer the display and input devices (§5) |

**`loginwindow` runs as the user whose session it is.** Nothing with a window, a theme or a font runs
as root. The price is that the login window can only log that one user in (§12).

## 2. `loginwindow`, the session leader

### 2.1 Command line

    loginwindow (--autologin | --greeter PATH [ARG ...] [--])
                [--windowserver PATH] [--headless]
                [--bootstrapd PATH | --no-bootstrapd]
                [--shell PATH ...] [--service NAME=PATH ...] [--shell-service NAME=PATH ...]
                [--lock PATH | --no-lock] [--login-items PLIST] [--agents DIR ...] [--relogin]
    loginwindow --activate-vt N
    loginwindow --vt-active

| Option | Meaning |
|---|---|
| `--autologin` | Start the session at once, with no login window. For development and kiosks |
| `--greeter PATH [ARG ...]` | Run the login window first; the session starts when it says who logged in (§3) |
| `--windowserver PATH` | The compositor; `WindowServer` on `PATH` by default |
| `--headless` | The WindowServer runs with no display (tests) |
| `--bootstrapd PATH`, `--no-bootstrapd` | The name service. Without one the session runs, and services fall back to sockets in the runtime directory |
| `--shell PATH` | A shell process: it gets the privileged connection (§2.4) |
| `--service NAME=PATH` | A service that may claim the system name NAME |
| `--shell-service NAME=PATH` | One process that is both |
| `--lock PATH`, `--no-lock` | The screen lock. Default: the `oto-lock` beside `loginwindow`, when there is one |
| `--login-items PLIST` | Another file than the preferences domain's (§2.6) |
| `--agents DIR` | Launch-agent property lists (§2.7) |
| `--relogin` | When the session ends, start over (§8.2) |
| `--activate-vt N`, `--vt-active` | The virtual-terminal steps of the rc script (§5.2). They start no session |

One of `--autologin` and `--greeter` is required.

The installed `otorongo-session` script runs `loginwindow` with: the WindowServer from `PREFIX/bin`;
`bootstrapd`; the launch agents in `PREFIX/share/otorongo/LaunchAgents` (which start `lsd`); the lock
`oto-lock`; the services `com.otorongo.notifyd` and `com.otorongo.dbus-bridge`; and the shell services
`com.otorongo.pbs`, `com.otorongo.SystemUIServer`, `com.otorongo.Dock`, `com.otorongo.notifications`
(the banner) and `com.otorongo.Finder`, in that order. Components are in `PREFIX/libexec/otorongo`; the
Finder is in `PREFIX/Applications/Finder.app`. The script reads `OTO_AUTOLOGIN`, `OTO_HEADLESS`,
`OTO_RELOGIN`, `OTO_PREFIX`, `OTO_APPLICATION_DIRS` and `OTO_AGENTS`; the man page describes them.

### 2.2 Start order

1. The runtime directory is prepared (§10) and `XDG_RUNTIME_DIR` is set.
2. **`bootstrapd`**, with its end of a control connection as descriptor 3. It is ready when its socket
   accepts a connection.
3. Services that start on demand are declared to `bootstrapd`, before anything runs that could look one
   up.
4. **The WindowServer**, as `WindowServer run|headless --socket … --privileged-socket … --x-display-file …`.
   It is ready when both of its sockets accept a connection. If it published an X display name, every
   later process is given it as `DISPLAY` (§10).
5. **The login window**, when `--greeter` was given, run to its answer (§3).
6. **The components**, in the order given: launch agents that are kept alive first, then the command
   line's shell processes and services.
7. **Login items**, once each, detached (§2.6).
8. The control socket (§2.5) and the signal pipe. The log then says `session is up (n of m component(s)
   running)`.

**Readiness is "the socket accepts a connection", never "the file exists".** `bind` makes the file and
`listen` is a separate call; a client that connects in between is refused. While it waits,
`loginwindow` also watches the process's exit, so one that dies is noticed at once. The wait is at most
10 s.

### 2.3 Supervision

Every child is a descriptor that becomes readable when the child exits (a process descriptor from
`pdfork` on FreeBSD, a pidfd on Linux). Supervision is one `poll(2)` loop over those descriptors, the
signal pipe, the control socket and `bootstrapd`'s control connection. Nothing polls process ids or
sleeps.

- **The WindowServer and `bootstrapd` are the session.** When either exits the session ends and nothing
  is restarted.
- **Any other component that exits is started again**, unless it has failed 5 times in a row; a run of
  5 s or more counts as healthy and clears the count (`RestartPolicy`). A component that gives up, or
  that cannot start, is *disabled* for the rest of the session with the reason in the log; the session
  goes on. A disabled service's name is withdrawn from `bootstrapd`, so look-ups of it fail at once.
- **A component whose WindowServer is leaving has not failed.** The WindowServer drops its clients
  before its own exit is visible, and the order two exits are seen in is not the order they happened.
  So before a component's exit is judged, `loginwindow` asks with a zero-timeout poll whether the
  WindowServer's exit is already pending.
- **A service that starts on demand** (`ComponentSpec.onDemand`) starts when `bootstrapd` says its name
  was looked up, and again when it is looked up after it exited. `bootstrapd` may ask only for what the
  session declared.
- **The screen lock** starts only on request (`ComponentSpec.onRequest`) and is not started again when
  it exits (§7).

### 2.4 What a component is given

- **A shell process** gets its own connection to the WindowServer's privileged socket as descriptor 3,
  named by `WAYLAND_SOCKET=3`. `loginwindow` makes the connection, because the WindowServer keeps a
  privileged connection only from its own parent ([windowserver.md](windowserver.md) §4.2). libwayland
  connects through the descriptor and unsets the variable, so nothing the shell process launches
  inherits it. Those get `WAYLAND_DISPLAY`, the ordinary socket. The privileged socket's path is in
  nobody's environment.
- **A service** gets a connection that `bootstrapd` lets claim its system name, named by
  `OTO_BOOTSTRAP_FD`: descriptor 3, or 4 for a process that is a shell process too. A name must be a
  valid system name that no other process owns by rule.
- Every other descriptor above 2 is closed in the child.
- A launch agent can never ask for the privileged connection.

### 2.5 The control socket

`$XDG_RUNTIME_DIR/otorongo/loginwindow.sock`, mode 0600, one request and one reply (an `OtoIPC`
message with a `method`):

| Method | Does |
|---|---|
| `status` | Lists each component as `name=up|down|idle|disabled(restarts)` |
| `logout` | Ends the session (§8) |
| `restart`, `shutdown` | Ends the session, then restarts the computer or turns it off (§8) |
| `lock` | Starts the screen lock, unless it is up (§7) |
| `force-quit` (with `app`) | Calls a hook that nothing sets, so it is always refused. The WindowServer's `force_quit` request ([windowserver.md](windowserver.md) §4.4) is the working path, and no shell program sends it yet |

Who asks: the menu bar's system menu (Log Out, Restart, Shut Down, Lock Screen), the idle lock in
SystemUIServer, and the WindowServer for a hot corner. Any process of the user can connect; the socket's
mode keeps other users out.

### 2.6 Login items and the preferences domain

`loginwindow`'s preferences domain is `org.otorongo.loginwindow`: the property list
`$XDG_CONFIG_HOME/org.otorongo.loginwindow.plist` when that variable is an absolute path, else
`~/.config/org.otorongo.loginwindow.plist`. It holds one key, Jaguar's:
`AutoLaunchedApplicationDictionary`, an array of dictionaries whose `Path` names what to open. Each path
is started once after the components, detached, with the session's environment. A file that is missing
or has another shape gives no items.

### 2.7 Launch agents

A directory of XML property lists with `launchd.plist(5)`'s key names: `Label`, `ProgramArguments`
(the first an absolute path), `MachServices` (at most one name), `KeepAlive` (a Boolean) and `Disabled`.
An agent that is kept alive starts with the session and is restarted like a component; one that is not
starts when its service is first looked up. Where an agent has a label or a service the command line
also gives, the command line's is kept. A file that is too long (over 64 KiB), is not XML or lacks a
usable key is skipped with a complaint in the log. The installation stages one agent,
`org.otorongo.lsd.plist`, into `PREFIX/share/otorongo/LaunchAgents`; the reader's built-in default
directory (`/usr/local/Otorongo/System/Library/LaunchAgents`) is used only when no `--agents` is given.
[services.md](services.md) describes the services themselves.

## 3. The login window

`oto-greeter` is an ordinary AppKit application that `loginwindow` runs after the WindowServer is up
and before any shell component. It gets the ordinary Wayland socket, not the privileged one. It shows
on the session's own screen, over the desktop colour; there is no separate greeter session.

- **Screens** (`GreeterModel`, after Jaguar's login window): the list of people, with the computer's
  name and the Restart and Shut Down buttons; then the chosen person's name and a password field, with
  Go Back; then "Logging In…".
- **The people** are read from `/etc/passwd` as bytes: accounts with a user id from 1000 to 59999 whose
  shell does not refuse logins, shown by the first part of the GECOS field.
- **A wrong password** shakes the panel, clears the field and says "Login incorrect". After three in a
  row the window goes back to the list. When the system cannot check a password at all, the message
  says why and no failure is counted.
- **The password is checked** through `PAM.authenticate` off the main thread (§4).
- **Its answer** is one line on standard output, which `loginwindow` parses as bytes (`GreeterAnswer`):
  `session NAME`, `restart` or `shutdown`. No line means the greeter crashed, and the session does not
  start.
- `loginwindow` starts the session only when NAME is the user it runs as. Any other name ends the run
  with "NAME logged in, but this loginwindow can only start USER's session".
- `--fake-auth NAME:PASSWORD` replaces PAM with one account, `--user NAME[=Full Name]` and
  `--computer NAME` replace the list and the name, and `--scene login-1|login-2|login-3` shows a still
  for the reference checks.

**Automatic login** is `loginwindow --autologin`: `OTO_AUTOLOGIN=1 otorongo-session`, or
`otorongo_session_autologin=YES` in `rc.conf`. No password is asked.

## 4. Authentication: PAM and the authentication helper

The login window, the screen lock and `settings-helper` check a password through
`PAM.authenticate(service:user:password:)` in `OtoPlatform`. PAM is opened at run time (`oto_pam.c`
loads libpam with `dlopen` and declares the handful of calls it uses), so a system without it answers
`unavailable`, never a refusal. A check blocks, and a refusal takes a second or more on purpose: it is
never made on the thread the interface runs on.

The PAM service is `otorongo` when `/etc/pam.d/otorongo` or `/usr/local/etc/pam.d/otorongo` exists, else
`login`. `OTO_PAM_SERVICE` names one outright. The port installs `otorongo` (from
`ports/x11/otorongo/files/otorongo.pam`): the system's `auth`, `account` with `pam_nologin`, `session`
and `password` stacks. Only authentication and the account check are used; **no PAM session is opened**,
since `loginwindow` starts the user's session itself.

### 4.1 Why there is a helper

`loginwindow`, and with it `oto-greeter` and `oto-lock`, runs as the session user. On FreeBSD `pam_unix`
reads `master.passwd`, which only root can read, so for an ordinary user every password, right or
wrong, is refused. Running the login window as root would put the whole interface, with its libraries
and fonts, in a privileged process. Instead one small root process answers the PAM conversation.

### 4.2 Parts

| Part | Where |
|---|---|
| Protocol bytes (`AuthWire`) and client (`AuthHelperClient`) | `Packages/otorongo-platform/Sources/OtoPlatform/AuthHelper.swift` |
| Client choice (the helper when it is there, else PAM in the process) | `OtoPlatform/PAM.swift`, `PAM.authenticate` |
| Decisions (`AuthHelper`: limits, service, user, delay) | `Packages/otorongo-services/Sources/AuthHelperCore` |
| The daemon `libexec/otorongo/auth-helper` | `Packages/otorongo-services/Sources/auth-helper/main.swift` |
| rc script `otorongo_authd` | `ports/x11/otorongo/files/otorongo_authd.in` |

When the service is `otorongo` and the socket (`OTO_AUTH_SOCKET`, default
`/var/run/otorongo/auth.sock`) is present, `PAM.authenticate` asks the helper. With no socket, or a
stale file nobody listens on, it runs PAM in its own process (root, Linux, development). Any other
service name never goes to the helper. The client waits at most 20 s for an answer.

### 4.3 Protocol

One request and one reply, one record each on a `SOCK_SEQPACKET` connection; at most 1024 bytes.

    request  "OAQ" 1   serviceLen u8, service   userLen u8, user   passwordLen u16 big endian, password
    reply    "OAR" 1   status u8 (0 accepted, 1 denied, 2 error)   messageLen u8, message

Limits: the service 32 bytes, the user name 64, the password 512, the message 80 bytes of printable
ASCII. The codec parses bytes, not text, and no field may hold a NUL. The reply's message is the
helper's own words ("service not allowed", "busy", "timed out"), never anything the client sent.

### 4.4 What the daemon does

1. It listens on the socket, mode 0666, in `/var/run/otorongo`, which is root's directory, so nobody
   else can replace the file. The kernel reports each caller's user and process id; they go in the log.
2. For every connection it starts a child, the same program as `auth-helper --conversation`, with the
   connection as descriptor 3. **The daemon never reads a password and never runs PAM.** A PAM module
   that hangs, or a client that says nothing, can only hang its own child. The daemon kills a child
   after 15 s and answers `error "timed out"`. At most 8 conversations run at once; the ninth is
   answered `error "busy"`.
3. The child reads the request (the connection has a 2 s receive limit) and decides, in this order:
   - it does not decode, or is over a limit: `error`;
   - the service is not exactly `otorongo`: `error`, so the socket cannot be used to test another
     program's PAM stack;
   - the user name is not a plausible account name (letters, digits and `._-@`, not starting with `-`),
     or the system does not know it: `denied`, after the same delay as a wrong password, so the reply
     does not say which names are accounts;
   - PAM: `pam_authenticate`, then `pam_acct_mgmt` (expired or locked accounts, `pam_nologin`) in the
     same conversation: `accepted`, `denied`, or `error` when PAM cannot be started.
4. **A refusal waits one second** before it is answered, then is logged to syslog (facility `auth`) as
   `denied NAME for uid U pid P: why`. An acceptance is logged at `info`. The password is in no log
   line, reply or error text: the log text is built from the name, the caller and a fixed reason only
   (`AuthOutcome` has no password field).
5. The password buffers (the request record, the copy handed to PAM's conversation) are overwritten
   with zeros when used. The client wipes its request record the same way. **Not wiped:** the Swift
   `String` the login window holds while the person types, and PAM's own copies inside libpam.

### 4.5 Threat model

Who can connect: any local user, and anything running as one. That is the point, since the login window
runs as the session user.

What an attacker with the socket can do:

- **Guess passwords for any local account.** This is already possible through `su(1)` and `login(1)`.
  The helper adds a one-second delay per failure and at most 8 conversations at once, so about 8 guesses
  a second against one account, and every failure is in syslog with the caller's user and process id.
  It adds no way to learn whether a name is an account.
- **Delay other logins** by filling the 8 slots: a local denial of service of the login window. The
  limit of 8 and the 15 s kill keep it from becoming a hang, the session in progress is not affected,
  and `service otorongo_authd restart` clears it. There is no limit per caller and no lockout per
  account, because a lockout per account would let any user lock out anyone else.
- **Not:** run anything as root, read the password database, name another PAM service, authenticate as
  a user that does not exist, or make the daemon wait for ever.

The helper does not defend against root, or against a process that can already trace the login window,
which holds the password while it is typed. A compromised session user can already read keystrokes.

Possible hardening, not built: a group for the socket instead of mode 0666; a failure counter per
account with a growing delay; PAM's own `pam_faildelay` in the `otorongo` service.

### 4.6 Operating it

    sysrc otorongo_authd_enable=YES
    service otorongo_authd start        # status, stop
    tail /var/log/auth.log              # denied and accepted lines

`otorongo_session` runs after it. `otorongo_authd_socket` in `rc.conf` names another path, which the
script passes as `OTO_AUTH_SOCKET`; a client must be given the same variable. Stopping the daemon removes
the socket file; a stale one is harmless, since clients fall back to PAM in their own process.

### 4.7 Tests

`AuthHelperTests` in `otorongo-platform` cover the codec, the limits, the wipe, the client over a socket
pair, the timeout, a stale socket and that no failure carries the password. `AuthHelperTests` in
`otorongo-services` cover the decisions with a stand-in PAM and stand-in users. They need no PAM and no
root. `tools/smoke/greeter.sh` with `OTO_GREETER_PASSWORD` set is the end-to-end check through real PAM,
run as the ordinary user.

## 5. The session on a virtual terminal

A virtual terminal (VT) is one of the kernel console's screens, switched with Ctrl-Alt-F*n*. An
installed session runs on one, VT 9 by default, and can be left for a text console and come back to.
The code that only FreeBSD and AbyssBSD have (`vt(4)`) is behind `OtoPlatform`
(`Platform.openTerminal`, `activateTerminal`, `activeTerminal`; C in `oto_platform.c`, with `ENOTTY`
stubs on Linux) and in `LoginWindowCore/VirtualTerminal.swift`.

### 5.1 seatd

The WindowServer opens the display and the input devices through libseat, and seatd is the daemon
behind it (`LIBSEAT_BACKEND=seatd`). The session user must be in group `video`. seatd binds a client to
the VT that is in front when the client opens the seat, so **the VT is taken first, then the session
starts**. Holding the VT afterwards is seatd's job: it opens the VT's device for its session.

### 5.2 Taking the VT

`loginwindow --activate-vt N` (N from 1 to 16) runs as root, before the session's processes exist,
because the user cannot open the VT's device:

1. It opens the target's own device: `/dev/ttyv8` for VT 9 (the nodes are numbered from 0 in
   hexadecimal). **`vt(4)` switches only to a window somebody has open.** VT 9 and up have no getty, so
   a switch asked through the console fails with `EINVAL`.
2. It reads the active VT (`VT_GETACTIVE`). If that is already N, it is done.
3. It asks for the switch through the device (`VT_ACTIVATE`). The call only *asks* when the VT in front
   is under a process's control, so its return proves nothing.
4. It reads the active VT every 20 ms for up to 5 s (`VT_WAITACTIVE` is not used: it cannot time out).
5. It closes the device. Each step is said on standard error (`vt 9: opened /dev/ttyv8`,
   `vt 9: VT 1 is active`, `vt 9: VT_ACTIVATE asked`, `vt 9: active after 0 ms`), and a failure names
   the step and its `errno`.

`loginwindow --vt-active` prints the active VT's number.

### 5.3 Switching away and back

- **From the keyboard:** Ctrl-Alt-F*n* reaches the WindowServer as xkb's `XF86Switch_VT_n`; it asks
  seatd for the switch (`wlr_session_change_vt`) and logs `session: asked the seat daemon for VT n`.
  With no seat session (headless, nested) the key goes to the client.
- **From outside:** `loginwindow --activate-vt N` as root, for instance from an ssh login.
- **Away:** wlroots releases the display and the input devices and destroys every output. The
  WindowServer stays up, parks its layer surfaces and keeps every window
  ([windowserver.md](windowserver.md) §10). The console draws the text screen.
- **Back:** the outputs are announced again and attached to the same displays; the menu bar, the Dock,
  the desktop and every window are where they were, in the same processes. Held modifiers are cleared.
- **A locked session stays locked** across a switch.

To check a machine: as root over ssh, with seatd running and a user in group `video`,
`sh tools/smoke/vt-session.sh -u USER -v 9` runs five steps (seatd, taking the VT, rc starting the
session, away, back) and prints a verdict for each.

When a switch fails, read: the `--activate-vt` lines in the log (which step failed, with its `errno`);
who holds the VT's device (`fstat /dev/ttyv8`); `service seatd status`; and whether the VT in front is
held by a process that has not released it (the wait then times out).

## 6. The rc scripts

All three are in `ports/x11/otorongo/files/` and use `daemon(8)`.

| Script | Starts | `rc.conf` variables (default) |
|---|---|---|
| `otorongo_session` | `otorongo-session` as the user | `otorongo_session_enable` (NO), `otorongo_session_user` (none; required), `otorongo_session_vt` (9; 0 leaves the VT alone), `otorongo_session_autologin` (NO), `otorongo_session_args` (extra `VAR=value` words for the environment) |
| `otorongo_authd` | `libexec/otorongo/auth-helper` as root | `otorongo_authd_enable` (NO), `otorongo_authd_socket` (`/var/run/otorongo/auth.sock`) |
| `otorongo_settings_helper` | `libexec/otorongo/settings-helper` as root | `otorongo_settings_helper_enable` (NO), `otorongo_settings_helper_socket` (`/var/run/otorongo/settings-helper.sock`) |

`otorongo_session` requires `LOGIN`, `seatd`, `otorongo_settings_helper` and `otorongo_authd`. Before it
starts the session it:

1. refuses to go on without `otorongo_session_user`, with a user that does not exist, or with one that
   is not in group `video`;
2. makes the pid file and the log file and gives them to the user (`daemon` opens them after it has
   dropped privileges);
3. makes the runtime directory `/var/run/user/<uid>`, mode 0700, the user's. The path is short on
   purpose: a Unix socket path is limited to about 108 bytes;
4. takes the VT (`loginwindow --activate-vt`, as root) and refuses to start the session if that fails;
5. waits up to 5 s for seatd's socket (`/var/run/seatd.sock`, or `SEATD_SOCK`) and refuses without it.

Then `daemon -f -u USER -p PIDFILE -o LOGFILE` runs `otorongo-session` with the environment of §10 and
`OTO_RELOGIN=1`. The script keeps the account under a name of its own and unsets
`otorongo_session_user` before `rc.subr` sees it: `rc.subr` would otherwise wrap the command in `su`,
and a `daemon -u` started that way cannot set the user's groups.

On `stop` the script signals `loginwindow`, which logs out (§8). Afterwards it switches back to VT 1,
because the session's VT has no getty and would be left as an empty text screen where the keyboard seems
dead, and it removes the runtime directory.

To set a machine up:

    sysrc seatd_enable=YES
    sysrc otorongo_authd_enable=YES otorongo_settings_helper_enable=YES
    sysrc otorongo_session_enable=YES otorongo_session_user=<you> otorongo_session_vt=9
    pw groupmod video -m <you>

## 7. The screen lock and the idle lock

### 7.1 The lock client

`oto-lock` is an AppKit program that uses `ext-session-lock-v1` (`SessionLock` and `LockWindow` in
AppKit's `WaylandClient`). That protocol is offered only on the WindowServer's privileged connection,
so `loginwindow` starts the lock as a shell process; a program that merely connects to the privileged
socket by path is refused.

- It asks for the lock. When the compositor says `locked`, it covers every output with a lock surface
  and draws the prompt (`LockPainter`): the user's name and a dot for each character typed.
- Return checks what was typed through `PAM.authenticate` for the session's own user, off the main
  thread. Backspace removes a character, Esc clears the field. At most 128 characters are kept. What
  was typed is forgotten on submit.
- A wrong password is refused with "Incorrect password" and the screen stays locked. The right one
  unlocks, and the program exits 0.
- If the compositor answers `finished` (the session is already locked by another client), it exits
  with an error.
- **A lock client that dies leaves the session locked**, as the protocol means it. The next `lock`
  request starts a new client, which may take the abandoned lock over.
- `--fake-auth PASSWORD` replaces PAM for development. `OTO_LOCK_TRACE=1` writes `locked`, `refused`
  and `unlocked` to standard output.

What the compositor guarantees while locked is in [windowserver.md](windowserver.md) §8.

### 7.2 What starts it

A `lock` request on `loginwindow`'s control socket (§2.5) starts the lock with the privileged
connection. A request while the lock is up says ok and does nothing. The lock is not started with the
session and not restarted when it exits. Three things ask:

- **Lock Screen** in the menu bar's system menu. Jaguar's menu has no such item.
- **The idle time.** SystemUIServer keeps an idle watch ([shell.md](shell.md) §3.8) (`ext-idle-notify-v1`) armed for the time set
  in Screen Effects (`idleTime`, in seconds, at most a day) and asks for the lock when it fires, but
  only when the pane's "Use my user account password" is set (`askForPassword` 1). Never, or no password
  asked, does nothing: the screen effects themselves are not built, so there is nothing else to start.
  The settings are the property list of the `org.otorongo.screensaver` domain in the user's
  configuration folder, read as bytes; the folder is watched, so a change applies at once. An idle
  inhibitor (a video playing) holds the idle time back.
- **A hot corner** set to start the screen effect, with a password asked for
  ([windowserver.md](windowserver.md) §6.2). A corner set to "never" holds the idle lock back while the
  pointer rests in it.

There is no keyboard shortcut for the lock.

## 8. Log out, restart and shut down

### 8.1 How a session ends

The session ends on a `logout`, `restart` or `shutdown` request (§2.5), on SIGTERM, SIGINT or SIGHUP to
`loginwindow`, or when the WindowServer or `bootstrapd` exits. `loginwindow` then stops the components
in the reverse of their starting order, then the WindowServer, then `bootstrapd`: SIGTERM, up to 2 s on
the exit descriptor, then SIGKILL. The shell goes before the WindowServer so that shell processes are
not killed by their display vanishing. The control socket is removed last, and the log says
`session ended`.

Applications that `lsd` or a person started are not children of `loginwindow`. They end when the
WindowServer disconnects them.

### 8.2 What comes next

Without `--relogin`, `loginwindow` exits with the session. With it (the installed service), what happens
depends on how the session ended (`SessionEnding`):

| Ending | Then |
|---|---|
| The person logged out | `loginwindow` starts itself over: the login window again |
| The session died (its WindowServer or `bootstrapd` exited) | It starts over, except an automatic-login session that was up less than 10 s, which would die for ever |
| A signal (`service otorongo_session stop`) | It exits |
| The session never came up | It exits |
| Restart or Shut Down | `/sbin/shutdown -r now` or `-p now` is run; only if that fails does it start over |

Starting over is the same process running itself again (`execv`), with every descriptor above 2 closed,
so whoever watches it sees one process. A stop signal that arrives meanwhile is held and ends the new
run.

### 8.3 How restart and shut down are authorized

`loginwindow` runs `shutdown(8)` as the session user. The system decides: `shutdown` is for root and
the group `operator`. A person who is not in `operator` gets the session ended and the login window
back, with `shutdown`'s refusal in the log. No password is asked, and there is no policy of Otorongo's
own. The login window's Restart and Shut Down buttons take the same path, so they too act only for a
user in `operator`, and only under `--relogin`.

## 9. The settings helper

`settings-helper` is the one root process that applies what a System Preferences pane changes
system-wide. It is not a session service: rc starts it, and it outlives sessions. The wire types are in
`OtoIPC` (`SettingsPlan`, `HelperRequest`, `HelperReply`), so a pane and the helper share them; the
decisions are `SettingsHelperCore`; a pane's side is `SettingsClient` and `PanePadlock`
([applications.md](applications.md) §7.3). The rules every root helper follows are in
[services.md](services.md) §6.

- **The socket** is `OTO_SETTINGS_SOCKET`, default `/var/run/otorongo/settings-helper.sock`, mode 0666.
  One request and one reply per connection, one connection at a time, at most 1024 bytes; a client that
  says nothing is dropped after 2 s.
- **The caller is checked before the request is read**, from the identity the kernel reports for the
  connection: only root and members of `wheel` (by the group's member list, or as primary group) are
  served, asked afresh for every request. Anyone else gets `not permitted`.
- **Being an administrator is not enough.** Everything an administrator runs has the same identity, so
  a change also needs a key:

  | Request | Does |
  |---|---|
  | `unlock(user, password)` | The named account must be root or in `wheel`, and its password is checked through PAM's `otorongo` service (§4). Accepted, the reply carries a random 32-byte key |
  | `apply(key, plan)` | Applies one plan. The key must be one given to this same process (user id and process id from the kernel), and the account whose password opened it must still be an administrator. Root needs no key |
  | `lock(key)` | Gives the key up |

  Keys are kept in memory only (at most 32), so restarting the helper shuts every padlock. A refused
  password takes at least a second.
- **Plans are a closed set**, parsed from bytes with every field checked; no plan is a command string:

  | Plan | Applied by |
  |---|---|
  | `setTime(epochSeconds)` | `clock_settime` |
  | `setTimeZone(name)` | Replacing `/etc/localtime` with a link into `/usr/share/zoneinfo`. A name cannot leave that directory, and the zone file must exist |
  | `setHostName(name)` | `sethostname`, and on FreeBSD `sysrc hostname=…`, so it holds after a restart |
  | `setSharing(remoteLogin, enabled)` | On FreeBSD `sysrc sshd_enable=…` and `service sshd onestart` or `onestop`; if the service will not start or stop, `rc.conf` is put back. Refused on Linux |

- Replies: `done`, `not permitted`, `invalid`, `failed`, `locked`, `denied`.
- **The padlock is the only place a pane asks for a password.** What it does not stop: a program
  running as the same person that can read System Preferences' memory or its keyboard. Unlike Mac OS X,
  a person outside `wheel` cannot unlock with an administrator's name and password: the helper turns
  such a caller away unread.

## 10. The environment of a session

**The runtime directory** is `XDG_RUNTIME_DIR`. The rc script makes `/var/run/user/<uid>`. When the
variable is unset (FreeBSD sets none), `loginwindow` makes `$TMPDIR/otorongo-runtime-<uid>` (or under
`/tmp`), mode 0700; it refuses a directory that is not the user's, or is a symbolic link. Inside it,
`otorongo/` holds the session's sockets:

| File | What |
|---|---|
| `otorongo/wayland-0` | The WindowServer's ordinary socket |
| `otorongo/wayland-privileged` | Its privileged socket |
| `otorongo/bootstrap.sock` | `bootstrapd` |
| `otorongo/bus` | `dbus-bridge`'s socket, the session's D-Bus address for foreign applications |
| `otorongo/loginwindow.sock` | The control socket (§2.5) |
| `otorongo/x-display` | The X display name, written by the WindowServer when XWayland is on |

**What the rc script sets** for `otorongo-session`: `HOME`, `USER`, `LOGNAME`, `XDG_RUNTIME_DIR`,
`LIBSEAT_BACKEND=seatd`, `OTO_RELOGIN=1`, `OTO_AUTOLOGIN=1` when asked, and
`PATH=/sbin:/bin:/usr/sbin:/usr/bin:PREFIX/sbin:PREFIX/bin:$HOME/bin`. That is the path a login gives,
so the session's Terminal finds the administrator's commands; `daemon(8)` applies no login class.

**What `loginwindow` adds** for every process it starts, over its own environment:

| Variable | Value |
|---|---|
| `XDG_RUNTIME_DIR` | The runtime directory |
| `WAYLAND_DISPLAY` | The ordinary socket's path |
| `DBUS_SESSION_BUS_ADDRESS` | `unix:path=` and `dbus-bridge`'s socket |
| `DISPLAY` | Only when the WindowServer runs XWayland: the name it published, read as data (`:N` or `:N.M`, digits only, no symbolic link followed) |
| `WAYLAND_SOCKET=3` | Shell processes only (§2.4) |
| `OTO_BOOTSTRAP_FD` | Services only (§2.4) |

- `GTK_CSD` is not set: plain GTK 3 applications ask for a server-drawn frame without it, and
  applications with a header bar keep their own.
- A `DISPLAY` that `loginwindow` itself was started under (a development session nested in X11) goes to
  the WindowServer alone and is removed from everything else.
- The WindowServer keeps `loginwindow`'s own `WAYLAND_DISPLAY`, if any: that is how it runs nested.
- `otorongo-session` exports `OTO_APPLICATION_DIRS` (default `$HOME/Applications:PREFIX/Applications`).
- The variable that tells an application which of its arguments are files an open request handed it is
  removed: only `lsd` sets it, for what it starts itself.

## 11. What is logged where

| What | Where |
|---|---|
| `loginwindow`'s journal: every start, exit, restart, disable, request and the end of the session, each line prefixed `loginwindow:` | Its standard error |
| The WindowServer's log, each line prefixed `WindowServer:` | Its standard error, which is `loginwindow`'s |
| Components' own output | The same |
| The VT steps of the rc script | `/var/log/otorongo_session.log` |
| All of the above in an installed session | `/var/log/otorongo_session.log` (`daemon -o`), owned by the user |
| `auth-helper`: `ready on …`, `accepted`, `denied`, `refused`, `busy`, `timed out` | syslog, facility `auth` (`/var/log/auth.log`) |
| `settings-helper`: `ready on …`, a padlock opened or a password refused, failed requests | Its standard error, which `daemon -T otorongo_settings_helper` sends to syslog |

No password is written to any log.

## 12. Limits and open items

- **Only the session's own user can log in.** `loginwindow` runs as that user, so the login window lists
  every account and can start only one. Logging in as another account needs a `loginwindow` that runs
  as root and sets the user and group ids before it starts the session. That is not built.
- **Fast User Switching is not built.** There is one session, on one VT.
- **Log Out does not ask applications to quit.** No application is asked to save or allowed to cancel;
  components get SIGTERM and applications lose their display.
- **Restart and Shut Down need the group `operator`** and are not offered or dimmed by membership; a
  refusal shows only as the login window coming back.
- **Login items are started as executables.** An application bundle listed there is not opened through
  Launch Services.
- **The Login Items pane does not feed the session.** It keeps its list under the key `OtoLoginItems`,
  which nothing reads; `loginwindow` reads `AutoLaunchedApplicationDictionary` only
  ([applications.md](applications.md) §7.4).
- **Force Quit has no way in.** `force-quit` on the control socket is always refused, and no shell
  program sends the WindowServer's `force_quit` request ([shell.md](shell.md) §7).
- **The lock across a VT switch:** the compositor keeps a session locked and new displays covered, but
  whether `oto-lock` makes a lock surface for an output announced again after a switch is not
  established.
- **The idle lock needs the menu bar.** It lives in SystemUIServer; a session without it locks only on
  request.
- **Screen effects are not built**, so the idle time and the hot corners start the lock or nothing.
- **Ctrl-Alt-F*n* to VT 9 and up:** the switch goes through seatd. Switching to VT 1 by key works;
  whether seatd can switch to a VT nobody holds open is not established. `loginwindow --activate-vt`
  from outside always works for the way back.
- **A hung compositor holds its VT** until the kernel's timer forces the switch.
- **The settings helper** has four plans. There is no plan for network time, accounts, networking or
  the startup disk. The byte copies of a password (the client's and the request record) are wiped after
  use; the Swift `String` the pane's sheet holds is not.
- **The authentication helper** has no limit per caller and no lockout (§4.5).
- **Linux** has no VT code (the calls answer `ENOTTY`) and no rc scripts; a session there is started by
  hand with `otorongo-session`, nested or headless.
- [The man page](../man/otorongo-session.8) says under BUGS that Restart and Shut Down do not act on
  the machine. They do, under `--relogin`, as §8 describes.
