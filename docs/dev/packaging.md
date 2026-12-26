<!-- SPDX-License-Identifier: BSD-2-Clause -->
# Packaging: the ports, the packages and the install layout

Status: partly built

Otorongo is installed as FreeBSD packages built from a ports overlay in `ports/`. This document covers
the ports (§1), running a session from the packages (§2), building them (§3), what is verified on which
system (§4), the install layout (§5) and what is open (§6). A release through poudriere (§3.2) is
designed, not run.

## 1. The ports

### 1.1 Four ports, one source tree

The overlay is `ports/` in this repository. The desktop is a **runtime, devel and foreign trio built from
one source tree**, because SwiftPM path dependencies compile their dependencies from source: one port per
SwiftPM package would rebuild the kits below it each time.

| Port | Package | Contents |
|---|---|---|
| `lang/swift-runtime` | `swift-runtime` | The shared libraries Swift programs need at run time (the standard library, concurrency, regular expressions, Dispatch, Foundation and its ICU data; about 85 MB), copied from the toolchain into `lib/swift-runtime` and registered with `ldconfig`. No compiler and no SDK. For amd64 (from `lang/swift6`) and aarch64 (from the `swift-aarch64` package of AbyssBSD's `tools/swift-cross`). |
| `x11/otorongo` | `otorongo` | The desktop: what `tools/stage-install.sh` stages (§5), without `otorongo-bundle`; the rc.d scripts `otorongo_session`, `otorongo_settings_helper` and `otorongo_authd`; the PAM service sample `etc/pam.d/otorongo.sample`; a package message with the lines of §2. |
| `devel/otorongo-devel` | `otorongo-devel` | The SDK, staged by `tools/stage-sdk.sh`: `bin/otorongo-bundle`, `lib/otorongo/sdk/` (`Modules/*.swiftinterface`, `lib/libAppKit.a`, `include/module.modulemap` with the C modules' headers, `plugins/AppKitMacros`), `share/doc/otorongo-devel/SDK.md`. |
| `x11/otorongo-foreign` | `otorongo-foreign` | What gives foreign applications Otorongo's look: `lib/firefox/distribution/policies.json` (`browser.tabs.inTitlebar` = 0, status `default`), the GTK 3 and GTK 4 theme `Otorongo-Aqua`, the icon and Xcursor theme `Otorongo`, `share/otorongo/foreign/settings.ini`, and notes in `share/doc/otorongo-foreign/`. Options `FIREFOX` (on by default: depends on `www/firefox`) and `GIMP` (off: `graphics/gimp-app`). |

`x11/otorongo/Makefile.common` is included by the three Otorongo ports. It holds the one source distfile
(`GH_ACCOUNT=JamesKane`, `GH_PROJECT=Otorongo`, `DISTVERSION` 0.7.0), the vendored swift-syntax, the
build helper (`_OTO_BUILD_TARGET`, which runs `swift build -c release` for each step in
`OTO_BUILD_STEPS`), and the licences.

Dependencies between the packages:

- `otorongo` run-depends on `swift-runtime`, `otorongo-foreign`, `seatd`, `xwayland`, `mesa-dri`,
  `hwdata` and the fonts `dejavu` and `noto-basic`. So `pkg install otorongo` brings the Firefox policy
  and the themes. Its library dependencies are cairo, fontconfig, FreeType, HarfBuzz, libjpeg-turbo,
  pixman, libwayland, wlroots 0.20, libxcb and libxkbcommon. `libdrm`, `libinput` and `libseat` are not
  listed: no Otorongo program links them (wlroots does).
- `otorongo-devel` run-depends on `swift-runtime`, on `otorongo` (the Appearance resource bundle that
  `otorongo-bundle` reads is in the runtime package), and on the libraries the kits' C modules import. A
  client brings its own Swift compiler.
- `otorongo-foreign` run-depends on `gtk-update-icon-cache`, so that its package trigger makes
  `icon-theme.cache` for the icon theme: the trigger only runs for packages installed after it.

Each port builds its own part: the runtime builds the packages `otorongo-shell`, `otorongo-services`,
`otorongo-windowserver`, `otorongo-devtools` and `otorongo-apps` whole; the SDK runs
`tools/build-sdk.sh`; foreign builds the `otorongo-foreign` tool of `otorongo-devtools` and runs
`tools/foreign/build-gtk-theme.sh`. So the kits compile once per package that has programs. `PREFIX` is
passed to `tools/stage-install.sh -p`, so the installed `otorongo-session` names the right paths. The
plist is generated from the staged tree (the theme and font bundles run to hundreds of files) and
`make check-plist` confirms it.

The ports are for amd64 only (`ONLY_FOR_ARCHS`), because `lang/swift6` is built for amd64 only. On
aarch64 the desktop is cross-built and installed from a stage (§3.4).

### 1.2 swift-syntax, offline

`Packages/otorongo-appkit/Package.swift` uses `.package(path: $OTO_VENDORED_SYNTAX_DIR)` when that
variable is set and swift-syntax's GitHub URL otherwise. The ports set it to
`${WRKSRC}/vendor/swift-syntax`, which `GH_TUPLE` extracts from the tag named in the package's
`Package.resolved` (604.0.0). The directory must be named `swift-syntax`: SwiftPM takes the package's
identity from it. With that, a ports build uses no network after the distfiles are fetched: every other
dependency is a path dependency.

### 1.3 The Swift runtime and the shared kits

The programs link the Swift runtime and Foundation dynamically, and the ports build with `-Xswiftc
-no-toolchain-stdlib-rpath`, so no program names a path into the toolchain. The `swift-runtime` package's
directory is in the loader's hints, which is how the programs find the libraries. `lang/swift6` is a
build dependency only. The reason is size: a statically linked Dock is 93 MB and a dynamic one 21 MB, and
there are about 25 programs ([engineering.md §3.4](engineering.md)).

**The kits are shared libraries.** Every kit package's library product is `.dynamic`: `CoreGraphics`,
`OtoPlatform`, `OtoIPC`, `Appearance`, one product for the text kits (`OtoTextKit`), and one for AppKit
with its runtime and Wayland client (`OtoAppKit`). Products that share targets would each carry a copy of
them, and two copies of a class are two types, which is why the text kits and AppKit are one product
each. A program that uses a kit's symbols names that product itself in its manifest, because the linker
does not look through a library's own dependencies.

`tools/stage-install.sh` installs the set of kit libraries once, from the shell package's build, into
`PREFIX/lib/otorongo`; the port registers that directory with `ldconfig` (`USE_LDCONFIG`). Each package's
build makes its own copy of the libraries from the same sources with the same flags, so they export the
same symbols, and the programs of all packages run against the one installed set.

### 1.4 The SDK

`devel/otorongo-devel` ships **`.swiftinterface` files** for the kits, so that a client's own Swift 6
compiler compiles them on first use, and `libAppKit.a` from the same build.

- `tools/build-sdk.sh [-c debug|release]` builds the product `OtoAppKit` with `swift build
  --enable-parseable-module-interfaces -Xswiftc -enable-library-evolution` in a scratch path of its own
  (`Packages/otorongo-appkit/.build-sdk`), and `otorongo-bundle`. It passes
  `-no-verify-emitted-module-interface` (AppKit's own manifest does too), because the interface
  verifier cannot see the C modules. It pins `--build-system native`: the
  default build system of SwiftPM 6.4 keeps the interfaces under `Intermediates.noindex`. Where SwiftPM
  does not write `libAppKit.a` for the product, the script makes it from the targets' objects.
  `OTO_SWIFT_BUILD` names the build command and its fixed options (the port passes its offline options).
- The kits' own manifests ask for library evolution only for `CoreGraphics`, `OtoRuntime` and `AppKit`.
  The SDK build asks it of every kit, so the closed enums that cross module boundaries are `@frozen`.
- `tools/stage-sdk.sh [-c CONFIG] [-p PREFIX] DESTDIR` stages the SDK and writes `DESTDIR/pkg-plist` and
  `SDK.md`, which has the compiler command line.
- `tools/smoke/sdk-client.sh SDKDIR` is the check: a program with `import AppKit` and an `@Responder`
  class, compiled from the interfaces alone (the SDK must hold no `.swiftmodule`), linked against
  `libAppKit.a`, and run.

The SDK's static `libAppKit.a` is a different build from the installed shared kits.

### 1.5 Not shipped

- A post-install hook that turns `.desktop` entries into `.app` bundles. Nothing in `Packages/`
  implements it.
- The man pages in `docs/man/`. No port installs them.
- A meta-port, and `/Applications` (§5).
- A SwiftPM form of the SDK (a `Package.swift` that finds it). A client compiles with `swiftc` and the
  flags in `SDK.md`.
- A second copy of the Firefox policy for the ESR port, which reads `lib/firefox-esr/distribution`.

## 2. Running a session

### 2.1 The rc scripts

A session at boot runs on a virtual terminal as one user, with seatd giving it the display and the input
devices ([platforms.md §2](platforms.md); the design is in [session.md §5 and §6](../desktop/session.md)).

```sh
sysrc seatd_enable=YES
pw groupmod video -m NAME
sysrc otorongo_session_enable=YES otorongo_session_user=NAME
sysrc otorongo_settings_helper_enable=YES otorongo_authd_enable=YES
```

| Script | Variable (default) | Meaning |
|---|---|---|
| `otorongo_session` | `otorongo_session_enable` (`NO`) | Run the session at boot. |
| | `otorongo_session_user` (none) | The account the session runs as. It must exist and be in group `video`, or the script refuses to start. |
| | `otorongo_session_vt` (`9`) | The virtual terminal to switch to first. `0` leaves the terminal alone. |
| | `otorongo_session_autologin` (`NO`) | `YES` logs the user in without the greeter. `NO` shows the login window. |
| | `otorongo_session_args` (empty) | `VAR=value` words added to the session's environment (for example `WLR_DRM_DEVICES=/dev/dri/card1`). |
| `otorongo_settings_helper` | `otorongo_settings_helper_enable` (`NO`), `otorongo_settings_helper_socket` (`/var/run/otorongo/settings-helper.sock`) | The root `settings-helper` that System Preferences asks to change system-wide settings. It serves root and members of `wheel`. |
| `otorongo_authd` | `otorongo_authd_enable` (`NO`), `otorongo_authd_socket` (`/var/run/otorongo/auth.sock`) | The root `auth-helper` that answers the PAM conversation of the login window and the lock screen. |

What `otorongo_session` does on start (`REQUIRE: LOGIN seatd otorongo_settings_helper otorongo_authd`):

1. Creates the pid file and `/var/log/otorongo_session.log` and gives them to the user, because
   `daemon(8)` opens both after it has dropped privileges.
2. Makes the runtime directory `/var/run/user/UID`, mode 0700. It is short on purpose: a Unix socket path
   is limited to about 104 bytes.
3. Unless the terminal is `0`, runs `loginwindow --activate-vt N` as root and waits. seatd binds a
   session to the virtual terminal that is in front when the seat is opened, so the terminal is taken
   first. `vt(4)` switches only to a terminal that somebody has open, and terminal 9 has no getty, so
   `loginwindow` opens the terminal's own device (`ttyv8` for terminal 9) and asks for the switch through
   it.
4. Waits up to 5 s for seatd's socket (`/var/run/seatd.sock`, or `SEATD_SOCK`).
5. Starts `otorongo-session` through `daemon -u NAME`, with `HOME`, `USER`, `LOGNAME`,
   `XDG_RUNTIME_DIR`, `LIBSEAT_BACKEND=seatd`, a login's `PATH` (with `/sbin` and `/usr/sbin`, so that
   Terminal finds the administrator's commands), `OTO_RELOGIN=1` (the login window comes back after a
   log out), `OTO_AUTOLOGIN=1` when asked, and the words of `otorongo_session_args`.

The script keeps the account under a name of its own and unsets `otorongo_session_user` before `rc.subr`
sees it: `rc.subr` would otherwise run the command through `su`, and a `daemon -u` started by an
unprivileged `su` cannot set the user's groups.

On stop it gives terminal 1 back (the session's terminal has no getty, so the screen would be left on a
text window that nothing reads) and removes the runtime directory.

By hand, from a console login, `otorongo-session` starts the same session. Its switches are environment
variables: `OTO_AUTOLOGIN=1`, `OTO_HEADLESS=1` (no display), `OTO_RELOGIN=1`; `OTO_PREFIX`,
`OTO_APPLICATION_DIRS`, `OTO_AGENTS` and `XDG_RUNTIME_DIR` override what they name
(`docs/man/otorongo-session.8`).

### 2.2 PAM

The login window (`oto-greeter`) and the lock screen (`oto-lock`) ask the PAM service
`PAM.defaultService()` (`OtoPlatform`): `otorongo` when `/etc/pam.d/otorongo` or
`/usr/local/etc/pam.d/otorongo` exists, else `login`. `OTO_PAM_SERVICE` names one outright. The port
installs `etc/pam.d/otorongo.sample` and copies it to `etc/pam.d/otorongo` if there is none. The service
authenticates and checks the account; it opens no PAM session, because `loginwindow` starts the user's
session.

The login window and the lock screen run as the session's user, who cannot read the password database,
so `pam_unix` refuses them. They ask `auth-helper` through its socket when the socket exists, and fall
back to PAM in their own process otherwise (which works only for root). So a session that runs as an
ordinary user needs `otorongo_authd_enable=YES`. The helper is described in
[session.md §4](../desktop/session.md), and the rules every privileged helper follows in
[services.md §6](../desktop/services.md).

## 3. Building

### 3.1 `tools/ci/build-ports.sh`

```sh
tools/dev freebsd tools/ci/build-ports.sh -p -s                     # every port, in the CI jail, unprivileged
tools/dev freebsd tools/ci/build-ports.sh -k x11/otorongo-foreign   # one port, keeping its work directory
sh tools/ci/build-ports.sh -p -d -i                                 # as root on a machine: with dependencies, installing each package
```

The script builds `lang/swift-runtime`, `x11/otorongo-foreign`, `x11/otorongo` and
`devel/otorongo-devel`, in that order, or the ports named.

1. It shallow-clones the FreeBSD ports tree into `~/ports` (`OTO_PORTSDIR`) if it is absent; `-u` pulls
   it.
2. It copies `ports/` to `~/oto-ports/overlay` (`OTO_PORTS_WORK` names `~/oto-ports`) and makes the
   source distfile from the working tree: a tarball without `.build`, `.build-sdk` and `.git`, named and
   laid out as GitHub's archive of the version, so uncommitted work is what builds. `OTO_TARBALL` names a
   `git archive` to use instead, and `OTO_VERSION` the version. Then `make makesum` writes `distinfo` in
   the copy, which keeps the repository free of checksums that belong to no release.
3. For each port it lists the build and library dependencies that are not installed, then runs
   `make stage`, `make check-plist`, `make stage-qa` and, with `-p`, `make package`, all with
   `-DNO_DEPENDS BATCH=yes DISABLE_VULNERABILITIES=yes` and the overlay as `OVERLAYS`. Packages land in
   `~/oto-ports/packages`.
4. With `-d` (root) it first installs each port's absent build, library and run dependencies from the pkg
   repository.
5. With `-i` (root, with `-p`) it runs `pkg add -f` on each package as soon as it is made, so that the
   next port's `pkg create` finds its dependency registered. Without it the packages carry no dependency
   on each other and are not fit to install elsewhere.
6. With `-s`, after `x11/otorongo` stages, it runs `tools/smoke/staged-session.sh` against the port's
   stage (`OTO_STAGED_PREFIX`), with the port's source tree moved aside so that no resource can come from
   a `.build` directory.
7. `-k` keeps the work directory of a port that built. `tools/smoke/install-helpers.sh -n` then takes the
   smoke helpers from it ([build-and-test.md §5.3](build-and-test.md)).

Hazards of a local build:

- The distfile is a tarball of the working tree, so its checksum changes with every edit; the script
  recreates `distinfo` on each run.
- The runtime port builds whole packages, and `tools/stage-install.sh`'s `put` lines name what the stage
  needs. A new *package* with installed programs must be added to `OTO_BUILD_STEPS` and to
  `stage-install.sh`; a new product of a listed package needs only its `put` line.
- A release `swift build` of all of `Packages/otorongo-appkit` fails, because `wc-runloop-probe` uses
  `@testable import`. The SDK builds the product, not the package.
- The build of `x11/otorongo` with 8 jobs needs more than 12 GB of memory, or swap.
- `pkg add` of a local file does not fetch missing dependencies: `pkg install` them first (the names come
  from `pkg info -dF FILE.pkg`).

### 3.2 A release through poudriere

Not built: no release has been tagged and no poudriere build has been run.

The overlay has no `distinfo`, because its checksums belong to a release. `GH_TAGNAME` and `MAINTAINER`
in the makefiles are placeholders. To release: tag the version on GitHub, set `DISTVERSION` (and
`GH_TAGNAME` if the tag differs) in `Makefile.common`, run `make -C ports/x11/otorongo makesum`, and
commit the `distinfo`. Then, with the overlay registered as a ports tree:

```sh
poudriere ports -c -p otorongo -m null -M /path/to/Otorongo/ports
poudriere bulk -j JAIL -p default -O otorongo lang/swift-runtime x11/otorongo devel/otorongo-devel x11/otorongo-foreign
```

The `FIREFOX` option is on by default, so the bulk build also builds `www/firefox`; set
`x11_otorongo-foreign_UNSET=FIREFOX` to leave it out. Poudriere builds without network after fetching the
distfiles, which is the proof that SwiftPM stays offline (§4 has only evidence of it). `pkg install
otorongo` from the resulting repository in a clean jail is the acceptance test.

### 3.3 Staging by hand

`tools/stage-install.sh [-c debug|release] [-p PREFIX] DESTDIR` stages an install from builds already
made, as the port does, and writes `DESTDIR/pkg-plist`. `tools/smoke/staged-session.sh [debug|release]`
stages and runs a headless session from the stage with `otorongo-session`; with
`OTO_STAGE_HIDE_BUILD=1` it also moves every `Packages/*/.build` away while the session runs (only for a
private copy of the tree: a killed run leaves the builds in the scratch directory).

The application bundles are made by `otorongo-bundle` through the `tools/make-*-app.sh` wrappers
(`tools/lib-bundle.sh`). `OTO_BUNDLE_TOOL` names the tool to use; `OTO_LINK_RESOURCES_INTO=DIR` links
each bundle's resource bundles to one copy in `DIR` instead of copying them; `OTO_BUNDLE_ARCHITECTURE`
names the executables' instruction set when it is not the tool's (bundling a cross build).

### 3.4 aarch64

There is no native Swift compiler package for FreeBSD aarch64. The desktop for aarch64 is cross-built on
amd64 by AbyssBSD's `tools/swift-cross` (its `docs/system/swift.md`), which also makes the
`swift-runtime` package for both architectures and assembles an install tree in the layout of §5. Two
things differ from a native build:

- The cross-built SwiftPM names resource bundles `NAME.resources`, the native FreeBSD one `NAME.bundle`.
  `tools/stage-install.sh`, `tools/smoke/install-helpers.sh` and `Appearance.resourceBundle` accept
  both.
- `otorongo-bundle` for aarch64 cannot run on the amd64 build host, so the application bundles are made
  on the target after the tree is unpacked.

## 4. What is verified

| Check | FreeBSD 15 amd64 (CI jail, unprivileged) | AbyssBSD amd64 (guest, as root) | aarch64 |
|---|---|---|---|
| `make stage`, `check-plist`, `stage-qa` (no warning or error), `make package` for the four ports | yes (three Otorongo ports; `swift-runtime` installed as a package) | yes | no: the ports are amd64 only |
| Packages carry their dependencies on each other (`pkg info -d otorongo` lists `otorongo-foreign` and `swift-runtime`; `pkg check -d` clean) | no (nothing can be installed) | yes (`-d -i`) | not applicable |
| Install on a system with no `.build` directory and no `swift6` | no | yes | from the cross-built stage, yes |
| Session from the port's stage with the sources moved aside (`staged-session.sh`) | yes | yes | yes, from the stage |
| The smoke scripts against the install (`run-installed.sh`) | not applicable | yes | yes ([platforms.md §3](platforms.md)) |
| SDK client compiled against the installed SDK | yes (on the port's stage) | yes | no: no native compiler |
| `ldd` of every installed program finds everything, with the one kit set in `lib/otorongo` | yes | yes | yes |
| rc scripts `otorongo_session`, `otorongo_settings_helper`, `otorongo_authd` (start, status, stop) | no (no root, no display) | yes | yes |
| `etc/pam.d/otorongo` is the file consulted; login as an ordinary user through `otorongo_authd` | no | yes | yes |
| `icon-theme.cache` made by the trigger | no | yes | not checked |
| Firefox reads `lib/firefox/distribution/policies.json` (`about:policies`) | no (Firefox not installed) | yes | not checked |
| No network use by SwiftPM | evidence only: no clone or fetch lines in the logs, swift-syntax recorded as a `fileSystem` dependency, `.build/checkouts` empty | the same | not applicable |

`settings-helper` on an installed system answers a plan from root and from a member of `wheel`, refuses
one from another user ("not permitted"), and refuses a malformed field.

## 5. The install layout

Everything installs under the ports `PREFIX` (`/usr/local`).

| Directory | Contents |
|---|---|
| `bin/` | `loginwindow`, `WindowServer`, `open`, `defaults`, the launcher `otorongo-session`; `otorongo-bundle` (from `otorongo-devel`); links to the resource bundles in `libexec/otorongo` |
| `lib/otorongo/` | the kits as shared libraries, one copy for every program; `sdk/` (from `otorongo-devel`) |
| `lib/swift-runtime/` | the Swift runtime and Foundation (from `swift-runtime`) |
| `libexec/otorongo/` | the session's components (`SystemUIServer`, `Dock`, `NotificationBanner`, `oto-lock`, `oto-greeter`, `oto-menuextra-clock`, `oto-menuextra-volume`, `bootstrapd`, `lsd`, `pbs`, `notifyd`, `dbus-bridge`, `settings-helper`, `auth-helper`) and the resource bundles (theme, fonts) they read beside themselves |
| `share/otorongo/` | `LaunchAgents/org.otorongo.lsd.plist`; `foreign/settings.ini` (from `otorongo-foreign`) |
| `Applications/` | `Finder.app`, `TextEdit.app`, `Terminal.app`, `Preview.app`, `System Preferences.app`, `Activity Monitor.app`, and `Utilities/System Profiler.app` |
| `etc/` | `rc.d/otorongo_session`, `rc.d/otorongo_settings_helper`, `rc.d/otorongo_authd`, `pam.d/otorongo.sample` |
| `share/themes/Otorongo-Aqua`, `share/icons/Otorongo` | the GTK theme, the icon theme and the Xcursor theme (from `otorongo-foreign`) |

Rules:

- **Applications install in `/usr/local/Applications`**, inside `PREFIX`, so that packages need no
  root-level directory and no mtree entry. `lsd`'s default search path is `~/Applications`,
  `/usr/local/Applications`, `/Applications` and `/System/Applications`; `OTO_APPLICATION_DIRS`
  overrides it. The Finder presents `/usr/local/Applications` as the top-level Applications.
  `/Applications` is an optional symlink that a site may add; it is not shipped and nothing in the code
  assumes it.
- **Nothing installed reads from a `.build` directory.** Resources come from `Bundle`: the theme's
  resource bundle is looked for in `Contents/Resources` of the running application first, then beside
  the executable. Each resource bundle lives once, in `libexec/otorongo`; `bin/` and the application
  bundles link to that copy.
- An application's executable is in `Contents/<platform>` of its bundle (`Contents/FreeBSD/Finder`).
- The launcher `otorongo-session` is generated from `tools/install/otorongo-session.in` with the prefix
  filled in. It names every component to `loginwindow` (`--windowserver`, `--bootstrapd`, `--agents`,
  `--lock`, `--service`, `--shell-service`); `loginwindow` does not search for them itself. A development
  tree passes its own paths the same way (the smoke scripts do).

## 6. Open items

- No release is tagged; `distinfo`, `GH_TAGNAME` and `MAINTAINER` are placeholders (§3.2).
- A poudriere build and `pkg install otorongo` in a clean jail on stock FreeBSD have not been run. On
  stock FreeBSD the packages have only been built and staged, not installed.
- The ports are amd64 only; aarch64 installs come from the cross-built stage (§3.4), not from a package
  of the desktop.
- `x11/otorongo-foreign` installs `docs/FOREIGN-THEME.md` from the source tree as a document; the port's
  `do-install` names that path.
- The `swift-runtime` package made by AbyssBSD's `tools/swift-cross` carries the ABI `FreeBSD:15:*`, so
  `pkg add` refuses it on FreeBSD 16 without `-o ABI=FreeBSD:15:aarch64`. The libraries run there.
- Not checked on any system: the `GIMP` option, the Firefox ESR policy path, the `FIREFOX` option in
  poudriere.
- The smoke helpers (virtual keyboard and pointer, menu client, samples) are in no package;
  `tools/smoke/install-helpers.sh` puts them in `PREFIX/libexec/otorongo-smoke`.
- The items of §1.5.
