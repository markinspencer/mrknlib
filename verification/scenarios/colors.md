# Verify color functions on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run the [fixture](../fixtures/colors.jai) from the project root in
PowerShell. It opens `Basic`, `Math`, `String` and `mrknlib` together and
imports the raylib 6.2 library bundled with Jacket. It needs no window.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/colors.jai -import_dir modules -exe build/colors.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Color fixture build failed for $backend" }
    .\build\colors.exe
    if ($LASTEXITCODE) { throw "Color check failed for $backend" }
}
```

Expect one line per group of checks and then `PASS colors`. The program exits
with code `0` on success. The first mismatch prints `FAIL` with the expected
and actual values and exits with code `1`.

The expected values below come from hand calculation. The
[guide](../../modules/mrknlib/colors.md) defines each call.

## Check equality and packing

Two equal colors must compare as equal. Changing any one channel must make
them differ. `==`, `!=` and `color_is_equal` are checked.

| Expression | Expected |
| --- | --- |
| `get_color(0x12345678)` | (18, 52, 86, 120) |
| `color_to_int` of (18, 52, 86, 120) and (255, 0, 128, 1) | `0x12345678`, `0xff008001` |
| `color_normalize` of (0, 51, 255, 102) | (0, 0.2, 1, 0.4) |
| `color_from_normalized` of (0.5, 0.25, 0.001, 0.999) | (128, 64, 0, 255) |
| `color_from_normalized` of (1.5, -1, ∞, -∞) | (255, 0, 255, 0) |
| `color_from_normalized` of (NaN, 1, NaN, NaN) | (0, 255, 0, 0) |

Each byte from 0 to 255 must survive the trip through `Vector4`.

## Check adjustments

The color is (200, 100, 0, 77) unless the row names another.

| Expression | Expected |
| --- | --- |
| Alpha 0.5, 0.25, -1, 2 and NaN | 128, 64, 0, 255, 0 |
| (200, 100, 50, 128) tinted by (128, 255, 0, 128) | (100, 100, 0, 64) |
| (1, 1, 254, 255) tinted by (127, 128, 254, 255) | (0, 1, 253, 255) |
| Brightness 0.5 | (228, 178, 128, 77) |
| Brightness -0.25 | (150, 75, 0, 77) |
| Brightness 5 and -5 | White and black with alpha 77 |
| Brightness 0 and NaN | Unchanged |
| Contrast 1 on 127, 128 and 100 | 126, 130, 18 |
| Contrast 1 on 0, 200 and 255 | 0, 255, 255 |
| Contrast -0.5 on 0, 255 and 128 | 96, 159, 128 |
| Contrast -3 | 128 in each channel, alpha 77 |
| Contrast 0 and NaN on 1, 127 and 254 | Unchanged |

## Check mixing

| Top | Bottom | Expected |
| --- | --- | --- |
| (255, 0, 0, 128) | (0, 0, 255, 255) | (128, 0, 127, 255) |
| (255, 0, 0, 128) | (0, 255, 0, 128) | (170, 85, 0, 192) |
| (200, 100, 0, 51) | (9, 9, 9, 0) | (200, 100, 0, 51) |
| (1, 2, 3, 255) | (9, 9, 9, 128) | (1, 2, 3, 255) |
| (1, 2, 3, 0) | (9, 8, 7, 128) | (9, 8, 7, 128) |
| (1, 2, 3, 0) | (9, 8, 7, 0) | (9, 8, 7, 0) |
| (200, 200, 200, 1) | (200, 200, 200, 1) | (200, 200, 200, 2) |

For the second row, the weights are 128 × 255 = 32640 and
128 × 127 = 16256. Red is 255 × 32640 / 48896 = 170.2 and alpha is
48896 / 255 = 191.7.

`color_alpha_blend` without a tint must give the first row. White on (0, 0, 255, 255)
with the tint (255, 0, 0, 128) must give the same color.

`color_lerp` from (0, 200, 10, 255) to (255, 100, 11, 0) must give
(128, 150, 11, 128) at 0.5 and (64, 175, 10, 191) at 0.25. Amounts of -4 and
NaN give the start and 4 gives the end. The scalar and vector forms of `lerp`
must still give their old results.

## Check hue

| Color | Hue, saturation, value |
| --- | --- |
| Red, yellow, green, cyan, blue, magenta | 0, 60, 120, 180, 240, 300 with 1 and 1 |
| (64, 128, 192) | 210, 2/3, 192/255 |
| (128, 128, 128) | 0, 0, 128/255 |
| Black, white | 0, 0, 0 and 0, 0, 1 |

In the other direction, 210 must give (64, 128, 192). Hues of 30 and 390
give (255, 128, 0). 360 gives red. -60 and -780 give magenta. A hue just
below 0 gives red. Saturation and value outside 0 to 1 use the nearest end.
A NaN or infinite hue gives red, also with a saturation of 0.5. A NaN
saturation or value counts as 0.

Every opaque color made from 11 byte values per channel, 1331 in all, must
return unchanged from HSV.

## Compare with raylib

The fixture sweeps the 1331 colors, 12 amounts from -2 to 3, 121 tints and
721 hues. These calls must match raylib exactly, except that the hue may
differ by 0.0001 degrees: `ColorIsEqual`, `ColorToInt`, `GetColor`,
`ColorNormalize` and `ColorToHSV`.

raylib drops the fraction in the calls below. Each channel must be equal to
raylib's or one higher.

| raylib call | Channels compared | One higher |
| --- | ---: | ---: |
| `Fade` and `ColorAlpha` | 127776 | 7986 |
| `ColorBrightness` | 63888 | 13068 |
| `ColorContrast` | 63888 | 21054 |
| `ColorTint` | 644204 | 131557 |
| `ColorLerp` | 63888 | 10305 |
| `ColorFromNormalized` | 4004 | 1972 |
| `ColorFromHSV` | 72100 | 23091 |

`ColorAlphaBlend` approximates division by 255 with division by 256. Over
opaque colors and with tints, no channel may differ by more than 2. The
fixture leaves out translucent bottoms because raylib's channels can wrap.
For (200, 200, 200, 1) over itself raylib returns (43, 43, 43, 2).

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the program exits,
remove only the files this run created in `build/`.
