# Bitmap font fixture

[6x13.bdf](6x13.bdf) contains 97 glyphs from the public domain X11
misc-fixed font. Each advances 6 pixels. The line extends 11 pixels
above the baseline and 2 below it. The file includes U+0000, printable
ASCII (U+0020 through U+007E), and é (U+00E9). The snowman (U+2603)
is absent. The [text API](../../modules/mrknlib/fonts.md#calls)
uses `?` for missing glyphs.

## Provenance and license

Markus Kuhn led the
[Unicode extension of the X11 bitmap fonts](https://www.cst.cam.ac.uk/~mgk25/ucs-fonts.html)
at the University of Cambridge. His
[ucs-fonts.tar.gz distribution](https://www.cl.cam.ac.uk/~mgk25/download/ucs-fonts.tar.gz)
credits the contributors in `AUTHORS`. The original ASCII and Latin-1
designers are unknown. The contributors kept the extension in the public
domain. The bundled file retains the upstream notice verbatim.

```text
COPYRIGHT "Public domain font.  Share and enjoy."
```

The source is `6x13.bdf` revision 1.115 dated 2009-04-06. The subset
retains the header, the complete records for the listed encodings in
source order, and `ENDFONT`. Only the `CHARS` count changed from 4121
to 97. Git keeps LF line endings for the BDF.

| File | SHA-256 |
| --- | --- |
| Downloaded archive | `702fd1cdef9123e1871622a897727977c0933a420c50c94198f5bb22de8f0f8a` |
| Original `6x13.bdf` | `d00cf1cbaed055bb91d11c80e063d5d2d3b66552a7f2ead7161ee3780f9123f0` |
| Bundled `6x13.bdf` | `3943f4d0eebebabda3e51224493dc681a2ed54119cf542974ecf6a361a7da7b0` |

To verify the subset, save the archive in a separate folder. Run this
Python code in that folder and compare all three hashes in order.

```python
from hashlib import sha256
from pathlib import Path
import tarfile

archive = Path("ucs-fonts.tar.gz")
print(sha256(archive.read_bytes()).hexdigest())
with tarfile.open(archive) as fonts:
    source = fonts.extractfile("6x13.bdf").read()
print(sha256(source).hexdigest())
header, body = source.split(b"CHARS 4121\n")
*records, end = body.split(b"ENDCHAR\n")
codes = {0, *range(32, 127), 233}
kept = [r for r in records if int(r.splitlines()[1].split()[1]) in codes]
subset = header + b"CHARS 97\n" + b"ENDCHAR\n".join(kept + [end])
print(sha256(subset).hexdigest())
```

## Supported font files

Use trusted horizontal [BDF 2.1](https://www.x.org/docs/BDF/bdf.pdf)
files up to 32 MiB. The decoder accepts printable ASCII with spaces
between tokens and LF or CRLF after each line, including `ENDFONT`.
It skips `COMMENT` lines between `STARTFONT 2.1` and `ENDFONT`.
Numeric fields use decimal integers in the signed 32-bit range.

- Supply a font name and positive `SIZE` values for points and both resolutions.
- Include 2 to 256 properties. Set `FONT_ASCENT` to a positive value and
  `FONT_DESCENT` to a nonnegative value. Their sum must fit in 64 pixels.
  If present, `CHARSET_REGISTRY` and `CHARSET_ENCODING` must be
  `"ISO10646"` and `"1"`. Other metadata, including `DEFAULT_CHAR`,
  has no effect on layout.
- Include 1 to 65,536 glyphs in strictly increasing `ENCODING` order.
  Each glyph needs one name and one Unicode scalar value. Without a
  question mark (63) the first glyph stands for missing characters.
- Give each glyph a nonnegative horizontal `SWIDTH` and a horizontal
  `DWIDTH` of 1 to 64 pixels. Both vertical components must be zero.
  The decoder uses each `DWIDTH` directly, so advances can vary.
- Use `FONTBOUNDINGBOX` and `BBX` dimensions of 1 to 64 pixels and
  horizontal offsets from -64 through 64. The font box must fit
  vertically within the line. Each glyph box must fit inside the font
  box. Offsets locate the lower left corner relative to the pen,
  with positive Y pointing up.
- After each `BBX`, supply `BITMAP` and one hexadecimal row per pixel
  of height, top row first. Each row contains one bit per pixel,
  leftmost bit first, with zero bits on the right to the next whole
  byte. Use blank rows for space. End each glyph with `ENDCHAR`.

## TrueType fixture

[Noto Sans Regular](noto-sans/NotoSans-Regular.ttf) is an unmodified copy
of `stdlib/internal/fonts/NotoSans-Regular.ttf` from the
[Jacket 0.47.0 Windows x64 release](https://github.com/matteopolak/jacket/releases/tag/v0.47.0).
Its embedded name table records version 2.015 and credits the
[Noto Project Authors](https://github.com/notofonts/latin-greek-cyrillic).
The distribution's `THIRD_PARTY.md` identifies Noto Sans as bundled under
the SIL Open Font License 1.1. The original [OFL notice](noto-sans/OFL.txt)
accompanies the font. Keep the notice when copying the fixture into a
package.

The font's SHA-256 is
`478c558ea716033cd60c03438f628dfa75694dcf6b5f6d505a2f05fd2b4f3823`.
The Unicode map includes space, é and question mark. U+2603 is absent.
Use the [TrueType contract](../../modules/mrknlib/fonts.md) and
[verification scenario](../../verification/scenarios/truetype.md)
to check layout and rendering from this input.
