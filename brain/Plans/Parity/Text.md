# Fonts and text

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#text) · [Text and fonts](../../../modules/mrknlib/fonts.md) · [Bitmap font format](../../../assets/fonts/README.md)

[What the columns mean](../Parity.md#coverage-rules). Fonts, drawing, measuring, characters and strings work today. Glyph data and more font files come with R5.

## Font files, glyph data, and atlases

Guide: [load a font](../../../modules/mrknlib/fonts.md#load-and-free-a-font)

Check the built-in font with no font files beside the program. A label must still appear on both renderers. The [TrueType fixture](../../../verification/scenarios/truetype.md) checks both raster sizes and continued default and BDF drawing after rejected TrueType inputs.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GetFontDefault` | `get_font_default()` | Both | R2 | raylib's built-in font. Its glyphs and texture come with R5. |
| `LoadFont` | `load_font(file_name)` | Both | R5 | BDF and TrueType files. TrueType gets size 32. FNT files and images come with R5. |
| `LoadFontEx` | `load_font(file_name, font_size)` | Both | R5 | Size 1 to 64 for TrueType. A choice of characters comes with R5. |
| `LoadFontFromImage` | | Later | R5 | Extract glyphs from an image using a key color and the first character value. |
| `LoadFontFromMemory` | | Later | R5 | Read font bytes with a format hint, requested size, and codepoint selection. |
| `IsFontValid` | `is_font_valid(font)` | Both | R5 | |
| `LoadFontData` | | Later | R5 | Return glyph data and count for selected codepoints, size, and rasterization mode. |
| `GenImageFontAtlas` | | Later | R5 | Return a packed glyph image and rectangles with selectable padding and packing method. |
| `UnloadFontData` | | Later | R5 | Release a separately loaded array of glyphs. |
| `UnloadFont` | `unload_font(font)` | Both | R5 | |
| `ExportFontAsCode` | | Later | R5 | Write the font to a C header and report write failures. |

## Drawing and placement

Guide: [text and fonts](../../../modules/mrknlib/fonts.md)

Check the [text fixture](../../../verification/scenarios/text.md) on both renderers. At scale 1, the accent in `Café` must color pixel `(69, 42)` with RGB `(24, 210, 180)`. Drawing the same codepoints must match.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `DrawFPS` | `draw_fps(x, y)` | Both | R5 | |
| `DrawText` | `draw_text(text, x, y, font_size, color)` | Both | R5 | |
| `DrawTextEx` | `draw_text(font, text, position, font_size, spacing, tint = WHITE)` | Both | R5 | |
| `DrawTextPro` | `draw_text(font, text, position, origin, rotation, font_size, spacing, tint = WHITE)` | Both | R5 | |
| `DrawTextCodepoint` | | Later | R5 | Until then `draw_text` takes the character as a UTF-8 text. |
| `DrawTextCodepoints` | | Later | R5 | Until then `draw_text` takes them as a UTF-8 text. |

## Measurement and glyph lookup

Guide: [text and fonts](../../../modules/mrknlib/fonts.md#calls)

Check the [measurement fixture](../../../verification/scenarios/measure.md) with the bundled 6 by 13 font. At scale 2, `Café ?\nA B` must measure 72 by 54 pixels. A missing glyph must resolve to the same atlas rectangle as `?`. [TrueType metrics](../../../verification/scenarios/truetype.md#check-metrics-failure-recovery-and-frames) verify integer advances, bearings and baseline placement at 18 and 31 px/em. Shaping, kerning, glyph lookup and public ink bounds remain R5 work.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `SetTextLineSpacing` | | Later | R5 | Allow a vertical gap between lines independent of the font's native metrics. |
| `MeasureText` | `measure_text(text, font_size)` | Both | R5 | |
| `MeasureTextEx` | `measure_text(font, text, font_size, spacing)` | Both | R5 | |
| `MeasureTextCodepoints` | | Later | R5 | Until then `measure_text` takes them as a UTF-8 text. |
| `GetGlyphIndex` | | Later | R5 | Return the font's index for a codepoint, with `?` as the fallback. |
| `GetGlyphInfo` | | Later | R5 | Expose the selected glyph's advance, offsets, and image, including fallback. |
| `GetGlyphAtlasRec` | | Later | R5 | Locate the selected glyph or its fallback in the atlas. |

## UTF-8 and codepoints

Guide: [characters](../../../modules/mrknlib/strings.md#characters)

Check `Aé🙂` in both directions. It has three codepoints in seven bytes. A forward scan must consume 1, 2, and 4 bytes. A backward scan must consume 4, 2, and 1.

The [string fixture](../../../verification/scenarios/strings.md#check-utf-8) checks this text, the first and last number of each length and damaged texts.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadUTF8` | `load_utf8(codepoints)` | Both | R5 | Free the text with `free`. Numbers that are no character are left out. |
| `UnloadUTF8` | `free(text)` | Jai | R5 | From `Basic`. |
| `LoadCodepoints` | `load_codepoints(text)` | Both | R5 | Free the list with `array_free`. |
| `UnloadCodepoints` | `array_free(codepoints)` | Jai | R5 | From `Basic`. |
| `GetCodepointCount` | `get_codepoint_count(text)` | Both | R5 | Each broken byte counts as one. |
| `GetCodepoint` | `get_codepoint(text, position = 0)` | Both | R5 | Returns `codepoint, size`. A broken byte gives `?` and size 1. |
| `GetCodepointNext` | `get_codepoint_next(text, position = 0)` | Both | R5 | The same as `get_codepoint`. |
| `GetCodepointPrevious` | `get_codepoint_previous(text, position)` | Both | R5 | The character that ends before `position`. Returns `codepoint, size`. |
| `CodepointToUTF8` | `codepoint_to_utf8(codepoint)` | Both | R5 | Empty for a number that is no character. |

## Lines and byte strings

Guide: [cut, join and replace](../../../modules/mrknlib/strings.md#cut-join-and-replace)

Check `éx` encoded as UTF-8. Its length is 3 bytes and `x` starts at byte 2. A search for `z` must return `-1`.

A Jai string carries its length and has no zero byte at its end. Results are in temporary storage unless the row says that you free them.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadTextLines` | `load_text_lines(text)` | Both | R5 | The lines are parts of the text. Free the list with `array_free`. |
| `UnloadTextLines` | `array_free(lines)` | Jai | R5 | From `Basic`. |
| `TextCopy` | `copy_string(text)` | Jai | R5 | From `Basic`. Free it with `free`. The [guide](../../../modules/mrknlib/strings.md#what-jai-already-has) shows it. |
| `TextIsEqual` | `a == b` | Jai | R5 | Compares the contents. |
| `TextLength` | `text.count` | Jai | R5 | In bytes, as in raylib. |
| `TextFormat` | `tprint(format, ..args)` | Jai | R5 | From `Basic`. The format uses `%` for every value. The text lives in temporary storage. |
| `TextSubtext` | `text_subtext(text, position, length)` | Both | R5 | |
| `TextRemoveSpaces` | `text_remove_spaces(text)` | Both | R5 | |
| `GetTextBetween` | `get_text_between(text, begin, end)` | Both | R5 | Empty when a marker is missing. |
| `TextReplace` | `text_replace(text, search, replacement)` | Both | R5 | Empty when `search` is empty. |
| `TextReplaceAlloc` | `text_replace_alloc(text, search, replacement)` | Both | R5 | Free the text with `free`. |
| `TextReplaceBetween` | `text_replace_between(text, begin, end, replacement)` | Both | R5 | Empty when a marker is missing. |
| `TextReplaceBetweenAlloc` | `text_replace_between_alloc(text, begin, end, replacement)` | Both | R5 | Free the text with `free`. |
| `TextInsert` | `text_insert(text, insert, position)` | Both | R5 | Empty for a negative position. |
| `TextInsertAlloc` | `text_insert_alloc(text, insert, position)` | Both | R5 | Free the text with `free`. |
| `TextJoin` | `text_join(text_list, delimiter)` | Both | R5 | |
| `TextSplit` | `text_split(text, delimiter)` | Both | R5 | The pieces are parts of the text. The list is in temporary storage. |
| `TextAppend` | `append(*builder, text)` | Jai | R5 | From `Basic`, with a `String_Builder`. The [guide](../../../modules/mrknlib/strings.md#what-jai-already-has) also shows a buffer of a fixed size. |
| `TextFindIndex` | `text_find_index(text, search)` | Both | R5 | |

## Case conversion and numbers

Guide: [upper and lower case](../../../modules/mrknlib/strings.md#upper-and-lower-case), [numbers](../../../modules/mrknlib/strings.md#numbers)

Check [Pascal case](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rtext.c#L2183-L2210) with two inputs. `red_apple` becomes `RedApple` and `red apple` becomes `Red apple`. Parsing `-12` as an integer and `0.25` as a float must preserve both values.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `TextToUpper` | `text_to_upper(text)` | Both | R5 | Only the letters A to Z. |
| `TextToLower` | `text_to_lower(text)` | Both | R5 | Only the letters A to Z. |
| `TextToPascal` | `text_to_pascal(text)` | Both | R5 | |
| `TextToSnake` | `text_to_snake(text)` | Both | R5 | |
| `TextToCamel` | `text_to_camel(text)` | Both | R5 | |
| `TextToInteger` | `text_to_integer(text)` | Both | R5 | A number that is too large gives the nearest end of `s32`. |
| `TextToFloat` | `text_to_float(text)` | Both | R5 | |
