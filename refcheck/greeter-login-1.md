# refcheck: greeter-login-1

- Verdict: **PASS**
- Date: 2026-12-17
- Reference: `login-1`, crop 272,214,480,340
- Render: git `a069062+dirty`
- Theme: `Packages/otorongo-appearance/Sources/Appearance/Themes/Aqua` (OTO_THEME_DIR)
- Size: 480×340
- Differing pixels: 0.02 %
- Bars: ΔE ≤ 2.0 fills, ≤ 3.0 gradients (OKLab ×100); geometry 0 px; regions ≥ 4 px over 48

## Deviations (deliberate)

- Composed where the references have no part: the product mark and name (Otorongo's own mark: docs/desktop/shell.md §3.1), the person's picture, the round glass buttons (drawn by hand in GreeterWindow.swift, no part yet) and their captions, and the computer name are masked. Judged: the pinstripe panel, its size and position, and the WindowServer's shadow.
