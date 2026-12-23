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
and uses one frame loop for both choices. [Label example](../../examples/external/label/main.jai)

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
