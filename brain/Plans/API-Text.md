# The interface for fonts and text

[Plan for R5, R7 and R8](Release-5-8.md) · [2D interface](API-2D.md#text) · [Font guide](../../modules/mrknlib/fonts.md) · [Feature tracker](Parity/Text.md)

This note lists the calls that R5 adds. The [locked text calls](API-2D.md#text) stay as they are. Names, order of parameters and results
are raylib's. The calls return a reason where something can fail, as everywhere in the module.

## Types

```jai
GlyphInfo :: struct {
    value: s32;
    offset_x, offset_y: s32;
    advance_x: s32;
    image: Image;
}

Font :: struct {
    id: u64;
    base_size: s32;
    glyph_padding: s32;
    texture: Texture2D;
    recs: [] Rectangle;
    glyphs: [] GlyphInfo;
}

FontType :: enum { DEFAULT; BITMAP; SDF; }
```

`Font` keeps its two fields and gains the rest at the end. `font.glyphs.count` takes the place of raylib's `glyphCount`.
`font.recs[i]` is the place of `font.glyphs[i]` in `font.texture`.

## Rules

1. **Who owns what.** A font from a `load_font` call belongs to the library until `unload_font`. Its `recs` and `glyphs` are borrowed. A program may read them and
   must not free them.
2. **A font of your own.** A program can fill a `Font` itself, as raylib's example for SDF fonts does: glyphs from `load_font_data`, `recs` from
   `gen_image_font_atlas`, a texture from `load_texture_from_image`, `id` left at 0. Every call that takes a font takes this one too.
   With that the glyphs, the `recs` and the texture belong to the font. `unload_font` frees all three once, as in raylib. The picture of the atlas stays separate and is freed
   with `unload_image`. Such a font does not survive the window, because its texture does not.
3. **The texture.** All glyphs of a font are in one texture. `set_texture_filter(font.texture, .BILINEAR)` right after `load_font` changes how this font is drawn.
   `font.texture` can be drawn and read like any other texture while a window is open. The built-in font has a texture too.
   Fonts from a `load_font` call still load without a window and stay loaded when it closes. Their handle in `font.texture` stays the same, and the next window fills it again.
   `gen_texture_mipmaps(*font.texture)` with the filter `TRILINEAR` works too, as in raylib's example for font filters.
4. **Which characters.** `load_font(file_name, font_size)` keeps loading every character of the file. raylib loads 95. A list of codepoints chooses, and an empty list
   means every character. Characters that the file does not have are left out, with a line in the log. The order of the list is the order of the glyphs. A second
   mention of a character counts once. Where a raylib program passes only a number, such as 250 characters from 32 on, a Jai program fills the list with 32 to 281.
   The font guide shows how.
5. **A missing character** is drawn as `?`. If the font has no `?`, it is drawn as the first glyph, as in raylib.
6. **Files.** `load_font` takes BDF, TrueType, OpenType with CFF outlines, the text form of AngelCode FNT with its pictures, and a picture with a magenta key and the first
   character at 32. `load_font_from_memory` takes the first three. The limits on size and characters go up far enough for titles and for Chinese or Japanese texts.
   The font guide names them.
7. **SDF glyphs** use raylib's numbers: 4 pixels of padding, 128 on the edge and 64 per pixel of distance. A shader written for raylib's SDF fonts works.
8. **Spacing between lines.** `set_text_line_spacing` replaces the 2 pixels that lie between two lines, for drawing, measuring and text in images. It counts for every font
   until the next call.
9. **Text in images** needs no window and no graphics card. It uses the same places as `draw_text`, also for the lines. raylib's `ImageTextEx` starts a new line one and a half times the
   base size below, which its own `DrawTextEx` does not. mrknlib follows `draw_text`.
10. **Export** writes Jai, as `export_image_as_code` does. raylib writes a C header.

## Fonts and glyphs

```jai
load_font :: (file_name: string, font_size: int, codepoints: [] s32) -> Font, string;
load_font_from_image :: (image: Image, key: Color, first_char: int) -> Font, string;
load_font_from_memory :: (file_type: string, file_data: [] u8, font_size: int, codepoints: [] s32 = .[]) -> Font, string;
load_font_data :: (file_data: [] u8, font_size: int, codepoints: [] s32, type: FontType) -> [] GlyphInfo, string;
gen_image_font_atlas :: (glyphs: [] GlyphInfo, font_size: int, padding: int, pack_method: int) -> Image, [] Rectangle, string;
unload_font_data :: (glyphs: [] GlyphInfo);
export_font_as_code :: (font: Font, file_name: string) -> bool, string;
get_glyph_index :: (font: Font, codepoint: s32) -> s32;
get_glyph_info :: (font: Font, codepoint: s32) -> GlyphInfo;
get_glyph_atlas_rec :: (font: Font, codepoint: s32) -> Rectangle;
```

The atlas belongs to the caller. Free the image with `unload_image`. Free the list of rectangles with `array_free`, unless it went into a font, which then frees it.
`pack_method` is 0 for rows of equal height and 1 for tight packing, as in raylib.

## Drawing and measuring

```jai
draw_text_codepoint :: (font: Font, codepoint: s32, position: Vector2, font_size: float32, tint: Color = WHITE) -> bool, string;
draw_text_codepoints :: (font: Font, codepoints: [] s32, position: Vector2, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string;
measure_text_codepoints :: (font: Font, codepoints: [] s32, font_size: float32, spacing: float32) -> Vector2;
set_text_line_spacing :: (spacing: int);
```

## Text in images

```jai
gen_image_text :: (width: int, height: int, text: string) -> Image, string;
image_text :: (text: string, font_size: int, color: Color) -> Image, string;
image_text :: (font: Font, text: string, font_size: float32, spacing: float32, tint: Color = WHITE) -> Image, string;
image_draw_text :: (dst: *Image, text: string, x: int, y: int, font_size: int, color: Color) -> bool, string;
image_draw_text :: (dst: *Image, font: Font, text: string, position: Vector2, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string;
image_draw_text :: (dst: *Image, font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string;
```

## Characters

```jai
load_codepoints :: (text: string) -> [] s32;
load_utf8 :: (codepoints: [] s32) -> string;
get_codepoint_count :: (text: string) -> s32;
get_codepoint :: (text: string, position: int = 0) -> codepoint: s32, size: s32;
get_codepoint_next :: (text: string, position: int = 0) -> codepoint: s32, size: s32;
get_codepoint_previous :: (text: string, position: int) -> codepoint: s32, size: s32;
codepoint_to_utf8 :: (codepoint: s32) -> string;
```

`position` is a byte in the text and takes the place of raylib's moved pointer. `get_codepoint_previous` reads the character that ends there. The size is the number
of bytes to move. `get_codepoint_previous(text, text.count)` gives the last character. A broken byte gives `?` and size 1, so the count of a damaged text can differ from raylib's.
Where nothing is left to read, the result is 0 and 0: at the end for the first two calls, at position 0 for `get_codepoint_previous`, and at every position outside the text.

The two lists belong to the caller. Free them with `array_free(codepoints)` and `free(text)`. `codepoint_to_utf8` returns a text in temporary storage.

## Strings

```jai
load_text_lines :: (text: string) -> [] string;
text_subtext :: (text: string, position: int, length: int) -> string;
text_remove_spaces :: (text: string) -> string;
get_text_between :: (text: string, begin: string, end: string) -> string;
text_replace :: (text: string, search: string, replacement: string) -> string;
text_replace_alloc :: (text: string, search: string, replacement: string) -> string;
text_replace_between :: (text: string, begin: string, end: string, replacement: string) -> string;
text_replace_between_alloc :: (text: string, begin: string, end: string, replacement: string) -> string;
text_insert :: (text: string, insert: string, position: int) -> string;
text_insert_alloc :: (text: string, insert: string, position: int) -> string;
text_join :: (text_list: [] string, delimiter: string) -> string;
text_split :: (text: string, delimiter: u8) -> [] string;
text_find_index :: (text: string, search: string) -> s32;
text_to_upper :: (text: string) -> string;
text_to_lower :: (text: string) -> string;
text_to_pascal :: (text: string) -> string;
text_to_snake :: (text: string) -> string;
text_to_camel :: (text: string) -> string;
text_to_integer :: (text: string) -> s32;
text_to_float :: (text: string) -> float32;
```

- The results are raylib's, without its limits of 1,024 bytes and 128 pieces.
- Results are in temporary storage. The `_alloc` calls return a text of your own. Free it with `free(text)`.
- The lines of `load_text_lines` and the pieces of `text_split` are parts of the given text and live as long as it does. `load_text_lines` returns a list of your own for
  `array_free`. The list of `text_split` is in temporary storage.
- `text_to_integer` gives the nearest end of `s32` for a larger number.
- Five functions have no call, because Jai does the same: `a == b`, `text.count`, `tprint`, `copy_string` and `append` of a `String_Builder` in place of `TextAppend`. The guide
  shows an example for the last two, also for writing into a buffer of fixed size.
