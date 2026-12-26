# ADR-0002: BSD-2-Clause and clean provenance

- Status: Proposed
- Date: 2026-11-27

## Context

To be adoptable by AbyssBSD-Rust, Otorongo must meet that project's ADR-0007
(BSD-2-Clause; GPL never consulted) and its personality design's licence
table (§8), which leaves APSL-2.0 and LGPL open.

## Decision

- Otorongo code is **BSD-2-Clause**, with SPDX headers on every file.
- MIT inputs (ADE's protocol XML, Wayland protocol files) keep their
  headers.
- **Never consulted:** GPL sources, Darling in particular.
- **Not consulted until AbyssBSD-Rust decides:** GNUstep (LGPL) and Apple's
  APSL-2.0 sources (CF, objc4, AppKit-adjacent open source). *Amended
  2026-12-25 for GNUstep, below.*
- **Allowed references:** Apple's public documentation, the shape of the
  public API as published (class, method and constant names, declared
  behaviour), Cocotron (MIT), and the author's own ADE code.
- **Dependencies by linking** are permissive or weak-copyleft system
  libraries: wlroots (MIT), libwayland (MIT), cairo (LGPL-2.1/MPL-1.1, used
  under MPL), pixman (MIT), FreeType (FTL), HarfBuzz (MIT), fontconfig
  (MIT), xkbcommon (MIT), the Swift runtime and Foundation (Apache-2.0 with
  Runtime Library Exception), mDNSResponder (Apache-2.0), CUPS (Apache-2.0).
- No Apple artwork, fonts or screenshots are shipped. The fonts actually
  shipped (Noto Sans, OFL-1.1; DejaVu, Bitstream Vera and Arev) and the icon
  sources (Tango 0.8.90, public domain) are recorded in
  [LICENSES.md](../../LICENSES.md), which is the dependency register.

## Consequences

- Each new dependency's licence is recorded in `LICENSES.md` before it is
  added.
- The personality's choice on APSL-2.0 may later allow (but never require)
  consulting Apple's open source.

## Amendments (2026-11-30): LGPL, and protocols

**Dynamically linked LGPL libraries are fine.** The owner: "Dynamically
linked LGPL is fine. It doesn't infect our code with GPL disease."

**A protocol is an interface.** The owner, the same day: "Protocols are
interfaces by defintion cannot be restricted by the license", then "Oracle
lost.", and, asked whether to record it and drop a separate LGPL library for
GTK's protocol: "Yes, it's my ruling."

For `gtk_shell1` this means:

- Its description (GTK's `gtk-shell.xml`, LGPL-2.1-or-later) may be read for
  **the facts of the interface** only: the names of interfaces, requests,
  events and enumerations, their order, versions, argument types and values.
- Otorongo writes **its own protocol file** from those facts, BSD-2-Clause,
  with only what working with GTK needs. None of the original's comments,
  descriptions or other prose is copied, and the original isn't vendored.
- Code is generated from our file and built in as any other protocol's. This
  replaces the plan of the same day for an LGPL shared library of its own.
- **GPL is still never consulted**, including the GPL compositors that
  implement the protocol.
- Qt's and KDE's menu protocols stay out of Phase 4: the ruling's reason
  would cover them, but nothing has been decided about building them.
  GNUstep and Apple's APSL sources are as before.

Background, not legal advice and not the ground of the ruling: in *Google v.
Oracle* (2021) the US Supreme Court held Google's reuse of the Java
interfaces to be fair use, without deciding whether such interfaces are
copyrightable.

## Amendments (2026-12-25): GNUstep's libraries

**The owner's rule, again and wider:** "LGPL is safe and can be used only if
dynamically linked." What the owner objects to is the GPL's demand that code
which uses it takes its licence. So the wait for AbyssBSD's decision is over,
as far as GNUstep goes:

- **`libobjc2` may be used.** It is an Objective-C runtime from the GNUstep
  project under the MIT licence, not the LGPL, and FreeBSD's ports have it.
  `robin-map`, which it is built with, is MIT too.
- **GNUstep's Foundation (`gnustep-base`) may be linked, dynamically only.**
  Its `Source` and `Headers` are LGPL. Its `Tools`, `Examples` and `config`
  are GPL: nothing of ours links them, copies from them or ships them.
- **It is built without `libbfd`.** With `--enable-bfd` the whole library
  becomes GPL, as its own `configure` warns. FreeBSD's port keeps it off.
- **Never static, never vendored.** No LGPL source or object file goes into
  this repository or into one of our binaries.
- **Its sources are still not consulted** for code of our own, now because
  our code is BSD-2-Clause and written from Apple's public documentation.
  Compiling against its installed headers is using it, and is fine.
- Each library that it brings along is checked and listed in
  [LICENSES.md](../../LICENSES.md) before it is added.

**As before:** GPL is never consulted, linked or shipped. Apple's APSL sources
are not consulted until the personality decides.
