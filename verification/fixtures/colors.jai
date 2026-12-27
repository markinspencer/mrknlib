#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

BYTES :: u8.[0, 1, 2, 50, 51, 77, 127, 128, 200, 254, 255];
AMOUNTS :: float32.[-2, -1, -0.75, -0.5, -0.1, 0, 0.1, 0.25, 0.5, 0.9, 1, 3];

compared: s64;
rounded_up: s64;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

expect :: (name: string, actual: Color, expected: Color) {
    require(actual == expected, "% expected %, got %", name, expected, actual);
}

expect_near :: (name: string, actual: float32, expected: float32, tolerance: float32) {
    require(abs(actual - expected) <= tolerance, "% expected %, got %", name, expected, actual);
}

expect_hsv :: (name: string, color: Color, hue: float32, saturation: float32, value: float32) {
    hsv_actual_hue := color_to_hsv(color); actual_hue, actual_saturation, actual_value := hsv_actual_hue.x, hsv_actual_hue.y, hsv_actual_hue.z;
    expect_near(tprint("% hue", name), actual_hue, hue, 0.001);
    expect_near(tprint("% saturation", name), actual_saturation, saturation, 0.00001);
    expect_near(tprint("% value", name), actual_value, value, 0.00001);
}

check_equality :: () {
    color := Color.{1, 2, 3, 4};
    require(color == Color.{1, 2, 3, 4}, "equal colors differ");
    require(!(color != Color.{1, 2, 3, 4}), "equal colors compare as unequal");
    require(color_is_equal(color, Color.{1, 2, 3, 4}), "color_is_equal calls equal colors different");
    for Color.[.{9, 2, 3, 4}, .{1, 9, 3, 4}, .{1, 2, 9, 4}, .{1, 2, 3, 9}] {
        require(color != it, "% equals %", color, it);
        require(!(color == it), "% equals %", color, it);
        require(!color_is_equal(color, it), "color_is_equal calls % and % equal", color, it);
    }
    print("Equality\n");
}

check_packing :: () {
    expect("get_color", get_color(0x12345678), .{18, 52, 86, 120});
    require(color_to_int(.{18, 52, 86, 120}) == 0x12345678, "color_to_int gave %", color_to_int(.{18, 52, 86, 120}));
    require(color_to_int(.{255, 0, 128, 1}) == 0xff008001, "color_to_int lost the high bit");

    channels := color_normalize(.{0, 51, 255, 102});
    require(nearly_equal(channels, .{0, 0.2, 1, 0.4}), "color_normalize gave %", channels);
    for 0..255 {
        byte := cast(u8) it;
        color := Color.{byte, 255 - byte, byte ^ 85, byte};
        expect("Vector4 round trip", color_from_normalized(color_normalize(color)), color);
    }
    expect("rounded Vector4", color_from_normalized(.{0.5, 0.25, 0.001, 0.999}), .{128, 64, 0, 255});
    expect("Vector4 outside 0 to 1", color_from_normalized(.{1.5, -1, FLOAT32_INFINITY, -FLOAT32_INFINITY}), .{255, 0, 255, 0});
    expect("NaN Vector4", color_from_normalized(.{FLOAT32_NAN, 1, FLOAT32_NAN, FLOAT32_NAN}), .{0, 255, 0, 0});
    print("Packing\n");
}

check_adjustments :: () {
    color := Color.{200, 100, 0, 77};
    expect("alpha 0.5", color_alpha(color, 0.5), .{200, 100, 0, 128});
    expect("alpha 0.25", color_alpha(color, 0.25), .{200, 100, 0, 64});
    expect("alpha below 0", color_alpha(color, -1), .{200, 100, 0, 0});
    expect("alpha above 1", color_alpha(color, 2), .{200, 100, 0, 255});
    expect("alpha NaN", color_alpha(color, FLOAT32_NAN), .{200, 100, 0, 0});

    expect("tint", color_tint(.{200, 100, 50, 128}, .{128, 255, 0, 128}), .{100, 100, 0, 64});
    expect("tint near the ends", color_tint(.{1, 1, 254, 255}, .{127, 128, 254, 255}), .{0, 1, 253, 255});

    expect("brighter", color_brightness(color, 0.5), .{228, 178, 128, 77});
    expect("darker", color_brightness(color, -0.25), .{150, 75, 0, 77});
    expect("brightness 0", color_brightness(color, 0), color);
    expect("brightness above 1", color_brightness(color, 5), .{255, 255, 255, 77});
    expect("brightness below -1", color_brightness(color, -5), .{0, 0, 0, 77});
    expect("brightness NaN", color_brightness(color, FLOAT32_NAN), color);

    expect("contrast 1", color_contrast(.{127, 128, 100, 77}, 1), .{126, 130, 18, 77});
    expect("contrast clips", color_contrast(.{0, 200, 255, 77}, 1), .{0, 255, 255, 77});
    expect("contrast -0.5", color_contrast(.{0, 255, 128, 77}, -0.5), .{96, 159, 128, 77});
    expect("contrast below -1", color_contrast(.{0, 200, 255, 77}, -3), .{128, 128, 128, 77});
    expect("contrast 0", color_contrast(.{1, 127, 254, 77}, 0), .{1, 127, 254, 77});
    expect("contrast NaN", color_contrast(.{1, 127, 254, 77}, FLOAT32_NAN), .{1, 127, 254, 77});
    print("Adjustments\n");
}

check_mixing :: () {
    red := Color.{255, 0, 0, 128};
    expect("over an opaque color", color_alpha_blend(.{0, 0, 255, 255}, red, WHITE), .{128, 0, 127, 255});
    expect("over a translucent color", color_alpha_blend(.{0, 255, 0, 128}, red, WHITE), .{170, 85, 0, 192});
    expect("over a clear color", color_alpha_blend(.{9, 9, 9, 0}, .{200, 100, 0, 51}, WHITE), .{200, 100, 0, 51});
    expect("opaque top", color_alpha_blend(.{9, 9, 9, 128}, .{1, 2, 3, 255}, WHITE), .{1, 2, 3, 255});
    expect("clear top", color_alpha_blend(.{9, 8, 7, 128}, .{1, 2, 3, 0}, WHITE), .{9, 8, 7, 128});
    expect("clear over clear", color_alpha_blend(.{9, 8, 7, 0}, .{1, 2, 3, 0}, WHITE), .{9, 8, 7, 0});
    expect("nearly clear colors", color_alpha_blend(.{200, 200, 200, 1}, .{200, 200, 200, 1}, WHITE), .{200, 200, 200, 2});

    expect("without a tint", color_alpha_blend(.{0, 0, 255, 255}, red), .{128, 0, 127, 255});
    expect("with a tint", color_alpha_blend(.{0, 0, 255, 255}, WHITE, red), .{128, 0, 127, 255});

    start := Color.{0, 200, 10, 255};
    end := Color.{255, 100, 11, 0};
    expect("lerp middle", color_lerp(start, end, 0.5), .{128, 150, 11, 128});
    expect("lerp quarter", color_lerp(start, end, 0.25), .{64, 175, 10, 191});
    expect("lerp start", color_lerp(start, end, 0), start);
    expect("lerp end", color_lerp(start, end, 1), end);
    expect("lerp below 0", color_lerp(start, end, -4), start);
    expect("lerp above 1", color_lerp(start, end, 4), end);
    expect("lerp NaN", color_lerp(start, end, FLOAT32_NAN), start);
    require(lerp(2.0, 10.0, 0.25) == 4, "the scalar lerp changed");
    require(nearly_equal(lerp(Vector2.{2, 4}, .{4, 8}, 1.5), .{5, 10}), "the vector lerp changed");
    print("Mixing\n");
}

check_hue :: () {
    expect_hsv("red", .{255, 0, 0, 9}, 0, 1, 1);
    expect_hsv("yellow", .{255, 255, 0, 255}, 60, 1, 1);
    expect_hsv("green", .{0, 255, 0, 255}, 120, 1, 1);
    expect_hsv("cyan", .{0, 255, 255, 255}, 180, 1, 1);
    expect_hsv("blue", .{0, 0, 255, 255}, 240, 1, 1);
    expect_hsv("magenta", .{255, 0, 255, 255}, 300, 1, 1);
    expect_hsv("mixed", .{64, 128, 192, 255}, 210, 2.0 / 3.0, 192.0 / 255.0);
    expect_hsv("gray", .{128, 128, 128, 255}, 0, 0, 128.0 / 255.0);
    expect_hsv("black", .{0, 0, 0, 255}, 0, 0, 0);
    expect_hsv("white", .{255, 255, 255, 255}, 0, 0, 1);

    expect("hue 210", color_from_hsv(210, 2.0 / 3.0, 192.0 / 255.0), .{64, 128, 192, 255});
    expect("hue 30", color_from_hsv(30, 1, 1), .{255, 128, 0, 255});
    expect("hue 390", color_from_hsv(390, 1, 1), .{255, 128, 0, 255});
    expect("hue 360", color_from_hsv(360, 1, 1), .{255, 0, 0, 255});
    expect("hue -60", color_from_hsv(-60, 1, 1), .{255, 0, 255, 255});
    expect("hue -780", color_from_hsv(-780, 1, 1), .{255, 0, 255, 255});
    expect("hue just below 0", color_from_hsv(-1.0e-9, 1, 1), .{255, 0, 0, 255});
    expect("no saturation", color_from_hsv(77, 0, 0.5), .{128, 128, 128, 255});
    expect("saturation and value above 1", color_from_hsv(120, 2, 5), .{0, 255, 0, 255});
    expect("saturation below 0", color_from_hsv(120, -1, 1), .{255, 255, 255, 255});
    expect("value below 0", color_from_hsv(120, 1, -1), .{0, 0, 0, 255});
    expect("hue NaN", color_from_hsv(FLOAT32_NAN, 1, 1), .{255, 0, 0, 255});
    expect("hue infinity", color_from_hsv(FLOAT32_INFINITY, 1, 1), .{255, 0, 0, 255});
    expect("hue NaN with half saturation", color_from_hsv(FLOAT32_NAN, 0.5, 1), .{255, 128, 128, 255});
    expect("saturation NaN", color_from_hsv(120, FLOAT32_NAN, 1), .{255, 255, 255, 255});
    expect("value NaN", color_from_hsv(120, 1, FLOAT32_NAN), .{0, 0, 0, 255});

    for red: BYTES for green: BYTES for blue: BYTES {
        color := Color.{red, green, blue, 255};
        hsv_hue := color_to_hsv(color); hue, saturation, value := hsv_hue.x, hsv_hue.y, hsv_hue.z;
        require(hue >= 0 && hue < 360, "% has hue %", color, hue);
        expect("hue round trip", color_from_hsv(hue, saturation, value), color);
    }
    print("Hue\n");
}

to_raylib :: (color: Color) -> Raylib.Color {
    return .{color.r, color.g, color.b, color.a};
}

from_raylib :: (color: Raylib.Color) -> Color {
    return .{color.r, color.g, color.b, color.a};
}

expect_same_or_one_more :: (name: string, actual: Color, reference: Raylib.Color) {
    ours := u8.[actual.r, actual.g, actual.b, actual.a];
    theirs := u8.[reference.r, reference.g, reference.b, reference.a];
    for ours {
        difference := cast(s64) it - theirs[it_index];
        require(difference == 0 || difference == 1, "% gave %, raylib gave %", name, actual, from_raylib(reference));
        compared += 1;
        rounded_up += difference;
    }
}

report :: (name: string) {
    print("raylib %: % channels, % rounded up\n", name, compared, rounded_up);
    require(compared > 0, "% compared nothing", name);
    compared = 0;
    rounded_up = 0;
}

sweep_color :: (index: s64) -> Color {
    return .{BYTES[index % 11], BYTES[(index / 11) % 11], BYTES[(index / 121) % 11], BYTES[(index * 7 + index / 13) % 11]};
}

check_exact_raylib_calls :: () {
    for 0..1330 {
        color := sweep_color(it);
        other := sweep_color(it * 37 % 1331);
        same := Raylib.ColorIsEqual(to_raylib(color), to_raylib(other));
        require((color == other) == same && color_is_equal(color, other) == same, "equality of % and %", color, other);
        packed := cast,trunc(u32) Raylib.ColorToInt(to_raylib(color));
        require(color_to_int(color) == packed, "color_to_int of %", color);
        expect("GetColor", get_color(packed), from_raylib(Raylib.GetColor(packed)));

        channels := color_normalize(color);
        normalized := Raylib.ColorNormalize(to_raylib(color));
        require(channels.x == normalized.x && channels.y == normalized.y && channels.z == normalized.z &&
                channels.w == normalized.w, "color_normalize of %", color);

        hsv_hue := color_to_hsv(color); hue, saturation, value := hsv_hue.x, hsv_hue.y, hsv_hue.z;
        hsv := Raylib.ColorToHSV(to_raylib(color));
        expect_near("ColorToHSV hue", hue, hsv.x, 0.0001);
        expect_near("ColorToHSV saturation", saturation, hsv.y, 0);
        expect_near("ColorToHSV value", value, hsv.z, 0);
    }
    print("raylib equality, packing, Vector4 and HSV: 1331 colors\n");
}

check_rounded_raylib_calls :: () {
    for 0..1330 {
        color := sweep_color(it);
        for amount: AMOUNTS {
            expect_same_or_one_more("fade", fade(color, amount), Raylib.Fade(to_raylib(color), amount));
            expect_same_or_one_more("color_alpha", color_alpha(color, amount), Raylib.ColorAlpha(to_raylib(color), amount));
        }
    }
    report("Fade and ColorAlpha");

    for 0..1330 for amount: AMOUNTS {
        color := sweep_color(it);
        expect_same_or_one_more("color_brightness", color_brightness(color, amount), Raylib.ColorBrightness(to_raylib(color), amount));
    }
    report("ColorBrightness");

    for 0..1330 for amount: AMOUNTS {
        color := sweep_color(it);
        expect_same_or_one_more("color_contrast", color_contrast(color, amount), Raylib.ColorContrast(to_raylib(color), amount));
    }
    report("ColorContrast");

    for 0..1330 for other: 0..120 {
        color, tint := sweep_color(it), sweep_color(other * 11);
        expect_same_or_one_more("color_tint", color_tint(color, tint), Raylib.ColorTint(to_raylib(color), to_raylib(tint)));
    }
    report("ColorTint");

    for 0..1330 for amount: AMOUNTS {
        start, end := sweep_color(it), sweep_color(it * 37 % 1331);
        expect_same_or_one_more("color_lerp", color_lerp(start, end, amount), Raylib.ColorLerp(to_raylib(start), to_raylib(end), amount));
    }
    report("ColorLerp");

    for 0..1000 {
        unit := it / 1000.0;
        actual := color_from_normalized(.{unit, 1 - unit, unit * unit, unit / 2});
        expect_same_or_one_more("color_from_normalized", actual, Raylib.ColorFromNormalized(.{unit, 1 - unit, unit * unit, unit / 2}));
    }
    report("ColorFromNormalized");

    for hue: 0..720 for saturation: 0..4 for value: 0..4 {
        s, v := saturation / 4.0, value / 4.0;
        expect_same_or_one_more("color_from_hsv", color_from_hsv(xx hue, s, v), Raylib.ColorFromHSV(xx hue, s, v));
    }
    report("ColorFromHSV");
}

check_raylib_blend :: () {
    largest: s64;
    for 0..1330 for other: 0..120 {
        top, bottom, tint := sweep_color(it), sweep_color(other * 11), sweep_color(it + other * 5);
        bottom.a = 255;
        actual := color_alpha_blend(bottom, top, tint);
        reference := from_raylib(Raylib.ColorAlphaBlend(to_raylib(bottom), to_raylib(top), to_raylib(tint)));
        require(actual.a == 255 && reference.a == 255, "blend of % over % is not opaque", top, bottom);
        largest = max(largest, abs(cast(s64) actual.r - reference.r));
        largest = max(largest, abs(cast(s64) actual.g - reference.g));
        largest = max(largest, abs(cast(s64) actual.b - reference.b));
    }
    print("raylib ColorAlphaBlend: largest difference %\n", largest);
    require(largest <= 2, "blending over opaque colors differs from raylib by %", largest);
}

main :: () {
    check_equality();
    check_packing();
    check_adjustments();
    check_mixing();
    check_hue();
    check_exact_raylib_calls();
    check_rounded_raylib_calls();
    check_raylib_blend();
    print("PASS colors\n");
}
