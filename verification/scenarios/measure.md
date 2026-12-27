# Verify text measurement on Windows

For measurements without a caller-supplied font, run the
[default font checks](default-font.md#measure-and-capture-the-same-scene-on-both-renderers).

Follow the [text example setup](../../README.md#measure-text) for Jacket,
MSVC, and SDL3. Run the [example](../../examples/measure.jai) and the
[fixture](../fixtures/measure.jai) from a clean checkout in PowerShell.
Both use the bundled [6x13 font](../../assets/fonts/6x13.bdf) and run
without a window, shaders, or a system font.

```powershell
Get-FileHash assets/fonts/6x13.bdf -Algorithm SHA256
jaic examples/measure.jai -import_dir modules -exe build/measure.exe
if ($LASTEXITCODE) { throw 'Text example build failed' }
.\build\measure.exe
if ($LASTEXITCODE) { throw 'Text example failed' }
jaic verification/fixtures/measure.jai -import_dir modules -exe build/measure-check.exe
if ($LASTEXITCODE) { throw 'Measurement fixture build failed' }
.\build\measure-check.exe
if ($LASTEXITCODE) { throw 'Measurement check failed' }
```

Compare the hash with the [font provenance](../../assets/fonts/README.md).
Expect these lines from the example and `PASS text measurement` from
the fixture. A mismatch prints `FAIL` and exits with code 1.

```text
1x scale gives 36 by 28 pixels with baselines at 11 and 26.
2x scale gives 72 by 54 pixels with baselines at 22 and 50.
```

## Check widths and baselines

Read `FONT_ASCENT 11` and `FONT_DESCENT 2` in the BDF header.
Each line occupies 13 pixels at scale 1. As in raylib, 2 more pixels
separate two lines at every scale. Measure baselines down from the top edge. Every glyph has `DWIDTH 6 0`, including space and é.
The example puts six glyphs on the first line and three on the second.
The wider line sets the width.

| Input | Scale | Width by height | Baselines |
| --- | --- | --- | --- |
| Empty string | 1 | 0 by 13 | 11 |
| Empty string | 2 | 0 by 26 | 22 |
| A followed by two spaces | 1 | 18 by 13 | 11 |
| `Café ?\nA B` | 1 | 36 by 28 | 11, 26 |
| `Café ?\nA B` | 2 | 72 by 54 | 22, 50 |
| `A\r\n\nAAA\r` | 1 | 18 by 58 | 11, 26, 41, 56 |

## Check fallback and recovery

The fixture changes only three advances in a temporary copy. Space
advances 3 pixels, `?` advances 5, and é advances 7. Check that a literal
`?` and a missing snowman each measure 5. Only the snowman counts as
a fallback. The two missing characters in `é🙂é🙂` give two fallbacks
and a total width of 24.

Under the [UTF-8 rules](../../modules/mrknlib/fonts.md#calls),
each malformed byte consumes one fallback. The first three bytes of
`🙂` must measure 15 even when the fourth byte follows the string in
memory. For `E2 28 A1 C3 A9`, expect two fallbacks, a left parenthesis
and é. Their advances total 5 + 6 + 5 + 7 = 23.

Expect missing and truncated files and a path with a null byte to
return an invalid font and an error. A valid load must then succeed.
Check that zero or negative scale and invalid or released handles
return zero metrics and an error. The fixture reuses temporary storage
before the first measurement. After it releases the original font, the
variant must still measure é at 7 pixels. It then releases the variant,
reloads the original font, and verifies that the stale handle cannot
measure text or release the new font.

## Confirm a changed advance fails

In a separate disposable copy, change `DWIDTH 6 0` to `DWIDTH 7 0` only
in the glyph with `ENCODING 65` (A). Run the same fixture there.
Expect exit code 1 and `FAIL trailing spaces` with width 19 instead of
18. Restore the original font and verify the hash and passing run again.

Save the revision, compiler version, hash, commands, output, and exit
codes in the [run folder](../README.md#add-a-product-scenario).
The fixture deletes its temporary BDF files from `build/`. After
recording the result, remove only the files this run created.
