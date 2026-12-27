# Fonts and text

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#text) · [Text and fonts](../../../modules/mrknlib/fonts.md) · [Bitmap font format](../../../assets/fonts/README.md)

[What the columns mean](../Parity.md#coverage-rules). Fonts, drawing and measuring work today. Glyph data, more font files and the text calls come with R5.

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

Check `Aé🙂` in both directions. It has three codepoints in seven bytes. A forward scan must consume 1, 2, and 4 bytes. A backward scan must consume 4, 2, and 1.

The [bitmap layout code](../../../modules/mrknlib/bitmap_font/layout.jai) decodes text for drawing. The public module does not expose a general decoder.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadUTF8` | | Later | R5 | Encode an array of codepoints into an owned UTF-8 string. |
| `UnloadUTF8` | | Later | R5 | Release the encoded string's storage. |
| `LoadCodepoints` | | Later | R5 | Decode a string into an owned array and report the number of codepoints. |
| `UnloadCodepoints` | | Later | R5 | Release the array produced by decoding text. |
| `GetCodepointCount` | | Later | R5 | Count codepoints independently of byte length and font coverage. |
| `GetCodepoint` | | Later | R5 | Decode the leading codepoint and report bytes consumed, substituting `?` on error. |
| `GetCodepointNext` | | Later | R5 | Return the next codepoint and byte step, with `?` for malformed input. |
| `GetCodepointPrevious` | | Later | R5 | Decode the preceding codepoint and report how far to move back. |
| `CodepointToUTF8` | | Later | R5 | Encode one codepoint and return its UTF-8 bytes and length. |

## Lines and byte strings

Check `éx` encoded as UTF-8. Its length is 3 bytes and `x` starts at byte 2. A search for `z` must return `-1`.

A Jai string carries its length and has no zero byte at its end. R5 decides for each remaining row whether a routine of Jai is enough.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadTextLines` | | Later | R5 | Split text at line feeds and return the lines and their count. |
| `UnloadTextLines` | | Later | R5 | Free an owned collection of text lines. |
| `TextCopy` | | Later | R5 | Copy bytes to a destination and return the number copied. |
| `TextIsEqual` | `a == b` | Jai | R5 | Compares the contents. |
| `TextLength` | `text.count` | Jai | R5 | In bytes, as in raylib. |
| `TextFormat` | `tprint(format, ..args)` | Jai | R5 | From `Basic`. The format uses `%` for every value. The text lives in temporary storage. |
| `TextSubtext` | | Later | R5 | Extract a byte range given its offset and length. |
| `TextRemoveSpaces` | | Later | R5 | Remove spaces while preserving the order of the remaining bytes. |
| `GetTextBetween` | | Later | R5 | Extract the text bounded by two marker strings. |
| `TextReplace` | | Later | R5 | Replace matching substrings in a temporary result. |
| `TextReplaceAlloc` | | Later | R5 | Return an independently owned string with the matches replaced. |
| `TextReplaceBetween` | | Later | R5 | Replace text between two markers in a temporary result. |
| `TextReplaceBetweenAlloc` | | Later | R5 | Return an owned result after replacing text between markers. |
| `TextInsert` | | Later | R5 | Insert a string at a byte offset in a temporary result. |
| `TextInsertAlloc` | | Later | R5 | Return an owned string with an insertion at the requested byte offset. |
| `TextJoin` | | Later | R5 | Place a delimiter between successive strings in a list. |
| `TextSplit` | | Later | R5 | Split a string on one delimiter byte and return the pieces and their count. |
| `TextAppend` | | Later | R5 | Write text at the supplied cursor and advance it by the bytes written. |
| `TextFindIndex` | | Later | R5 | Return the first matching byte offset or `-1` for a miss. |

## Case conversion and numbers

Check [Pascal case](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rtext.c#L2183-L2210) with two inputs. `red_apple` becomes `RedApple` and `red apple` becomes `Red apple`. Parsing `-12` as an integer and `0.25` as a float must preserve both values.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `TextToUpper` | | Later | R5 | Convert letters to uppercase while preserving digits. |
| `TextToLower` | | Later | R5 | Convert letters to lowercase while preserving digits. |
| `TextToPascal` | | Later | R5 | Capitalize the first letter and letters after underscores. Check `player_score` against `PlayerScore`. |
| `TextToSnake` | | Later | R5 | Separate lowercase words with underscores, as in `player_score`. |
| `TextToCamel` | | Later | R5 | [Lowercase the initial](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rtext.c#L2267-L2294) and capitalize letters after underscores. Check `Player_score` against `playerScore`. |
| `TextToInteger` | | Later | R5 | Parse a signed integer from a byte string. |
| `TextToFloat` | | Later | R5 | Parse a floating-point value from a byte string. |
