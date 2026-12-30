# Text and fonts

`draw_text` draws with the built-in font, which is raylib's. It needs no font
file. In your [first program](README.md#your-first-program), put these lines in place of
the ones from `begin_drawing` to `end_drawing`.

```jai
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
| `draw_text(text, x, y, font_size, color)` | Draws with the built-in font. `x` and `y` are the top left corner. The space between two characters is a tenth of the size without the fraction, so 1 pixel at size 15. |
| `draw_text(font, text, position, font_size, spacing, tint)` | Draws with a font of your choice. `spacing` is extra space between two characters in pixels. |
| `draw_text(font, text, position, origin, rotation, font_size, spacing, tint)` | Places the point `origin` of the text at `position` and turns the text around it. `rotation` is in degrees, clockwise. |
| `draw_text_codepoint(font, codepoint, position, font_size, tint)` | Draws [one character](#single-characters). |
| `draw_text_codepoints(font, codepoints, position, font_size, spacing, tint)` | Draws [a list of characters](#single-characters) like a text. |
| `set_text_line_spacing(spacing)` | Changes [the space between two lines](#space-between-lines). |
| `draw_fps(x, y)` | Draws the frame rate. It is green, orange below 30 and red below 15. |
| `measure_text(text, font_size)` | Width in whole pixels with the built-in font. The number is raylib's. |
| `measure_text(font, text, font_size, spacing)` | Width and height as a `Vector2`. Zero for an empty text or a font that is not loaded. |
| `measure_text_codepoints(font, codepoints, font_size, spacing)` | The same for a list of characters. |
| `measure_text_lines(font, text, font_size, spacing)` | `TextMetrics` with width, height, first baseline, line height, number of lines and number of replaced characters, then the error. An empty text has one line. |
| `get_font_default()` | The built-in font for calls that take a font. |
| `load_font(file_name)` | Loads a [font file](#font-files). TrueType and OpenType files get size 32. |
| `load_font(file_name, font_size)` | Loads a TrueType or OpenType file at a size from 1 to 1024. The other files keep their own size. |
| `load_font(file_name, font_size, codepoints)` | Loads only [the characters you choose](#choose-the-characters). |
| `load_font_from_memory(file_type, file_data, font_size, codepoints)` | The same for a TrueType, OpenType or BDF file that is already in memory. |
| `load_font_from_image(image, key, first_char)` | Makes a font from [a picture](#fonts-from-a-picture) with a key color. |
| `is_font_valid(font)` | True while the font can be used. |
| `unload_font(font)` | Frees a loaded font. |
| `get_glyph_index(font, codepoint)` | The number of a character in `font.glyphs` and `font.recs`. |
| `get_glyph_info(font, codepoint)` | Offsets, advance and picture of a character. |
| `get_glyph_atlas_rec(font, codepoint)` | The place of a character in `font.texture`. |
| `load_font_data(file_data, font_size, codepoints, type)` | Draws the glyphs of a TrueType or OpenType file for [a font of your own](#fill-a-font-yourself). |
| `gen_image_font_atlas(glyphs, font_size, padding, pack_method)` | Puts these glyphs into one picture. |
| `unload_font_data(glyphs)` | Frees glyphs from `load_font_data`. |
| `export_font_as_code(font, file_name)` | Writes a font [as Jai source](#export-a-font-as-source). |

The drawing calls return whether they worked and a reason. `tint` is `WHITE`
when you leave it out. Draw between `begin_drawing` and `end_drawing`. To write
into an `Image` instead, use [`image_draw_text`](image-painting.md#write-text).

## Font size

`font_size` is the height of a line in pixels, from the highest ascent to the
lowest descent. The width of the text grows with it. Every font has a
`base_size`. At that size one pixel of the font covers one pixel of the
window. The built-in font has base size 10, so 10, 20, 30 and 40 look even.
Sizes between them work too. The calls without a font raise a smaller size to
10, because the letters lose parts below it.

At other sizes than whole multiples of the base size, the strokes of a letter can
differ by one pixel in width. Use the base size or a whole multiple of it when that
matters. With a camera, the size after its `zoom` counts: size 25 with a zoom of 1.2
is a whole multiple of 10. At these sizes each letter starts at a whole pixel, unless
the text has a [filter](#smooth-text) or is tilted. So text at `.{100.5, 40}` or in a
moving camera keeps all its strokes. In raylib a letter can lose a row or a column there.

The letters of the built-in font have no space at their sides. If you pass it
to a call with `spacing`, use a tenth of the size.

```jai
draw_text(get_font_default(), "Ready", .{20, 80}, 30, 3, MAROON);
```

## Space between lines

A line break is LF, CR or both together. Each line starts `font_size` plus 2 pixels
below the one before. `set_text_line_spacing` puts another number in place of the 2.

```jai
set_text_line_spacing(12);
draw_text("First line\nSecond line", 20, 20, 20, DARKBLUE);
set_text_line_spacing(2);
```

The number counts for every font and for all calls that follow, until you set another
one. Measuring and [text in images](image-painting.md#write-text) use it too. With 0
the lines touch, and a negative number moves them into each other.

## Break a text into lines

No call breaks a long text by itself, as in raylib. Measure the words and put a line
break where the next one no longer fits.

```jai
#import "Basic";
#import "mrknlib";

wrap_text :: (font: Font, text: string, font_size: float32, spacing: float32, width: float32) -> string {
    lines: [..] string;
    lines.allocator = temp;
    line := "";
    for word: text_split(text, #char " ") {
        longer := ifx line then tprint("% %", line, word) else word;
        if line && measure_text(font, longer, font_size, spacing).x > width {
            array_add(*lines, line);
            line = word;
        } else {
            line = longer;
        }
    }
    array_add(*lines, line);
    return text_join(lines, "\n");
}

main :: () {
    init_window(800, 450, "Lines");
    defer close_window();
    set_target_fps(60);

    STORY :: "The keeper climbs the stairs every evening and lights the lamp for the ships that pass in the dark.";
    while !window_should_close() {
        begin_drawing();
        clear_background(RAYWHITE);
        draw_rectangle_lines(20, 20, 300, 200, GRAY);
        draw_text(get_font_default(), wrap_text(get_font_default(), STORY, 20, 2, 280), .{30, 30}, 20, 2, DARKBLUE);
        end_drawing();
        reset_temporary_storage();
    }
}
```

A word that is wider than `width` gets a line of its own and sticks out. The result is in
temporary storage. Use `copy_string` to keep it if the text stays the same.

## Single characters

`load_codepoints` turns a text into [a list of characters](strings.md#characters).
`draw_text_codepoints` draws such a list, or a part of it, exactly as `draw_text`
draws the text. This shows ten letters more every second:

```jai
story := load_codepoints("Once upon a time\nthere was a small game.");
defer array_free(story);
```

```jai
shown := min(cast(s64) (get_time() * 10), story.count);
draw_text_codepoints(font, array_view(story, 0, shown), .{20, 20}, 32, 1, DARKBLUE);
```

`draw_text_codepoint` draws one character. `position` is the top left corner of its
line, as for a text with one letter.

```jai
draw_text_codepoint(font, #char "A", .{20, 200}, 64, MAROON);
```

This call knows no spaces and lines. It draws the glyph of a line break or a tab, or
`?` if the font has none, as in raylib. Most fonts have none.

## Characters

The built-in font has the characters U+0020 to U+00FF, which cover English and
most western European languages. A character that a font does not have is
drawn as `?`, or as the first glyph if the font has no `?`. So is each broken
UTF-8 byte. `TextMetrics.fallback_count` tells how often that happened. A space
and a tab in a text only leave a gap, as wide as their glyph or as `?` if the font has none.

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

## Font files

`load_font` tells the kind of a file by its contents, and FNT files and pictures
also by the end of their name.

| Kind | What it can contain |
| --- | --- |
| TrueType, `.ttf` | A single font with a `glyf` table, a horizontal header and a Unicode character map |
| OpenType, `.otf` | The same with CFF outlines |
| BDF, `.bdf` | [Rows of pixels](#bdf-text) |
| FNT, `.fnt` | The text form of AngelCode's format with 1 to 8 pictures. The pictures lie in the folder of the file. |
| A picture, such as `.png` | Characters from space on, separated by [magenta](#fonts-from-a-picture) |

Each picture of an FNT file must have the size that the file names as `scaleW` and
`scaleH`. If you resize or crop a picture, export the font again. raylib does not
look at these numbers when there is only one picture, and may then cut out the wrong
places.

A collection of fonts, `.ttc`, and the binary form of FNT files give an error.

| Limit | TrueType and OpenType | BDF | FNT |
| --- | --- | --- | --- |
| File | 64 MiB | 32 MiB | 16 MiB |
| Characters | 65,536 | 65,536 | 65,536 |
| Size | 1 to 1024 pixels | Up to 64 pixels | Line height of the file |
| Texture | 16,384 pixels on each side | The same | The same for all pages together |

The glyphs of a font can have 134,217,728 pixels in all. One glyph of a TrueType or
OpenType font can be 16 times as wide or high as the font size, but at least 256 and at
most 4096 pixels.

A font needs time and memory for all its characters. Measured on one PC with a
GeForce RTX 2060:

| Font | Characters | Size | Loading | Texture |
| --- | --- | --- | --- | --- |
| Noto Sans | 2965 | 32 | 46 ms | 2.3 MB |
| Noto Sans, only 32 to 126 | 95 | 200 | 12 ms | 1.6 MB |
| Noto Sans TC with Chinese | 20,745 | 32 | 2.2 s | 23 MB |

## Choose the characters

Without a list `load_font` loads every character of the file. raylib loads 95.
A list of codepoints loads only those. That saves time for a large font.

```jai
title := load_font("assets/title.ttf", 200, .[#char "P", #char "L", #char "A", #char "Y"]);
```

raylib programs often pass no list but a number, for example 250. That means the
250 characters from 32 on. In Jai you fill a list.

```jai
codepoints: [250] s32;
for * codepoints it.* = xx (32 + it_index);
font := load_font("assets/title.ttf", 32, codepoints);
```

- The order of the list is the order of `font.glyphs`.
- A character that you name twice counts once.
- A character that the file does not have is left out. The log tells how many.
- If the file has none of them, you get an error.
- Keep `?` in the list. Missing characters are drawn with it.

## Glyphs and texture

| Field of `Font` | Meaning |
| --- | --- |
| `base_size` | Height of a line in pixels of the font |
| `glyph_padding` | Free pixels around each glyph in the texture |
| `texture` | One picture with all glyphs |
| `recs[i]` | The place of glyph `i` in the texture |
| `glyphs[i]` | Its character `value`, `offset_x`, `offset_y`, `advance_x` and `image` |

`font.glyphs.count` is raylib's `glyphCount`. The glyphs, places and pictures of
a loaded font belong to the library. Read them, but do not change or free them.
They are valid until `unload_font`.

The library knows a loaded font by its `id` and uses the values from loading. If you
change `base_size` in your copy, the text stays as it was, while raylib would draw and
measure it with the new value. Change `font_size` when you draw, load the file in another
size, or [fill a font yourself](#fill-a-font-yourself).

You can draw and read the texture like any other while a window is open.

```jai
draw_texture(font.texture, 0, 0, WHITE);
image := load_image_from_texture(font.texture);
```

The handle in `font.texture` stays the same from loading to `unload_font`. The
library fills the texture when it is needed the first time, and again in the next
window. `unload_texture` and `update_texture` refuse it.

A font from TrueType, OpenType, BDF or a gray FNT picture takes one byte for each
pixel. `load_image_from_texture` gives white pixels with the alpha of the glyph.

## Smooth text

Text looks sharp at the base size and shows square pixels when it is larger. A
filter makes it smooth. You can set it right after `load_font` in an open window.

```jai
font := load_font("assets/title.ttf", 48);
set_texture_filter(font.texture, .BILINEAR);
```

For text that is much smaller than the base size, make smaller levels first.

```jai
gen_texture_mipmaps(*font.texture);
set_texture_filter(font.texture, .TRILINEAR);
```

`set_texture_wrap` works too. The filter, the wrap mode and the smaller levels
stay with the font, also in the next window. The built-in font can have a filter
as well: `set_texture_filter(get_font_default().texture, .BILINEAR)`.

With the filter `.POINT` a glyph is drawn without the free pixels around it. With
every other filter these pixels are drawn along, as raylib always does. A
[shader](shaders.md) that paints outside the letters, for example an outline,
needs them. Set `.BILINEAR` for it.

Between the letters the texture is white with alpha 0. With your own shader and a
blend mode that ignores alpha, such as `.MULTIPLIED` or `.ADD_COLORS`, the boxes
around the letters show, as in raylib. Let the shader return `vec4(0.0)` where the
alpha is 0.

## Fill a font yourself

A program can fill a `Font` itself. Every call that takes a font takes this one
too. `id` stays 0. This is how you use SDF glyphs. They stay sharp at every size.

```jai
bytes := load_file_data("assets/title.ttf");
font: Font;
font.base_size = 32;
font.glyphs = load_font_data(bytes, 32, .[], .SDF);
atlas: Image;
atlas, font.recs = gen_image_font_atlas(font.glyphs, 32, 0, 1);
font.texture = load_texture_from_image(atlas);
unload_image(atlas);
array_free(bytes);
set_texture_filter(font.texture, .BILINEAR);
shader := load_shader("", "assets/sdf.fs");
```

```jai
begin_shader_mode(shader);
draw_text(font, "Sharp at every size", .{20, 20}, 120, 0, BLACK);
end_shader_mode();
```

raylib's shader `sdf.fs` works unchanged.

| `FontType` | Glyphs |
| --- | --- |
| `.DEFAULT` | Smooth edges, as in `load_font` |
| `.BITMAP` | Each pixel is on or off. It is on from 80 of 255. |
| `.SDF` | Each pixel holds its distance from the edge. 128 is the edge, and one pixel of distance is 64. There are 4 pixels of space on each side. |

`gen_image_font_atlas` takes 0 for rows and 1 for tight packing as `pack_method`.
`padding` is the space around each glyph. Set `font.glyph_padding` to the same number,
so that a smooth filter does not cut the edges of the letters. The places and the size
of the picture can differ from raylib's: a row leaves room for its tallest glyph, so
that no glyph covers another one, and `load_font` leaves out unused rows. Take both
from the results instead of writing them into your program.

The glyphs, the places and the texture now belong to the font.

- `unload_font` frees all three. Free the picture of the atlas yourself.
- Give each font its own glyphs and places, because `unload_font` frees them. Two
  fonts may share a texture. Unload both at the same time, because the first
  `unload_font` takes the texture away from the other font too.
- Unload the font with the same `context.allocator` that made its glyphs and places.
- Free the places with `array_free` only if they do not go into a font.
- Free the glyphs with `unload_font_data` only if they do not go into a font.
- A second `unload_font`, also with a copy, gives `false` and does no harm, also
  after the window is closed. A copy can no longer be drawn or measured.
- The font does not outlive the window, because its texture does not. You can no
  longer draw or measure it, but `unload_font` still frees its memory.
- A font without a texture can be measured too. The library cannot recognize a
  second `unload_font` there, so do not keep a copy of such a font.

## Fonts from a picture

The picture shows the characters in rows, from the character `first_char` on.
The key color surrounds every character. The border at the left is as wide as
the gaps between the characters, and the border at the top is as high as the
gaps between the rows. All characters are equally high. The width of the key
color in the top row of a character decides where it ends.

```jai
image := load_image("assets/letters.png");
font := load_font_from_image(image, MAGENTA, 32);
unload_image(image);
```

`load_font("assets/letters.png")` does the same with the key `MAGENTA` and the
first character 32. The colors of the picture stay. Draw the text with `WHITE` to
see them unchanged.

## Export a font as source

`export_font_as_code(font, "title.jai")` writes a Jai file with the glyphs and the
compressed picture. A program that loads this file needs no font file and no
FreeType.

```jai
#load "title.jai";

font, error := load_title_font();
```

The call opens a texture, so it needs a window. The result is
[a font of your own](#fill-a-font-yourself). Free it with `unload_font`. Check
the license of the font before you pass the file on. raylib writes a C header
instead.

## TrueType and OpenType text

Load the file at the size you draw most. Other sizes scale the same glyphs up
or down. The size means the same as in raylib. The font's ascent plus descent
fill `font_size` pixels, and each character advances by whole pixels at the
base size. There is no kerning, as in raylib.

Up to size 64 a glyph is drawn four times as large and then shrunk. Entries of the
character map above U+10FFFF, the last Unicode character, are ignored.

Ship the [FreeType notice](https://freetype.org/license.html) and the license
of the font with your program. The project builder adds the FreeType notice.

## BDF text

[Supported font files](../../assets/fonts/README.md#supported-font-files)
lists what a BDF file must contain. It can have up to 32 MiB. Its base size is
its ascent plus descent. raylib takes the number after `SIZE` instead.

## Origin of the built-in font

The built-in font is the default font of [raylib](https://www.raylib.com) 6.2 by
Ramon Santamaria, from `LoadFontDefault` in `src/rtext.c`. The data in
[builtin_masks.jai](font_files/builtin_masks.jai) was converted. raylib stores one
picture with all characters, mrknlib stores the rows of each character. The
shapes, widths and places in the texture are the same. The
[zlib license of raylib](font_files/raylib-LICENSE.txt) lies beside it. Keep
that file when you pass on the source. A finished program does not need it.

The [label](../../examples/external/label/main.jai) and
[TrueType](../../examples/external/truetype/main.jai) examples are complete
programs. The [TrueType scenario](../../verification/scenarios/truetype.md) and the
[font scenario](../../verification/scenarios/fonts.md) check sizes and pictures on
both renderers.
