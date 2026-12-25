LIGHTGRAY  :: Color.{200, 200, 200, 255};
GRAY       :: Color.{130, 130, 130, 255};
DARKGRAY   :: Color.{80, 80, 80, 255};
YELLOW     :: Color.{253, 249, 0, 255};
GOLD       :: Color.{255, 203, 0, 255};
ORANGE     :: Color.{255, 161, 0, 255};
PINK       :: Color.{255, 109, 194, 255};
RED        :: Color.{230, 41, 55, 255};
MAROON     :: Color.{190, 33, 55, 255};
GREEN      :: Color.{0, 228, 48, 255};
LIME       :: Color.{0, 158, 47, 255};
DARKGREEN  :: Color.{0, 117, 44, 255};
SKYBLUE    :: Color.{102, 191, 255, 255};
BLUE       :: Color.{0, 121, 241, 255};
DARKBLUE   :: Color.{0, 82, 172, 255};
PURPLE     :: Color.{200, 122, 255, 255};
VIOLET     :: Color.{135, 60, 190, 255};
DARKPURPLE :: Color.{112, 31, 126, 255};
BEIGE      :: Color.{211, 176, 131, 255};
BROWN      :: Color.{127, 106, 79, 255};
DARKBROWN  :: Color.{76, 63, 47, 255};
WHITE      :: Color.{255, 255, 255, 255};
BLACK      :: Color.{0, 0, 0, 255};
BLANK      :: Color.{0, 0, 0, 0};
MAGENTA    :: Color.{255, 0, 255, 255};
RAYWHITE   :: Color.{245, 245, 245, 255};

operator == :: (a: Color, b: Color) -> bool {
    return a.red == b.red && a.green == b.green && a.blue == b.blue && a.alpha == b.alpha;
}

color_from_hex :: (rgba: u32) -> Color {
    return .{cast,trunc(u8) (rgba >> 24), cast,trunc(u8) (rgba >> 16), cast,trunc(u8) (rgba >> 8), cast,trunc(u8) rgba};
}

color_to_hex :: (color: Color) -> u32 {
    return ((cast(u32) color.red) << 24) | ((cast(u32) color.green) << 16) | ((cast(u32) color.blue) << 8) | color.alpha;
}

color_from_vec4 :: (channels: Vec4) -> Color {
    return .{unit_to_byte(channels.x), unit_to_byte(channels.y), unit_to_byte(channels.z), unit_to_byte(channels.w)};
}

color_to_vec4 :: (color: Color) -> Vec4 {
    return .{byte_to_unit(color.red), byte_to_unit(color.green), byte_to_unit(color.blue), byte_to_unit(color.alpha)};
}

color_from_hsv :: (hue: float32, saturation: float32, value: float32) -> Color {
    degrees := ifx Math.is_finite(hue) then hue else 0;
    red, green, blue := Color_Interpolation.hsv_to_rgb(degrees, bounded(saturation, 0, 1), bounded(value, 0, 1));
    return color_from_vec4(.{red, green, blue, 1});
}

color_to_hsv :: (color: Color) -> hue: float32, saturation: float32, value: float32 {
    channels := color_to_vec4(color);
    hue, saturation, value := Color_Interpolation.rgb_to_hsv(channels.x, channels.y, channels.z);
    return hue, saturation, value;
}

with_alpha :: (color: Color, alpha: float32) -> Color {
    return .{color.red, color.green, color.blue, unit_to_byte(alpha)};
}

tint_color :: (color: Color, tint: Color) -> Color {
    return .{
        scale_byte(color.red, tint.red),
        scale_byte(color.green, tint.green),
        scale_byte(color.blue, tint.blue),
        scale_byte(color.alpha, tint.alpha)
    };
}

adjust_brightness :: (color: Color, amount: float32) -> Color {
    target := ifx amount < 0 then BLACK else WHITE;
    target.alpha = color.alpha;
    return lerp(color, target, Math.abs(amount));
}

adjust_contrast :: (color: Color, amount: float32) -> Color {
    gain := 1 + cast(float64) bounded(amount, -1, 1);
    return .{
        stretch_byte(color.red, gain * gain),
        stretch_byte(color.green, gain * gain),
        stretch_byte(color.blue, gain * gain),
        color.alpha
    };
}

blend_colors :: (top: Color, bottom: Color) -> Color {
    top_weight := cast(s64) top.alpha * 255;
    bottom_weight := cast(s64) bottom.alpha * (255 - top.alpha);
    total := top_weight + bottom_weight;
    if total == 0 return bottom;

    mix :: (top: u8, bottom: u8) -> u8 #expand {
        return cast(u8) ((top * top_weight + bottom * bottom_weight + total / 2) / total);
    }
    return .{
        mix(top.red, bottom.red),
        mix(top.green, bottom.green),
        mix(top.blue, bottom.blue),
        cast(u8) ((total + 127) / 255)
    };
}

lerp :: (start: Color, end: Color, amount: float32) -> Color {
    fraction := bounded(amount, 0, 1);
    return .{
        lerp_byte(start.red, end.red, fraction),
        lerp_byte(start.green, end.green, fraction),
        lerp_byte(start.blue, end.blue, fraction),
        lerp_byte(start.alpha, end.alpha, fraction)
    };
}

#scope_file

Color_Interpolation :: #import "Color_Interpolation";
Math :: #import "Math";

bounded :: (value: float32, low: float32, high: float32) -> float32 {
    if Math.isnan(value) return 0;
    if value < low return low;
    return ifx value > high then high else value;
}

nearest_byte :: (value: float64) -> u8 {
    if value <= 0 return 0;
    return ifx value >= 255 then cast(u8) 255 else cast,trunc(u8) (value + 0.5);
}

unit_to_byte :: (value: float32) -> u8 {
    return nearest_byte(cast(float64) bounded(value, 0, 1) * 255);
}

byte_to_unit :: (byte: u8) -> float32 {
    return cast(float32) byte / 255;
}

scale_byte :: (byte: u8, scale: u8) -> u8 {
    return cast(u8) ((cast(s64) byte * scale + 127) / 255);
}

stretch_byte :: (byte: u8, gain: float64) -> u8 {
    return nearest_byte((byte - 127.5) * gain + 127.5);
}

lerp_byte :: (start: u8, end: u8, fraction: float32) -> u8 {
    distance := cast(float64) end - start;
    return nearest_byte(start + distance * fraction);
}
