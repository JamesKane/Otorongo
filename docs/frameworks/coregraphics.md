<!-- SPDX-License-Identifier: BSD-2-Clause -->

# CoreGraphics

Status: built

`CoreGraphics` (package `otorongo-coregraphics`) is the Quartz 2D drawing API over a private cairo backend. It is
the one drawing interface in Otorongo: AppKit, `Appearance`, the text engine, the shell and the WindowServer's
window art all draw through it. It draws into bitmaps in memory. It does not open windows and has no GPU path.

The API is spelled as Apple's Swift overlay spells it. What is not listed here does not exist; using it is a
compile error ([overview.md §1](overview.md)).

## 1. Types and functions

### 1.1 Geometry

`CGFloat`, `CGPoint`, `CGSize`, `CGRect` and `CGRectEdge` are Foundation's, re-exported, so `import CoreGraphics`
is enough, as on a Mac. Defined here, both `@frozen`:

| Type | Members |
|---|---|
| `CGAffineTransform` | `a b c d tx ty`; `identity`; `init(translationX:y:)`, `init(scaleX:y:)`, `init(rotationAngle:)`; `isIdentity`; `concatenating`, `translatedBy`, `scaledBy`, `rotated(by:)`, `inverted()` |
| `CGVector` | `dx`, `dy`, `zero` |

`CGPoint`, `CGSize` and `CGRect` gain `applying(_:)`.

### 1.2 Paths

`CGPath` (immutable) and `CGMutablePath`.

| Group | Members |
|---|---|
| Construction | `CGPath(rect:transform:)`, `CGPath(ellipseIn:transform:)`, `CGPath(roundedRect:cornerWidth:cornerHeight:transform:)`, `CGMutablePath()` |
| Building (`CGMutablePath`; each takes an optional `transform`) | `move(to:)`, `addLine(to:)`, `addLines(between:)`, `addQuadCurve(to:control:)`, `addCurve(to:control1:control2:)`, `closeSubpath()`, `addRect`, `addRects`, `addEllipse(in:)`, `addRoundedRect(in:cornerWidth:cornerHeight:)`, `addArc(center:radius:startAngle:endAngle:clockwise:)`, `addRelativeArc(center:radius:startAngle:delta:)`, `addArc(tangent1End:tangent2End:radius:)`, `addPath(_:)` |
| Queries | `isEmpty`, `currentPoint`, `boundingBox`, `boundingBoxOfPath`, `contains(_:using:transform:)`, `applyWithBlock(_:)` (with `CGPathElement`, `CGPathElementType`) |
| Copies | `copy()`, `copy(using:)`, `mutableCopy()` |

A curve or line added to a path that has no current point is ignored, as Quartz does, and noted once (§7).

### 1.3 Colour

| Type | Members |
|---|---|
| `CGColorSpace` | `init?(name:)` with `CGColorSpace.sRGB`, `.genericRGBLinear`, `.linearSRGB`, `.genericGrayGamma2_2`, `.linearGray`; `model` (`.rgb`, `.monochrome`), `name`, `numberOfComponents`; the functions `CGColorSpaceCreateDeviceRGB()` and `CGColorSpaceCreateDeviceGray()` |
| `CGColor` | `init?(colorSpace:components:)`, `init(red:green:blue:alpha:)`, `init(srgbRed:green:blue:alpha:)`, `init(gray:alpha:)`; `colorSpace`, `components`, `numberOfComponents`, `alpha`, `copy(alpha:)`; `black`, `white`, `clear`; `Equatable` |

The space names are `String` constants here (they are `CFString` on a Mac). Colour handling is in §4.

### 1.4 Gradients

`CGGradient(colorsSpace:colors:locations:)` and `CGGradient(colorSpace:colorComponents:locations:count:)`. With no
locations the stops are spread evenly. Stops at one location keep the order given, which makes a hard edge.

### 1.5 Images

| Type | Members |
|---|---|
| `CGDataProvider` | `init?(data:)`, `data` |
| `CGImage` | `init?(width:height:bitsPerComponent:bitsPerPixel:bytesPerRow:space:bitmapInfo:provider:decode:shouldInterpolate:intent:)`; `init?(maskWidth:height:bitsPerComponent:bitsPerPixel:bytesPerRow:provider:decode:shouldInterpolate:)` (an image mask: 0 paints, 255 masks out); `width`, `height`, `bitsPerComponent`, `bitsPerPixel`, `bytesPerRow`, `colorSpace`, `bitmapInfo`, `alphaInfo`, `isMask`, `shouldInterpolate`, `dataProvider`; `cropping(to:)` |

An image is immutable and `Sendable`. It keeps the bytes it was given (what `dataProvider` returns) and a drawing
plane converted once at creation. The pixel layouts accepted are those of §3.

### 1.6 The context

`CGContext` is a bitmap context, created with `CGContext(data:width:height:bitsPerComponent:bytesPerRow:space:
bitmapInfo:)`. Passing nil data makes the context allocate and zero its own memory; `bytesPerRow` 0 means the
minimum. Width and height are at most 32,767.

| Group | Members |
|---|---|
| Properties | `width`, `height`, `bitsPerComponent`, `bitsPerPixel`, `bytesPerRow`, `colorSpace`, `bitmapInfo`, `alphaInfo`, `data`, `flush()`, `makeImage()` |
| Graphics state | `saveGState()`, `restoreGState()` |
| Transform | `ctm`, `userSpaceToDeviceSpaceTransform`, `translateBy(x:y:)`, `scaleBy(x:y:)`, `rotate(by:)`, `concatenate(_:)`, `convertToDeviceSpace(_:)`, `convertToUserSpace(_:)` (points and rectangles) |
| Colour and stroke state | `setFillColor`, `setStrokeColor` (a `CGColor`, RGBA components, or gray and alpha), `setAlpha`, `setLineWidth`, `setLineCap`, `setLineJoin`, `setMiterLimit`, `setLineDash(phase:lengths:)`, `setBlendMode`, `setShouldAntialias`, `setAllowsAntialiasing`, `interpolationQuality` |
| Shadow | `setShadow(offset:blur:)`, `setShadow(offset:blur:color:)` |
| Current path | `beginPath()`, `move(to:)`, `addLine(to:)`, `addLines(between:)`, `addCurve(to:control1:control2:)`, `addQuadCurve(to:control:)`, `addRect`, `addRects`, `addEllipse(in:)`, `addArc(center:radius:startAngle:endAngle:clockwise:)`, `addArc(tangent1End:tangent2End:radius:)`, `addPath`, `closePath()`; `isPathEmpty`, `currentPointOfPath`, `boundingBoxOfPath`, `path` |
| Painting | `fillPath(using:)`, `eoFillPath()`, `strokePath()`, `drawPath(using:)`; `fill(_:)` (one rectangle or several), `fillEllipse(in:)`, `stroke(_:)`, `stroke(_:width:)`, `strokeEllipse(in:)`, `strokeLineSegments(between:)`, `clear(_:)` |
| Clipping | `clip(using:)`, `clip()`, `eoClip()`, `clip(to:)` (one rectangle or several), `clip(to:mask:)`, `boundingBoxOfClipPath` |
| Images and gradients | `draw(_:in:)`, `drawLinearGradient(_:start:end:options:)`, `drawRadialGradient(_:startCenter:startRadius:endCenter:endRadius:options:)` |
| Transparency layers | `beginTransparencyLayer(auxiliaryInfo:)`, `beginTransparencyLayer(in:auxiliaryInfo:)`, `endTransparencyLayer()` |
| Text hooks | `textMatrix`, `textPosition` (not part of the graphics state, as in Quartz) |

### 1.7 Enumerations and option sets

`CGLineCap`, `CGLineJoin`, `CGPathFillRule`, `CGPathDrawingMode`, `CGInterpolationQuality`, `CGBlendMode`,
`CGImageAlphaInfo`, `CGColorRenderingIntent`, `CGPathElementType`, and the option sets `CGBitmapInfo` and
`CGGradientDrawingOptions`. They are Swift types that carry **Apple's raw values exactly**, so that a C face can
declare headers with the same values and convert by raw value ([overview.md §6](overview.md), rule 8).

## 2. The backend

### 2.1 Privacy

The backend is cairo with pixman, reached through a system-library target `CCairo` that is imported with
`internal import`. No `cairo_t` appears in any public signature or in the `.swiftinterface`. Two small C targets
sit beside it: `CGBackend` (the blur and alpha-plane helpers) and `CGJPEG` (§5). Replacing the backend changes
nothing outside the package.

### 2.2 Coordinate spaces

- *User space* is what the caller draws in. The current transformation matrix maps it to base space.
- *Base space* is the bitmap's own coordinates: origin at the bottom left, y up, as Quartz bitmap contexts are.
- *cairo's device space* has y down. One fixed flip, set when the context is created, maps base space to it. The
  flip never leaves the context's implementation.

Whether a view is flipped is AppKit's business. The conversion to Wayland's top-left origin happens once, where a
window's backing store is handed to the compositor.

### 2.3 Paths

The current path is kept in base space. Quartz transforms points by the matrix in force when they are *added*, not
when the path is painted; keeping the path transformed gives the same result when the matrix changes between adding
and painting. A stroke's line width is in the user space of the moment of painting.

### 2.4 The compositing pipeline

Every painting operation goes through one routine. With no shadow, no soft mask and full global alpha it draws
directly with the blend mode's operator. Otherwise it draws into an offscreen group and lays the group down with
the state's global alpha, shadow, soft mask and blend mode. Transparency layers are groups composited the same way,
so a layer casts one shadow and takes one alpha for everything drawn in it.

- **Shadows** are the group's alpha, blurred and tinted. The blur is three box passes in each direction, which
  approximates a Gaussian; its standard deviation is half the `blur` argument, in device pixels. Only the bounding
  box of the ink, padded by the blur's reach, is blurred.
- **Soft masks** come from `clip(to:mask:)`: an image mask's inverse, a gray image's luminance, or an alpha-only
  image's alpha, mapped onto the rectangle. Outside the rectangle nothing paints. Copies of the graphics state share
  the mask.
- **Blend modes** act only where the drawing has ink, as in Quartz. `copy` and `clear` replace through the drawing's
  coverage and not the whole clip. A transparency layer is laid down as an image is, so its shape is the whole clip.
- **Antialiasing** is on unless `setShouldAntialias(false)` or `setAllowsAntialiasing(false)`.
- **Interpolation quality** maps to cairo's filters: none to nearest, low to fast, default and medium to good, high
  to best.

### 2.5 Inputs Quartz treats as "draw nothing"

A cairo error is sticky: one failed call disables the cairo context for good. The context therefore checks, before
cairo sees them, the inputs Quartz draws nothing for: a matrix that cannot be inverted or is not finite, an empty or
non-finite image rectangle, a dash pattern with no positive length, and a `restoreGState()` with no matching save.
A restore inside a transparency layer never pops a save made outside the layer. `endTransparencyLayer()` closes any
saves left open inside the layer first.

### 2.6 Interfaces for the kits above

These are `@_spi(Otorongo)`: visible to Otorongo's own packages, not to applications.

| Interface | For |
|---|---|
| `CGContext._withBackend(_:)` | The text engine. Runs a closure with the cairo context set up to paint in user space with the fill colour, through the full pipeline. |
| `CGContext._drawBlurred(blur:color:offset:_:)` | `Appearance`. Draws a closure's output offscreen and paints only its blurred alpha in a colour, moved by an offset: a glow, a cast shadow, a halo under text. |
| `CGImage.decode(_:)`, `decodePNG(_:)`, `pngData()`, `pixel(x:y:)`, `ImageFormat` | Picture files (§5), tests and the reference-check tool. |
| `CGColor.srgba` | A colour as sRGB-encoded components. |
| `ColorMath` | The one copy of the sRGB transfer curve, OKLab conversion, Rec. 709 luma and hexadecimal colour parsing. |
| `Unsupported.note(_:instead:from:)` | The say-once report of §7, shared by all kits. |

## 3. Pixel layouts

The native plane is premultiplied BGRA, 8 bits per component (cairo's ARGB32 on a little-endian machine). This is
also Wayland's `ARGB8888` shared-memory format and `DRM_FORMAT_ARGB8888`, so a window's backing store and the
WindowServer's textures need no conversion.

Only 8 bits per component is supported. The layouts a context or an image accepts:

| Space | `CGImageAlphaInfo` | Byte order | Bytes in memory |
|---|---|---|---|
| RGB | `premultipliedFirst` | `byteOrder32Little` | B G R A (native) |
| RGB | `noneSkipFirst` | `byteOrder32Little` | B G R x (native, opaque) |
| RGB | `premultipliedLast` | default or `byteOrder32Big` | R G B A |
| RGB | `premultipliedFirst` | default or `byteOrder32Big` | A R G B |
| RGB | `last` (straight alpha) | default or `byteOrder32Big` | R G B A |
| RGB | `noneSkipLast` | default or `byteOrder32Big` | R G B x |
| gray | `none` | | one gray byte |
| any | `alphaOnly` | | one alpha byte |

Any other combination makes the initialiser return nil, as Quartz does for layouts it does not support, with a
note (§7).

A context over a native layout draws straight into the caller's memory. A context over any other layout draws into
a native plane of its own and copies the changed pixels back to the caller's memory, in the caller's layout, after
each operation; it starts from what the caller's memory held. `data` always returns the caller-visible pixels.
Gray is written back as the Rec. 709 luma of the premultiplied colour.

## 4. Colour

The backend composites in sRGB. Every colour is converted to sRGB-encoded components when it is used:

| Space | Treatment |
|---|---|
| `sRGB`, device RGB, device gray | Used as given. Device spaces are treated as sRGB. |
| `genericRGBLinear`, `linearSRGB`, `linearGray` | Encoded with the sRGB transfer curve. |
| `genericGrayGamma2_2` | Decoded with gamma 2.2, then encoded with the sRGB curve. |

Components are clamped to 0…1. A gradient defined in a linear space interpolates linearly in light, as Quartz does;
the backend reproduces that by inserting 16 intermediate stops between each pair. A gradient in sRGB interpolates
the encoded values.

There is no colour management beyond this: no ICC profiles, no wide gamut, no rendering intents.

## 5. Pictures: PNG, JPEG, GIF, TIFF

Applications get images through AppKit's `NSImage`. Underneath, `CGImage.decode(_:)` reads a picture file. On a Mac
this is ImageIO's job; here it is part of `CoreGraphics` and is not public API.

- **The format is told from the first bytes, never from the file's name** (`ImageFormat(sniffing:)`).
- **Files are read as bytes.** Every length, offset and count in a file is checked before it is used. A file that
  lies yields nil, never a crash. A decoded picture may have at most 100,000,000 pixels.

| Format | Decoder | Covers |
|---|---|---|
| PNG | cairo | What cairo's PNG reader covers. Also the only format written (`pngData()`). |
| JPEG | libjpeg-turbo, in the C target `CGJPEG` | Baseline and progressive, gray and YCbCr. CMYK is refused. The whole read is in C because the library reports errors with `longjmp`, which Swift cannot survive. |
| GIF | Swift, in this package | The first picture only, placed on the logical screen, with its transparent colour clear. No animation. |
| TIFF | Swift, in this package | The first image of a baseline file: 1, 2, 4 or 8 bits gray or palette, 8-bit RGB with or without alpha, chunky, in strips, uncompressed or with PackBits or LZW (with or without the horizontal predictor). |

There is no PDF support of any kind: no PDF context, no PDF reading. The permissively licensed PDF renderers are
large, and the others are under licences Otorongo does not link.

## 6. Differences from Apple's CoreGraphics

- Bitmap contexts only. No PDF, window, layer or display-list contexts.
- 8 bits per component only; no floating-point or 16-bit contexts.
- sRGB compositing only (§4). `CGColorRenderingIntent` other than the default and perceptual is ignored, with a
  note. `CGImage` decode arrays are ignored, with a note.
- `CGBlendMode.plusDarker` draws as `normal`, with a note.
- A radial gradient extended on one side only is extended on both, with a note.
- `beginTransparencyLayer(in:)` treats its rectangle as a hint, which Quartz allows; the layer covers the clip.
- `auxiliaryInfo` of a transparency layer is ignored.
- Colour space names are `String`, not `CFString`.
- No `CGFont`, glyph drawing, `CGPattern`, `CGShading`, `CGFunction`, `CGLayer`, `CGPDFDocument`,
  `CGDataConsumer`, `CGImageSource` or `CGImageDestination`. Glyphs are drawn by the text engine through the
  backend interface of §2.6 ([text.md §4](text.md)).
- No path set operations (union, intersection), no `CGPath` stroking to a path, no dashed copies.

## 7. Unsupported cases are said once

No silent stubs: something a kit accepts but cannot honour is reported once per process on standard error, and then
the nearest documented thing is done. The line has the form

    CoreGraphics: unsupported: CGBlendMode.plusDarker; normal (first use only)

`Unsupported.note(_:instead:from:)` is the one implementation; the kits above use it with their own name. The cases
CoreGraphics reports are those marked "with a note" in §6, a context or image in an unsupported layout (§3), a dash
pattern with a negative or non-finite length or none above zero (drawn solid), and a path segment added with no
current point.

## 8. Tests and binary compatibility

The unit tests draw small bitmaps whose pixels are known analytically: the state stack, matrix composition, clip
intersection, path bounding boxes, dash phase, even-odd against winding, alpha values at known pixels, a rectangle
at a half-pixel offset, a gradient's ends and midpoint. A second group covers the decoders with damaged and lying
files, and a third the inputs of §2.5.

`CoreGraphics` is built with library evolution. `tools/check-library-evolution.sh` shows that a client built
against its `.swiftinterface` keeps working when `CGContext`'s private stored layout changes
([overview.md §7](overview.md)).

## 9. Limits

- No GPU rasterization. The compositor composites on the GPU; applications rasterize on the CPU through cairo.
- A context over a non-native layout copies pixels back after every operation, which is slow for large contexts.
  Draw into a native layout (§3) where speed matters.
- Shadows cost an offscreen group and a blur per painting operation. Wrap several operations in one transparency
  layer to pay once.
- Whether Jaguar interpolated its gradients in device space or in light is not settled by measurement; sRGB
  gradients interpolate encoded values.
- There is no cross-check of the test scenes against real Quartz.
