# Action-path probe

For the owner, on a Mac with Xcode (or the Swift toolchain) installed:

```sh
cd samples/action-probe
swift run ActionProbe
```

Expected: five `true` lines, three calls, and `PROBE OK`. Please report the
full output, and any compiler warnings or errors ("use #selector" warnings on
`Selector("…")` are expected and fine). The Otorongo half is the same
`main.swift` against Otorongo's AppKit (docs/frameworks/overview.md §2.8 and §4.3).
