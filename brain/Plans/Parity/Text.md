# Fonts and text

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#text) · [Current text contract](../../../modules/mrknlib/README.md#measuring-text) · [Bitmap font format](../../../assets/fonts/README.md)

R2 covers a built-in font, named colors and initial [TrueType file loading](../../../modules/mrknlib/fonts.md). R5 covers the remaining font API, text drawing and string handling.

## Font files, glyph data, and atlases

Check the built-in font with no font files beside the program. A label must still appear on both renderers. The [TrueType fixture](../../../verification/scenarios/truetype.md) checks both raster sizes and continued default and BDF drawing after rejected TrueType inputs.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GetFontDefault` | Mapped | R2 | `get_font_default()` returns a borrowed font for drawing and measurement. The font is an opaque handle without glyph data, an atlas or a base size. [#75](https://github.com/markinspencer/mrknlib/issues/75) · [Example](../../../examples/external/label/main.jai) · [Checks](../../../verification/scenarios/default-font.md) |
| `LoadFont` | Partial | R5 | `load_font` accepts a subset of BDF. `load_truetype_font` accepts a bounded subset of TrueType files at 1 to 64 raster pixels per em. R5 reviews formats, automatic defaults and memory input. [#76](https://github.com/markinspencer/mrknlib/issues/76) · [BDF checks](../../../verification/scenarios/measure.md) · [TrueType checks](../../../verification/scenarios/truetype.md) |
| `LoadFontEx` | Partial | R5 | The TrueType loader accepts a size in raster pixels per em and loads its supported Unicode map. R5 covers codepoint selection and size conventions for parity. [#76](https://github.com/markinspencer/mrknlib/issues/76) · [TrueType checks](../../../verification/scenarios/truetype.md) |
| `LoadFontFromImage` | Missing | R5 | Extract glyphs from an image using a key color and the first character value. |
| `LoadFontFromMemory` | Missing | R5 | Read font bytes with a format hint, requested size, and codepoint selection. |
| `IsFontValid` | Missing | R5 | Check loaded font data independently of texture readiness. |
| `LoadFontData` | Missing | R5 | Return glyph data and count for selected codepoints, size, and rasterization mode. |
| `GenImageFontAtlas` | Missing | R5 | Return a packed glyph image and rectangles with selectable padding and packing method. |
| `UnloadFontData` | Missing | R5 | Release a separately loaded array of glyphs. |
| `UnloadFont` | Mapped | R5 | `release_font` invalidates all copies of a loaded handle while queued draws retain their images. |
| `ExportFontAsCode` | Missing | R5 | Write the font to a C header and report write failures. |

## Drawing and placement

Check the [text fixture](../../../verification/scenarios/text.md) on both renderers. At scale 1, the accent in `Café` must color pixel `(69, 42)` with RGB `(24, 210, 180)`. Drawing the same codepoints must match.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `DrawFPS` | Partial | R5 | The timed example draws `fps()` with `draw_default_text` at a chosen position. Controlled checks show 100 and 50 FPS labels. Reference appearance and full behavior remain for R5 verification. [#73](https://github.com/markinspencer/mrknlib/issues/73) · [Example](../../../examples/external/timing/motion.jai) · [Checks](../../../verification/scenarios/timing.md) |
| `DrawText` | Partial | R5 | `draw_default_text` uses the built-in font and integer scale. Raylib takes a pixel size. [#75](https://github.com/markinspencer/mrknlib/issues/75) |
| `DrawTextEx` | Partial | R5 | `draw_text` accepts position and tint but lacks fractional sizing and adjustable character spacing. |
| `DrawTextPro` | Partial | R5 | `draw_text` anchors the layout at its top left and lacks rotation around a chosen origin. |
| `DrawTextCodepoint` | Partial | R5 | `draw_text` needs a UTF-8 string for a single codepoint and uses integer scale. |
| `DrawTextCodepoints` | Partial | R5 | `draw_text` needs UTF-8 conversion of the codepoint array and lacks custom spacing. |

## Measurement and glyph lookup

Check the [measurement fixture](../../../verification/scenarios/measure.md) with the bundled 6 by 13 font. At scale 2, `Café ?\nA B` must measure 72 by 52 pixels. A missing glyph must resolve to the same atlas rectangle as `?`. [TrueType metrics](../../../verification/scenarios/truetype.md#check-metrics-failure-recovery-and-frames) verify integer advances, bearings and baseline placement at 18 and 31 px/em. Shaping, kerning, adjustable spacing, glyph lookup and public ink bounds remain R5 work.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetTextLineSpacing` | Missing | R5 | Allow a vertical gap between lines independent of the font's native metrics. |
| `MeasureText` | Partial | R5 | `measure_default_text` returns metrics for the built-in font at an integer scale. Raylib takes a pixel size. [#75](https://github.com/markinspencer/mrknlib/issues/75) |
| `MeasureTextEx` | Partial | R5 | `measure_text` reports width and height with fixed advances and integer scale. |
| `MeasureTextCodepoints` | Partial | R5 | `measure_text` accepts UTF-8 strings at fixed spacing. Callers need codepoint arrays and adjustable spacing. |
| `GetGlyphIndex` | Missing | R5 | Return the font's index for a codepoint, with `?` as the fallback. |
| `GetGlyphInfo` | Missing | R5 | Expose the selected glyph's advance, offsets, and image, including fallback. |
| `GetGlyphAtlasRec` | Missing | R5 | Locate the selected glyph or its fallback in the atlas. |

## UTF-8 and codepoints

Check `Aé🙂` in both directions. It has three codepoints in seven bytes. A forward scan must consume 1, 2, and 4 bytes. A backward scan must consume 4, 2, and 1.

The [bitmap layout code](../../../modules/mrknlib/bitmap_font/layout.jai) decodes text for drawing. The public module does not expose a general decoder.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadUTF8` | Missing | R5 | Encode an array of codepoints into an owned UTF-8 string. |
| `UnloadUTF8` | Missing | R5 | Release the encoded string's storage. |
| `LoadCodepoints` | Missing | R5 | Decode a string into an owned array and report the number of codepoints. |
| `UnloadCodepoints` | Missing | R5 | Release the array produced by decoding text. |
| `GetCodepointCount` | Missing | R5 | Count codepoints independently of byte length and font coverage. |
| `GetCodepoint` | Missing | R5 | Decode the leading codepoint and report bytes consumed, substituting `?` on error. |
| `GetCodepointNext` | Missing | R5 | Return the next codepoint and byte step, with `?` for malformed input. |
| `GetCodepointPrevious` | Missing | R5 | Decode the preceding codepoint and report how far to move back. |
| `CodepointToUTF8` | Missing | R5 | Encode one codepoint and return its UTF-8 bytes and length. |

## Lines and byte strings

Check `éx` encoded as UTF-8. Its length is 3 bytes and `x` starts at byte 2. A search for `z` must return `-1`.

Jai strings carry their length. The two built-in mappings assume no embedded nulls. R5 can document standard Jai routines where a caller example demonstrates the expected behavior and lifetime.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadTextLines` | Missing | R5 | Split text at line feeds and return the lines and their count. |
| `UnloadTextLines` | Missing | R5 | Free an owned collection of text lines. |
| `TextCopy` | Missing | R5 | Copy bytes to a destination and return the number copied. |
| `TextIsEqual` | Mapped | R5 | Jai's `==` compares the contents of two strings. |
| `TextLength` | Mapped | R5 | For a Jai string named `text`, `text.count` gives its length in bytes. |
| `TextFormat` | Missing | R5 | Format values with a caller-supplied pattern and define how long the result stays valid. |
| `TextSubtext` | Missing | R5 | Extract a byte range given its offset and length. |
| `TextRemoveSpaces` | Missing | R5 | Remove spaces while preserving the order of the remaining bytes. |
| `GetTextBetween` | Missing | R5 | Extract the text bounded by two marker strings. |
| `TextReplace` | Missing | R5 | Replace matching substrings in a temporary result. |
| `TextReplaceAlloc` | Missing | R5 | Return an independently owned string with the matches replaced. |
| `TextReplaceBetween` | Missing | R5 | Replace text between two markers in a temporary result. |
| `TextReplaceBetweenAlloc` | Missing | R5 | Return an owned result after replacing text between markers. |
| `TextInsert` | Missing | R5 | Insert a string at a byte offset in a temporary result. |
| `TextInsertAlloc` | Missing | R5 | Return an owned string with an insertion at the requested byte offset. |
| `TextJoin` | Missing | R5 | Place a delimiter between successive strings in a list. |
| `TextSplit` | Missing | R5 | Split a string on one delimiter byte and return the pieces and their count. |
| `TextAppend` | Missing | R5 | Write text at the supplied cursor and advance it by the bytes written. |
| `TextFindIndex` | Missing | R5 | Return the first matching byte offset or `-1` for a miss. |

## Case conversion and numbers

Check [Pascal case](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rtext.c#L2183-L2210) with two inputs. `red_apple` becomes `RedApple` and `red apple` becomes `Red apple`. Parsing `-12` as an integer and `0.25` as a float must preserve both values.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `TextToUpper` | Missing | R5 | Convert letters to uppercase while preserving digits. |
| `TextToLower` | Missing | R5 | Convert letters to lowercase while preserving digits. |
| `TextToPascal` | Missing | R5 | Capitalize the first letter and letters after underscores. Check `player_score` against `PlayerScore`. |
| `TextToSnake` | Missing | R5 | Separate lowercase words with underscores, as in `player_score`. |
| `TextToCamel` | Missing | R5 | [Lowercase the initial](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rtext.c#L2267-L2294) and capitalize letters after underscores. Check `Player_score` against `playerScore`. |
| `TextToInteger` | Missing | R5 | Parse a signed integer from a byte string. |
| `TextToFloat` | Missing | R5 | Parse a floating-point value from a byte string. |
