# Colors

`Color` holds red, green, blue and alpha as bytes. These calls take and
return plain values. They allocate nothing and need no window.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    panel := color_from_hex(0x3366ccff);
    print("%\n", with_alpha(panel, 0.5));
    print("%\n", lerp(panel, WHITE, 0.25));
    print("%\n", blend_colors(with_alpha(RED, 0.5), panel));
}
```

This prints `{51, 102, 204, 128}`, `{102, 140, 217, 255}` and
`{141, 71, 129, 255}`.

| raylib | Jai |
| --- | --- |
| `ColorIsEqual(a, b)` | `a == b`. `a != b` works too. |
| `Fade(color, alpha)`, `ColorAlpha(color, alpha)` | `with_alpha(color, alpha)` |
| `ColorToInt(color)` | `color_to_hex(color)` returns `u32` |
| `GetColor(value)` | `color_from_hex(value)` |
| `ColorNormalize(color)` | `color_to_vec4(color)` |
| `ColorFromNormalized(vector)` | `color_from_vec4(vector)` |
| `ColorToHSV(color)` | `hue, saturation, value := color_to_hsv(color);` |
| `ColorFromHSV(hue, saturation, value)` | `color_from_hsv(hue, saturation, value)` |
| `ColorTint(color, tint)` | `tint_color(color, tint)` |
| `ColorBrightness(color, factor)` | `adjust_brightness(color, amount)` |
| `ColorContrast(color, contrast)` | `adjust_contrast(color, amount)` |
| `ColorAlphaBlend(dst, src, tint)` | `blend_colors(tint_color(src, tint), dst)` |
| `ColorLerp(a, b, factor)` | `lerp(a, b, amount)` |

## Values

- Hex values put red in the highest byte and alpha in the lowest. Red with
  full alpha is `0xff0000ff`.
- `Vec4` channels run from 0 to 1 as `x` red, `y` green, `z` blue, `w` alpha.
- Hue is in **degrees**, unlike the angles elsewhere in mrknlib. Jai's
  `Color_Interpolation` module uses degrees too. Any hue works, so -60 and
  300 give the same color. `color_to_hsv` returns a hue from 0 up to but not
  including 360. A gray has hue 0. Saturation and value run from 0 to 1.
- `color_from_hsv` returns an opaque color. `color_to_hsv` ignores alpha.
- `adjust_brightness` moves red, green and blue toward white for amounts up
  to 1 and toward black for amounts down to -1.
- `adjust_contrast` takes -1 to 1. It scales the distance from the middle
  gray by `(1 + amount)` squared.
- `blend_colors(top, bottom)` covers `bottom` with `top` by the alpha of
  `top`. Neither input is premultiplied.
- `lerp` includes alpha. The scalar and vector forms of `lerp` still work and
  still go past the ends. The color form stops at the ends.

## Limits and rounding

Amounts, alphas, saturations, values and `Vec4` channels outside their range
use the nearest end. A NaN counts as 0. A hue that is NaN or infinite also
counts as 0, which is red.

Results round to the nearest byte. raylib drops the fraction, so its channels
are the same or one lower. `with_alpha(color, 0.5)` gives 128 here and 127
in raylib.

Other differences from raylib:

- raylib gives wrong colors for some negative hues, such as -240, and for a
  saturation or value outside 0 to 1.
- `ColorAlphaBlend` uses approximate integer steps. Over an opaque color the
  results differ by at most 2. With two nearly clear colors raylib's channels
  can wrap past 255.

[Image guide](pixels.md) · [Color scenario](../../verification/scenarios/colors.md)
