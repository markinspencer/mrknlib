# Text and fonts

`draw_text` draws with the built-in font, which is raylib's. It needs no font
file.

```jai
#import "mrknlib";

begin_drawing();
clear_background(RAYWHITE);
draw_text("Score 120", 20, 20, 20, DARKBLUE);
draw_fps(20, 50);
end_drawing();
```

To center a text, measure it first. Measuring works without a window.

```jai
left := (get_screen_width() - measure_text("GAME PAUSED", 40)) / 2;
draw_text("GAME PAUSED", left, 200, 40, GRAY);
```

## Calls

| Call | What it does |
| --- | --- |
| `draw_text(text, x, y, font_size, color)` | Draws with the built-in font. `x` and `y` are the top left corner. The space between two characters is a tenth of the size. |
| `draw_text(font, text, position, font_size, spacing, tint)` | Draws with a font of your choice. `spacing` is extra space between two characters in pixels. |
| `draw_text(font, text, position, origin, rotation, font_size, spacing, tint)` | Places the point `origin` of the text at `position` and turns the text around it. `rotation` is in degrees, clockwise. |
| `draw_fps(x, y)` | Draws the frame rate. It is green, orange below 30 and red below 15. |
| `measure_text(text, font_size)` | Width in whole pixels with the built-in font. The number is raylib's. |
| `measure_text(font, text, font_size, spacing)` | Width and height as a `Vector2`. Zero for an empty text or a font that is not loaded. |
| `measure_text_lines(font, text, font_size, spacing)` | `TextMetrics` with width, height, first baseline, line height, number of lines and number of replaced characters, then the error. An empty text has one line. |
| `get_font_default()` | The built-in font for calls that take a font. |
| `load_font(file_name)` | Loads a BDF or TrueType file. TrueType files get size 32. |
| `load_font(file_name, font_size)` | Loads a TrueType file at a size from 1 to 64. A BDF file keeps its own size. |
| `is_font_valid(font)` | True while the font can be used. |
| `unload_font(font)` | Frees a loaded font. |

The drawing calls return whether they worked and a reason. `tint` is `WHITE`
when you leave it out. Draw between `begin_drawing` and `end_drawing`.

## Font size

`font_size` is the height of a line in pixels, from the highest ascent to the
lowest descent. The width of the text grows with it. Every font has a
`base_size`. At that size one pixel of the font covers one pixel of the
window. The built-in font has base size 10, so 10, 20, 30 and 40 look even.
Sizes between them work too. The calls without a font raise a smaller size to
10, because the letters lose parts below it.

The letters of the built-in font have no space at their sides. If you pass it
to a call with `spacing`, use a tenth of the size.

```jai
draw_text(get_font_default(), "Ready", .{20, 80}, 30, 3, MAROON);
```

Each line starts `font_size` plus 2 pixels below the one before. A line break is
LF, CR or both together.

## Characters

The built-in font has the characters U+0020 to U+00FF, which cover English and
most western European languages. A character that a font does not have is
drawn as `?`. So is each broken UTF-8 byte. `TextMetrics.fallback_count` tells
how often that happened. A tab leaves a gap as wide as `?` in every font.

For a text with several lines, `measure_text` returns raylib's width, which is
the widest line without spacing plus the spacing of the line with the most
characters, while `measure_text_lines` returns the width of the widest line as
it is drawn.

## Load and free a font

```jai
font, error := load_font("assets/noto-sans/NotoSans-Regular.ttf", 32);
if error print("%\n", error);
defer unload_font(font);

draw_text(font, "Café", .{20, 20}, xx font.base_size, 0, DARKBLUE);
```

If the file cannot be loaded, `load_font` returns the built-in font and the
reason, and writes the reason to the log. The program can go on drawing.
`unload_font` returns `false` for the built-in font, which belongs to the
library, and for a font that is already unloaded.

A font belongs to you until you unload it. It stays loaded when the window
closes, and you can draw it in the next window. Text that is already drawn in
the current frame still appears after `unload_font`. All copies of the font
stop working.

A program that calls `load_font` links the static FreeType library. Add
Jacket's `native-libs/windows-x64` folder to `LIB`, also for BDF files. The
[project builder](../../verification/scenarios/truetype.md#build-an-external-project)
does it for you. A program that only uses the built-in font does not need it.

## TrueType text

Load the file at the size you draw most. Other sizes scale the same glyphs up
or down. The size means the same as in raylib. The font's ascent plus descent
fill `font_size` pixels, and each character advances by whole pixels at the
base size. There is no kerning.

The file must be a single TrueType font with a `glyf` table, a horizontal
header and a Unicode character map that includes space and `?`. It can have
up to 16 MiB, 8192 characters and glyphs up to 256 pixels on each side. All
glyphs together can take 32 MiB, one byte for each pixel. Entries of the map above
U+10FFFF, the last Unicode character, are ignored.
OpenType fonts with CFF outlines are not supported yet. Neither are sizes
above 64. Both return an error.

Ship the [FreeType notice](https://freetype.org/license.html) and the license
of the font with your program. The project builder adds the FreeType notice.

## BDF text

[Supported font files](../../assets/fonts/README.md#supported-font-files)
lists what a BDF file must contain. It can have up to 4 MiB. Its base size is
its ascent plus descent.

## Origin of the built-in font

The built-in font is the default font of [raylib](https://www.raylib.com) 6.2 by
Ramon Santamaria, from `LoadFontDefault` in `src/rtext.c`. The data in
[default_font](default_font/module.jai) was converted. raylib stores one
picture with all characters, mrknlib stores the rows of each character. The
shapes and widths are the same. The
[zlib license of raylib](default_font/raylib-LICENSE.txt) lies beside it. Keep
that file when you pass on the source. A finished program does not need it.

The [label](../../examples/external/label/main.jai) and
[TrueType](../../examples/external/truetype/main.jai) examples are complete
programs. The [TrueType scenario](../../verification/scenarios/truetype.md)
checks sizes and pictures on both renderers.
