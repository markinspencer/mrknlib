# Draw a label with the built-in font

Import `mrknlib` once. `measure_default_text` works before you open a window.
Call `draw_default_text` inside a 2D frame. Both calls accept a positive
integer `scale`. Drawing takes a top-left position and an optional tint.
The tint defaults to `WHITE`.

```jai
m :: #import "mrknlib";

metrics, error := m.measure_default_text("Score", scale = 2);
```

After a successful measurement, use `metrics.width` to position the
label. For example, subtract half the width from the horizontal center
of the window. Inside the frame, check the draw result and read any
diagnostic before resetting temporary storage.

```jai
ok, error := m.draw_default_text("Score", .{left, 24}, scale = 2, tint = m.RAYWHITE);
```

## Metrics and fallback

At scale 1 every glyph advances 6 pixels, including space. Each line
takes 13 pixels. The first baseline is 11 pixels down from the top.
At scale 2 those values are 12, 26 and 22. Subsequent baselines are one
`line_height` below the previous one. The width is the largest line
advance, including trailing spaces. Empty text measures one line.

The built-in face covers printable ASCII, U+0000 and U+00E9 (é).
Each missing Unicode scalar or malformed UTF-8 byte consumes one
question mark and increments `fallback_count`. A literal question mark
uses the same mask and advance. CR, LF and CRLF each start a new line.
Measure the same string and scale you draw. Use its returned top-left
bounding size for placement.

## Choose a font before drawing

Use `get_font_default()` when the same caller may also accept a `Font`
from `load_font(path)`. Pick the handle before measuring. Use
`measure_text(font, ...)` and `draw_text(font, ...)` with that handle
inside the same code. The external example takes an optional BDF path
and uses one frame loop for both choices. The same drawing calls accept a font
from the [TrueType loader](#truetype-text). [Label example](../../examples/external/label/main.jai)

`get_font_default()` returns a borrowed handle. The handle remains live
across calls to `close_window()` and `open_window()`. A call to
`release_font` with that handle returns false and leaves it usable.
The library owns the CPU glyph data. The renderer makes its glyph
texture when it first needs to draw visible text and retires it when
the window closes. Drawing in a new window prepares a new texture.

A successfully loaded font belongs to the caller until `release_font`
succeeds. Load it once and keep the handle while drawing. After release,
all copies of that handle are stale. Draws already queued in the current
frame remain valid. The zero handle is invalid. A live explicit font
can also survive window recreation. [BDF format and fixture](../../assets/fonts/README.md#supported-font-files)

## Named colors

Use `m.GOLD`, `m.DARKBLUE` and the other 24 constants wherever a
`Color` is accepted. The spelling and four RGBA bytes follow the
pinned raylib palette. `BLANK` has zero alpha. `WHITE` has RGB
(255, 255, 255) and `RAYWHITE` has RGB (245, 245, 245).
[Palette](../../brain/Plans/Parity/Support.md#named-colors)

## Font origin and redistribution

The executable contains the masks and metrics of the bundled X11
misc-fixed 6×13 subset. The packed rows retain the glyphs, dimensions,
advance and offsets from `6x13.bdf`. This font is public domain.
The bundled source includes the upstream notice, archive and source
hashes, and directions to reproduce the subset.
[Font provenance and license](../../assets/fonts/README.md#provenance-and-license)

## TrueType text

Load a TrueType file with `load_truetype_font(path, pixel_size)`. The size is
an integer from 1 to 64 raster pixels per em. At scale 1, each raster pixel
covers one logical window unit or one render target texel. Window drawable
scaling applies separately. Load the same file at another size to rasterize
it at the new size. Use `measure_text(font, text)` and
`draw_text(font, text, position)` at their default scale of 1 to use those
size-specific glyphs. An optional positive integer scale magnifies the
already rasterized glyphs.

```jai
m :: #import "mrknlib";

font, error := m.load_truetype_font(path, 31);
if error return error;
defer m.release_font(font);

metrics, reason := m.measure_text(font, "A é☃");
if reason return reason;
```

Measure before opening the window if needed. Measurement and drawing use
rounded pixel advances without kerning, shaping, or ligatures. Metrics
give the maximum line advance, total line height, first baseline from
the top of the layout, line height, line count and fallback count. Ink
can extend beyond the advance or line box because of glyph bearings.
Drawing positions the layout at its top left and uses its baselines and
glyph bearings to place antialiased coverage. Font-unit ascent, descent
magnitude and any positive line gap round up separately. The gap follows
the descent. An advance rounds to the nearest pixel, with half pixels
rounding up.

Supply a standalone TrueType sfnt file with version 1.0, a `glyf`
table, horizontal outline metrics and a Unicode character map. Use a
file of up to 16 MiB. The selected map can contain up to
8192 mapped Unicode scalars and must include space and question mark.
Glyph masks may be up to 256 pixels on each edge and total up to 32 MiB
per loaded font. Space advances with no visible ink. A missing scalar
uses `?` once. Malformed UTF-8 consumes one fallback per malformed byte,
and CR, LF and CRLF create line breaks under the same rules as
[bitmap text](README.md#measuring-text). Use `load_font(path)` for BDF
and `get_font_default()` for the borrowed built-in font.

Every successful load owns a separate handle and its decoded glyph
data. The source file can be moved after loading. Call `release_font`
when finished. Queued draws keep the atlas textures they use until the
frame finishes. Copies of a released handle fail subsequent measurement,
drawing and release. A failed load returns an invalid handle and a
diagnostic and leaves existing fonts usable.

The Windows x64 path uses Jacket 0.47.0's FreeType bindings and the bundled
static FreeType 2.15.0 library. The loader disables hinting and embedded
bitmap strikes. It renders grayscale coverage at four times the
requested size on each axis and averages 4×4 blocks aligned to
final pixel boundaries. Use the
[project builder](../../verification/scenarios/truetype.md#build-an-external-project)
to link the archive and stage the attribution automatically. When calling
`jaic` directly for an application that uses TrueType, add the compiler's
`native-libs/windows-x64` directory to MSVC's `LIB` search path and ship a
[FreeType attribution](https://freetype.org/license.html) with the application.
The executable uses no FreeType DLL. BDF and built-in font callers can use
the existing direct build setup.

The [TrueType example](../../examples/external/truetype/main.jai) resolves
its bundled font next to the executable through `package_asset_path`.
The [verification scenario](../../verification/scenarios/truetype.md)
checks the font data, same-window recovery and rendered output on both APIs.
