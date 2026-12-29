# Verify fonts on Windows

Follow the [Windows build tools](../../README.md#set-up-window-and-graphics-tools). The
[fixture](../fixtures/fonts.jai) makes its FNT file and its pictures itself and uses the
bundled Noto Sans. It opens four small windows, one after the other. Run it from the project
root in PowerShell on both renderers.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    & tools/build-project.ps1 -Source verification/fixtures/fonts.jai -Backend $backend -OutputDirectory "build/fonts-$backend"
    & "./build/fonts-$backend/fonts.exe"
    if ($LASTEXITCODE) { throw "Font check failed for $backend" }
}
```

Set the renderer diagnostics from the [renderer checks](renderers.md) first. Expect
`PASS fonts` twice, no message from the diagnostics and two warnings about wanted
characters. A mismatch prints `FAIL` and exits with code `1`.

| What the fixture does | Expected |
| --- | --- |
| Loads B, a snowman, A and B again from Noto Sans | Two glyphs, B and then A. The snowman shows B, because the font has no `?`. |
| Loads only a snowman | An error and the built-in font |
| Draws the letter l as an SDF glyph of size 32 | The outline has straight edges at 85 and 173 of 1362 units. Each pixel is 128 plus 64 for each pixel of distance to the nearer edge. |
| Draws all glyphs as `.BITMAP` | 255 where the smooth glyph has 80 or more, otherwise 0 |
| Packs all glyphs with a padding of 0, 1 and 4, both ways | Every glyph is complete at its place, and the padding around it is empty |
| Packs 64 squares of 8x8 pixels for a font of size 32, both ways | In rows, every square starts on a multiple of 32 and the rows need more than 32 pixels of height. Packed tightly, all squares fit into less than 32 pixels. |
| Loads an FNT file with two pictures | The values from the file. B comes from the second picture. |
| Makes a font from a picture | The places and colors that the fixture painted. The key color never shows. |
| Draws the fonts with `.POINT` and `.BILINEAR` | The painted colors, and the mean of blue and white in the middle of C |
| Shrinks a checkerboard to a quarter with smaller levels and `.TRILINEAR` | Gray, 128 |
| Fills a font itself | The same picture as with `load_font`. `unload_font` frees everything, and a second call fails. |
| Unloads own fonts before their window closes, after that, and in the next window | Each font frees its pictures, glyphs and places once. A second call with a copy gives an error and frees nothing, also while a newer font lives. |
| Unloads an own font without a texture, and then others until one gets its memory | Each can be measured and frees its glyphs and places |
| Fills and unloads 200 fonts with glyphs that the program allocates itself, with and without a texture | Every call succeeds, also when a font gets the memory of an unloaded one. Nothing is left. |
| Reads the texture of the built-in font | The glyphs lie where `get_glyph_atlas_rec` says. `unload_texture` refuses it. |
| Closes the window and opens the next one | The same pictures with the same handles, filters included |

The files [exported.jai](../fixtures/fonts/exported.jai) and
[exported_bdf.jai](../fixtures/fonts/exported_bdf.jai) export a picture font and a BDF font
while the fixture is built, and the fixture compiles the results. The compiled fonts must have
the same glyphs, places and pictures, and `unload_font` must free them completely. The BDF font
gives the A the offsets 0 and 1 and the advance 6, and the g the offsets -1 and 2 and the
advance 4.

## Confirm that a fault shows

In a disposable copy, change one line at a time, build and run again. Expect a `FAIL` line
that names the fault. Restore the line afterwards.

- `BITMAP_THRESHOLD :: 80` to `81` in `font_files/outlines.jai`
- `spread: s32 = SDF_SPREAD` to `3` in the same file
- Remove `rec.y += xx (page * pages.height);` in `font_files/fnt.jai`
- Remove the call of `set_texture_sampling` in `font_texture.jai`
- `pack_method == ROWS` to `true`, and then to `false`, in `font_atlas.jai`
- `it.offset_x, it.offset_y, it.advance_x` to `0, 0, 0` in `font_code.jai`
- `return false;` as the first line of `is_unloaded` in `own_fonts.jai`. Here the program may also
  stop in the allocator.

## Compare with raylib

[Default font](default-font.md#compare-text-with-raylib) compares sizes and pictures with
raylib. Measured once with raylib 6.2 and its example fonts at whole multiples of the font
size, FNT fonts and pictures gave the same pixels as raylib with `.POINT`, and differed by
at most 2 of 255 with `.BILINEAR`. For TrueType files all advances are the same. FreeType
draws the edges a little differently than raylib's stb_truetype, so a glyph can be one pixel
wider or narrower.
