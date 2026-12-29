# Verify single characters and text in images on Windows

Follow the [Windows build tools](../../README.md#set-up-window-and-graphics-tools) and set
the renderer diagnostics from the [renderer checks](renderers.md). Run both programs from the
project root in PowerShell. They need a desktop with one drawable pixel per logical unit.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    foreach ($name in 'image_text', 'characters_raylib') {
        & tools/build-project.ps1 -Source "verification/fixtures/$name.jai" -Backend $backend -OutputDirectory "build/$name-$backend"
        & "./build/$name-$backend/$name.exe"
        if ($LASTEXITCODE) { throw "$name failed for $backend" }
    }
}
```

Expect `PASS text in images` and `PASS characters like raylib` for each renderer and no message
from the diagnostics. A mismatch prints `FAIL` and exits with code `1`.

The [guide](../../modules/mrknlib/image-painting.md#write-text) defines the calls for images, and
the [font guide](../../modules/mrknlib/fonts.md#single-characters) those for the window.
Both programs remove their files from `TEMP`.

## What must hold

`image_text` starts without a window and compares images with pictures that are written out
in the fixture.

| Check | Expected |
| --- | --- |
| Two lines, lines that overlap, a quarter turn, twice the size around a point, letters beyond the edges | Exactly the written pixels |
| A letter of 2.33x3.5 pixels | An image of 2x4 pixels |
| Three lines of 10 pixels with -5, 0, 7 and 2 pixels between them | 20, 30, 44 and 34 pixels high in all three measuring calls |
| Half transparent ink on a transparent image, twice in the same place, and on a gray image | Opacity 128, then 192, and gray 128 |
| A font without a texture and with a gray picture | The tint with the gray as opacity |
| A glyph without a picture | `image_text` gives an error and no image |
| A size of 0, numbers that are not finite, an empty font or image, a text without letters, an image that is too large | An error. The image keeps its pixels. |
| Allocations before and after all of this | The same number |

Then it opens a window with the built-in font, Noto Sans, a BDF font, an FNT font, a picture
font and a font that the program fills itself.

| Check | Expected |
| --- | --- |
| The same text in the window and in an image, at 1, 2 and 3 times the base size and turned by 90, 180 and 270 degrees | No pixel differs by more than 1 of 255 |
| Turned by 30, -47 and 200 degrees | At most 10 of 172,800 pixels differ |
| A list of characters and the same text as a string | The same picture |
| One character and a text with this character | The same picture. A line break and a tab give `?`. |
| Drawing outside a frame, with the size 0 or with an empty font | An error that names the call |

A graphics card rounds the corners of a turned letter to 1/256 of a pixel, and an image does
not. A pixel whose center lies closer than that to an edge can therefore differ.

`characters_raylib` runs raylib 6.2 in the same process. Both libraries read Noto Sans from the
same FNT file, so they have the same letters. Only raylib's window is hidden.

| Check | Expected |
| --- | --- |
| Width and height of 12 texts in 6 sizes, with 4 spacings and 5 line spacings, for two fonts | `Measures: 5760 equal` |
| Single characters, lists, line spacings of 2, -9 and 20 and turned text in the window | No pixel differs by more than 1 |
| `image_text` in the base size, where both libraries use the same places | No pixel differs by more than 1 |
| Text painted into six pixel formats, on three colors, with two tints | At most 3 of 255, or one step of color plus one of opacity in the formats with 16 bits |
| Turned text in an image and the same text in raylib's window | At most 10 of 307,200 pixels differ. Observed 1 and 4. |
| `gen_image_text` | The same bytes |

`ImageDrawTextPro` is empty in raylib 6.2, so raylib's window is the reference for turned text.

## Look at the pictures

Pass an existing folder to `characters_raylib`. It then writes each picture twice, with the
endings `-ours.png` and `-raylib.png`. Compare `characters-1-2`, `turned-1` and
`turned-image-1` from both renderers. A mismatch in `image_text` writes
`build/image-text-window.png` and `build/image-text-image.png`.

## Confirm that a fault shows

Work in a disposable copy and undo each change before the next one.

| Change | Expected |
| --- | --- |
| `set_text_line_spacing` keeps 2 | Both programs fail |
| `place_glyph` leaves out `glyph.offset_x` or `glyph.offset_y` | `characters_raylib` fails with `image-1-1-0` or `image-1-0-0` |
| `next_character` returns CR as a character | `image_text` fails with `lines that overlap` |
| `draw_text_codepoint` uses `place_character` | Both programs fail |
| `paint_glyph` paints gray pictures as they are | `image_text` fails with `a gray glyph of an own font` |
| `paint_glyph` keeps its white copy | `image_text` fails with the number of allocations |
| `image_draw_text` turns by `-rotation` or drops `origin` | Both programs fail |
| `whole_pixels` cuts the fraction | `image_text` fails with `a letter of 2.33x3.5 pixels` |
