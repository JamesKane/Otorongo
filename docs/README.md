<!-- SPDX-License-Identifier: BSD-2-Clause -->

# Otorongo documentation

These documents describe what the desktop and its frameworks do, and what they are designed to do. They are written
in the present tense and carry no history: git has it.

## Rules for documents

- Each starts with a `Status:` line: `built`, `partly built`, `designed, not built` or `reference`. In a partly
  built document, a section about something that does not exist yet says "Not built" in its first sentence.
- The code is the truth. A document that disagrees with the code is wrong: change the document, or the code, in
  the same commit.
- Sections are numbered, because source code cites them as `docs/<dir>/<file>.md §N`. Do not renumber; add at the
  end, or as a subsection at the end of a section.
- When the code changes, change the description. Do not append progress notes, dated sections, plans of work,
  reviews or records of runs.
- A decision is written as a rule with its reason, in the document of the thing it governs.
- An open item, a limit or a difference from Mac OS X 10.2 goes in the last section of the document it belongs
  to. What belongs to no one document goes in the [roadmap](overview/roadmap.md).

## Start here

| Document | Contents |
|---|---|
| [overview/vision.md](overview/vision.md) | Who Otorongo is for, its commitments, non-goals, the names |
| [overview/architecture.md](overview/architecture.md) | Processes, the framework stack, communication, file system layout, packages, the rules that cut across |
| [overview/roadmap.md](overview/roadmap.md) | What is built, what comes next, open items, risks |
| [guide/user-guide.md](guide/user-guide.md) | The desktop, for someone who used Jaguar |
| [guide/coming-from-cocoa.md](guide/coming-from-cocoa.md) | The frameworks, for a Mac developer |

## Working on the tree

| Document | Contents |
|---|---|
| [dev/engineering.md](dev/engineering.md) | Language, licence and provenance, packages, unsafe code, concurrency, tests, hazards |
| [dev/build-and-test.md](dev/build-and-test.md) | `tools/dev`, the FreeBSD jail and VM, benches, smoke scripts, goldens, environment variables |
| [dev/reference-screens.md](dev/reference-screens.md) | The rule that every screen is checked against Mac OS X 10.2, and the catalogue of references |
| [dev/packaging.md](dev/packaging.md) | The ports, the packages, the install layout, running a session from packages |
| [dev/platforms.md](dev/platforms.md) | The systems and machines Otorongo runs on, and what works on each |

## Frameworks

| Document | Contents |
|---|---|
| [frameworks/overview.md](frameworks/overview.md) | Scope, the modules, the shape of the API, `OtoRuntime`, building an application, library evolution |
| [frameworks/coregraphics.md](frameworks/coregraphics.md) | Quartz 2D over cairo: contexts, paths, images, colour |
| [frameworks/text.md](frameworks/text.md) | Fonts, shaping, line breaking, bidirectional text, attributed strings, RTF, undo |
| [frameworks/appearance.md](frameworks/appearance.md) | Aqua as data: the theme, the draw-list language, colour variants, icons |
| [frameworks/appkit.md](frameworks/appkit.md) | AppKit: the application, events, the Wayland client, responders, menus |
| [frameworks/appkit-windows.md](frameworks/appkit-windows.md) | Windows, panels, sheets, views, drawing, the standard panels, documents |
| [frameworks/appkit-controls.md](frameworks/appkit-controls.md) | Controls, scroll views, tables, outlines, browsers, split and tab views |
| [frameworks/appkit-text.md](frameworks/appkit-text.md) | The text view and the text system classes, fonts, rulers, input methods |
| [frameworks/appkit-exchange.md](frameworks/appkit-exchange.md) | Pasteboard, dragging, Services, the workspace, notifications, defaults |
| [frameworks/api-coverage.md](frameworks/api-coverage.md) | Every public type and member, generated from the source by `tools/docs/api-coverage.py` |

## Desktop

| Document | Contents |
|---|---|
| [desktop/windowserver.md](desktop/windowserver.md) | The compositor: wlroots from Swift, the frame contract, protocols, window rules, effects, input |
| [desktop/session.md](desktop/session.md) | `loginwindow`, the greeter, PAM and the authentication helper, virtual terminals, the lock, log out |
| [desktop/shell.md](desktop/shell.md) | The menu bar, the Dock, the Finder |
| [desktop/applications.md](desktop/applications.md) | TextEdit, Terminal, Preview, Activity Monitor, System Profiler, System Preferences |
| [desktop/services.md](desktop/services.md) | `bootstrapd`, the message format, the services, bundles, preferences |
| [desktop/foreign-apps.md](desktop/foreign-apps.md) | GTK, Qt and X11 applications: frames, the global menu bar, `dbus-bridge`, themes |

## Designed, not built

| Document | Contents |
|---|---|
| [designs/macos-personality.md](designs/macos-personality.md) | Otorongo's kits as the framework layer of AbyssBSD's macOS personality |
| [designs/objective-c.md](designs/objective-c.md) | Foundation, CoreFoundation and AppKit in Objective-C: one source for native and Mach-O programs |

## Elsewhere

- [man/](man/README.md): the manual pages.
- `../refcheck/`: the reference records, scene recipes and tolerances ([README](../refcheck/README.md)).
- `../Themes/Aqua/`: the generated lists of every part and every measured figure.
- `../samples/TWO-SDK.md`: building the sample against Apple's SDK on a Mac.
- `../LICENSES.md`: what Otorongo depends on, and under which licence.
