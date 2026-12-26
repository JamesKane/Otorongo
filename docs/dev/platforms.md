<!-- SPDX-License-Identifier: BSD-2-Clause -->
# Platforms: where Otorongo runs and what works there

Status: reference

Otorongo runs on FreeBSD 15 (the first system and the reference) and on AbyssBSD, which runs the same
binaries, on amd64 and aarch64. Linux is a development host: the kits and the tests build and run there,
and the WindowServer runs headless or nested, but no Linux install is supported. This document lists the
systems (§1), what a system must provide (§2), what is known to work on each (§3), and the open platform
defects (§4). The design of a session on a virtual terminal is in
[session.md §5](../desktop/session.md); the packages are in [packaging.md](packaging.md).

## 1. The systems

| System | Machine | Display path |
|---|---|---|
| Linux x86_64 (development) | workstation | headless, or nested in another compositor |
| FreeBSD 15 amd64 | the CI jail ([build-and-test.md §3](build-and-test.md)); a local VM | headless only: a jail has no seat and no display |
| AbyssBSD amd64 | QEMU guest under KVM, FreeBSD 15.2 userland | virtio-gpu (no render node), software renderer |
| AbyssBSD aarch64 | QEMU guest under emulation, FreeBSD 15.2 userland | virtio-gpu, software renderer |
| AbyssBSD amd64 | Gigabyte X870E, Ryzen 9 7900X, Radeon 610M, HDMI at 1920×1080 | GPU renderer (GLES 2) |
| AbyssBSD aarch64 | Orange Pi 6 Plus (CIX Sky1), DisplayPort at 1680×1050 | komeda display, software renderer |
| FreeBSD 16-CURRENT aarch64 | Orange Pi 6 Plus | headless only (§4.1) |

"Software renderer" is wlroots' pixman renderer on a dumb buffer. "Headless" is wlroots' headless
backend with the pixman renderer: the whole desktop runs, with virtual input, and nothing is shown.

## 2. What a system must provide

### 2.1 For the kits and applications

- Swift 6.4 with Foundation and Dispatch. On FreeBSD amd64 that is the `swift6` package; on aarch64 the
  programs are cross-built ([packaging.md §3.4](packaging.md)). At run time only the `swift-runtime`
  package is needed.
- cairo, pixman, libjpeg-turbo, FreeType, HarfBuzz, fontconfig, libxkbcommon, libwayland, and
  `libepoll-shim` on FreeBSD (it comes with libwayland). Fonts: DejaVu and Noto Sans (`dejavu`,
  `noto-basic`).
- From the kernel and libc, behind `otorongo-platform`: `_Fork` and, on FreeBSD, `pdfork(2)` process
  descriptors; Unix sockets of type `SOCK_SEQPACKET` with descriptor passing and the peer's credentials;
  sealed memory descriptors; PAM for the login window and the lock.

### 2.2 For the desktop session

- **wlroots 0.20** (`wlroots020`), with Mesa (`mesa-dri`, `mesa-libs`) and `hwdata`.
- **A DRM/KMS display device** under `/dev/dri`. Dumb buffers are enough (the software renderer). With a
  render node and GLES 2 the WindowServer uses the GPU. When wlroots cannot create a renderer for the
  card and `WLR_RENDERER` is not set, the WindowServer falls back to the pixman renderer by itself.
  `WLR_DRM_DEVICES` chooses the card when there are several (for example a firmware framebuffer card
  beside the real one).
- **seatd**, running, with the session's user in group `video`. The session uses
  `LIBSEAT_BACKEND=seatd`. seatd opens the display and input devices for the WindowServer and revokes
  them on a switch of virtual terminal.
- **Virtual terminals** (`vt(4)`): `VT_ACTIVATE` and the query of the active terminal, through the
  terminal's own device. seatd binds the seat to the terminal in front when the seat is opened, so the
  terminal is switched to before the session starts ([packaging.md §2.1](packaging.md)).
- **evdev** input nodes (`/dev/input/event*`) and **libinput**, which on FreeBSD classifies devices
  through `libudev-devd`.
- A runtime directory with a short path (`/var/run/user/UID` from the rc script). FreeBSD has no
  `/run/user`.
- Xwayland (`xwayland`), only when X11 applications are wanted (`OTO_XWAYLAND=1`).
- For login as an ordinary user: PAM, and the root helper `otorongo_authd`.

### 2.3 What the kernel's display driver must do

These are behaviours the WindowServer depends on. A driver without one of them shows the
symptom given, and most are invisible in a guest whose events the DRM core's own timer stamps.

- **Vertical-blank and page-flip event times are on the clock `CLOCK_MONOTONIC` reads.** The
  WindowServer schedules its next frame from the present time. A driver that stamps events from a
  counter with another origin (one that runs from power-on) gives a deadline far in the future: the
  screen keeps its first frame and the pointer does not move.
- **A page flip is reported done when the hardware has latched the new buffer**, not at an earlier
  vertical-blank line. Reported early, the compositor gets the old buffer back while it is still scanned
  out and draws into it: tearing.
- **A commit waits for the write fences on its new buffers.** Otherwise a flip can show a buffer the GPU
  has not finished: strips and flicker under a GPU client.
- **The console returns to the display when the DRM master is dropped on a switch to a text terminal.**
  Otherwise the screen keeps the compositor's last frame while the text console is active.
- **A GPU reset is reported to user space** so that the renderer can see its context lost. The
  WindowServer then makes a new renderer and allocator and every texture again.
- Without the GPU's firmware installed, the session falls back to the software renderer without a
  message.

## 3. What works where

### 3.1 The desktop

| | FreeBSD 15 amd64 (jail) | AbyssBSD amd64 guest | AbyssBSD aarch64 guest | X870E, AbyssBSD | Orange Pi, AbyssBSD | Orange Pi, FreeBSD 16 |
|---|---|---|---|---|---|---|
| Package tests (`tools/dev test`) | pass | — | — | — | — | — |
| Ports build and install | build and stage ([packaging.md §4](packaging.md)) | pass | cross-built stage | package installed | cross-built stage | cross-built stage |
| Headless smokes (§3.2) | pass (from the build tree) | pass | pass | pass (those run) | pass | pass |
| Session on a DRM card, started by rc on terminal 9 | not possible | pass, software | pass, software | pass, GLES 2 | pass, software | fails: the board resets (§4.1) |
| Input through evdev, libinput and seatd | — | pass (virtio keyboard and mouse) | pass (USB keyboard, tablet, mouse; virtio keyboard) | pass | pass (USB) | — |
| Switch of virtual terminal away and back, windows and layer surfaces kept | — | pass (by `loginwindow --activate-vt` and by Ctrl-Alt-F1) | pass | pass | pass | — |
| Login through the greeter with PAM | — | pass (as root; as an ordinary user through `otorongo_authd`) | pass (as root) | pass (log out and in again) | pass (ordinary user through `otorongo_authd`) | — |
| Lock screen with a real password | — | not run | not run | pass | not run | — |
| `settings-helper` from rc | — | pass | pass | pass (Remote Login, the padlock) | not run | — |
| Restart and Shut Down from the system menu | — | not run | not run | pass | not run | — |
| GPU rendering | — | no render node | not tried | pass (Radeon 610M) | not tried (the Mali GPU is not used) | — |
| Recovery from a GPU reset | — | — | — | pass | — | — |
| Frame benches on the real display (C1, C2) | — | — | — | pass | headless backend only | — |
| Foreign applications on the DRM session | — | — | — | Firefox (with video and sound), `gtk3-demo`, `glmark2` | Firefox (with video), `gtk3-demo` | — |
| SDK client (`sdk-client.sh`) | pass | pass | no native compiler | not run | no native compiler | no native compiler |

Notes:

- On the X870E the frame benches run the WindowServer on the HDMI output itself: at most 1 missed flip
  in 900 frames alone, and none in 1,024 measured frames beside six hostile clients and a full-speed GL
  program, with the healthy client keeping the display's period.
- On the Orange Pi the hostile-client bench (C2) passes on the board's CPUs with the headless backend at
  240 Hz. The bench harness has no mode for a DRM output there, and the C1 bench programs are not part
  of the cross build.
- A GPU reset under a session with Firefox open: the WindowServer draws with a new renderer and Firefox
  keeps its processes and its frame rate. A GL client that does not watch for a reset ends with an
  error, as it would under any compositor.

### 3.2 The smoke scripts

The scripts are described in [build-and-test.md §5](build-and-test.md). "Installed" columns ran against
the installed system (`OTO_PREFIX=/usr/local`), with nothing read from a `.build` directory.

| Smoke | AbyssBSD amd64 guest | AbyssBSD aarch64 guest | X870E, AbyssBSD | Orange Pi, AbyssBSD | Orange Pi, FreeBSD 16 |
|---|---|---|---|---|---|
| `session` | pass | pass with `OTO_SMOKE_SLOW=3` | pass | pass | pass |
| `staged-session` | pass | pass (`OTO_SMOKE_WAIT=30`) | pass | pass | pass |
| `services` | pass | pass | pass | pass | pass |
| `greeter` | pass | pass | pass | pass | pass |
| `lock`, `lock-trigger` | pass | pass | pass | pass | pass |
| `dockbounce`, `dockhide` | pass | pass | pass | pass | pass |
| `effects` | pass | pass | pass | pass | pass |
| `finder-watch` | pass | pass | pass | pass | pass |
| `hotcorner` | pass | pass | pass | pass | pass |
| `activitymonitor` | pass | pass | pass | pass | pass |
| `systempreferences` | pass | pass | pass | pass | pass |
| `systemprofiler` | not run | not run | pass | not run | not run |
| `terminal`, `terminal-session` | pass | pass | pass | pass | pass |
| `textedit-files` | pass | pass | pass | pass | pass |
| `samples` | pass | pass | not run (needs `otorongo-devel`) | pass | pass |
| `xwayland` | pass | pass | not run (no Xwayland on the medium) | pass | pass |
| `xwayland-qt` | pass | pass | not run | pass | pass |
| `gtkchooser` | pass | pass | pass | pass | pass |
| `gtktheme` | pass | pass | not run (needs `otorongo-foreign`) | pass | pass |
| `vt-session` (a real DRM card) | pass | pass | pass | pass | not run to a result (§4.1) |
| `sdk-client` | pass | not applicable | not run | not applicable | not applicable |
| Firefox policy read | pass | not run | not run | not run | not run |

The emulated aarch64 guest is 3 to 10 times slower than a native CPU. `session.sh` does not pass there at
the default timing: typed keys and clicks outrun the Finder. `OTO_SMOKE_SLOW=3` passes everything. Real
aarch64 hardware needs no stretch.

On an installed system the session smokes need: the smoke helpers
(`tools/smoke/install-helpers.sh`); for the foreign-application smokes `xwayland`, `xmessage`, `kcalc`,
`gtk3`, `dbus` and a C compiler; and the databases that packages' triggers make (file types, icons,
picture formats, settings). A system installed with `pkg -r` into another root has not run those
triggers, and GTK programs abort there until they are run.

## 4. Open platform defects and limits

### 4.1 Stock FreeBSD 16-CURRENT on the Orange Pi 6 Plus resets on the first modeset

With the stock kernel's `komeda` driver, starting any wlroots compositor through seatd on the display
resets the board within seconds. Stock `sway` reproduces it, so the cause is not Otorongo. Switching the
virtual terminal alone (`loginwindow --activate-vt 9` and back) is fine. The headless smokes all pass on
that system. On AbyssBSD's own display driver the same session runs.

### 4.2 No DRM session has run on stock FreeBSD

FreeBSD 15 is the reference system, but every DRM session result in §3 is on AbyssBSD's kernel. On stock
FreeBSD the evidence is the package tests, the ports build and the headless session in a jail, and the
headless smokes on FreeBSD 16. A session on a display under stock FreeBSD 15 with drm-kmod is untested.

### 4.3 QEMU's virtio tablet is refused by libinput

libinput rejects the device ("kernel bug: device failed touchpad sanity checks"): the tablet advertises
absolute axes with `BTN_LEFT` and `BTN_TOUCH`, and `libudev-devd` classifies that as a touchpad. The
kernel driver forwards the device's own description, as FreeBSD's `vtinput` does. In a guest use
`virtio-mouse`, or a USB tablet. In QEMU, `input-send-event` takes a display as its `device`, so virtio
input devices are bound to the display with `display=`.

### 4.4 Xwayland on FreeBSD gives an X window no process id

wlroots takes an X window's process id from the X server's resource extension, and FreeBSD's `xwayland`
package answers it with no id. The WindowServer therefore reads the window's `_NET_WM_PID` property over
its own libxcb connection when wlroots has none. That value is the client's claim; `dbus-bridge` pairs a
Qt application's menu registration with the window only when the kernel's process id for the registering
connection equals it.

### 4.5 Foundation and libdispatch on FreeBSD

- A waiting Foundation run loop on the FreeBSD toolchain asks the kernel to wait for no time, over and
  over, so an idle application would use a whole processor. AppKit waits in `poll(2)` itself there
  ([engineering.md §10.2](engineering.md)).
- A pending libdispatch timer (`asyncAfter`, a timer source) keeps a processor busy until it fires:
  libdispatch arms the kernel's absolute timer with uptime, which the kernel reads as the time of day.
  Foundation's `Timer` is not affected. AbyssBSD's amd64 runtime ships a patched libdispatch, with which
  an idle application uses no CPU.
- `timeout(1)` on FreeBSD waits for every descendant of the command, so a script whose command leaves
  processes behind hangs. `run-installed.sh` uses its own watchdog.

### 4.6 No native Swift compiler on FreeBSD aarch64

The `swift6` package exists for amd64 only. aarch64 binaries are cross-built with AbyssBSD's
`tools/swift-cross`. So on aarch64 the ports do not build, the SDK has no compiler to serve, and
`sdk-client.sh` cannot run.

### 4.7 Memory for the build

A release build of the runtime port with 8 compiler jobs needs more than 12 GB. A build machine with less
needs swap, or fewer jobs.

### 4.8 Not verified anywhere

- A monitor unplugged and plugged back, a renamed connector, and a second display, on hardware. (The
  code path is the same as the switch of virtual terminal, where wlroots destroys and re-announces every
  output.)
- The lock screen across a switch of virtual terminal with a re-announced output.
- GPU rendering on the Orange Pi's Mali GPU under an Otorongo session, and on virtio-gpu 3D.
- A session with an IOMMU (the Arm SMMU) enabled in a guest.
- The `auth-helper`'s kill of a hung PAM conversation and its limit on simultaneous conversations, on a
  running system (unit tests cover the decisions).
- GIMP, and Firefox ESR's policy path.
- On the Orange Pi with flips completed at the latch, one missed flip in 300 frames of the
  WindowServer alone: the compositor has slightly less time per frame there.
- Why Firefox draws its own title bar in an installed session on hardware, when its policy asks for the
  Aqua frame ([foreign-apps.md §1 and §8](../desktop/foreign-apps.md)). A foreign program whose icon is
  a theme name shows the generic application icon in the Dock.
