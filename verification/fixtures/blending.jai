#import "Basic";
#import "Math";
#import "mrknlib";
effects :: #import "mrknlib/effects";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib blending";
WIDTH :: 320;
HEIGHT :: 200;
SOURCE :: Color.{180, 90, 45, 102};
WINDOW_BACKGROUND :: Color.{60, 100, 200, 255};
TARGET_CLEAR :: Color.{200, 80, 40, 153};
TARGET_STORED :: Color.{120, 48, 24, 153};
PANEL :: Color.{20, 30, 40, 255};
CELL :: 10;
COLUMNS :: 11;
ROWS :: 4;

Rule :: struct {
    source, destination: BlendFactor;
    equation: BlendEquation;
}

Case :: struct {
    mode: BlendMode;
    color, alpha: Rule;
}

cases: [..] Case;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

list_cases :: () {
    for BlendMode.[.ALPHA, .ADDITIVE, .MULTIPLIED, .ADD_COLORS, .SUBTRACT_COLORS, .ALPHA_PREMULTIPLY] array_add(*cases, .{mode = it});
    custom :: (rule: Rule) { array_add(*cases, .{.CUSTOM, rule, rule}); }
    for enum_values_as_enum(BlendFactor) custom(.{it, .ZERO, .ADD});
    for enum_values_as_enum(BlendFactor) custom(.{.ZERO, it, .ADD});
    for enum_values_as_enum(BlendEquation) custom(.{.ONE, .ONE, it});
    custom(.{.ZERO, .ZERO, .MIN});
    array_add(*cases, .{.CUSTOM_SEPARATE, .{.SRC_ALPHA, .ONE, .ADD}, .{.ZERO, .SRC_ALPHA, .ADD}});
    array_add(*cases, .{.CUSTOM_SEPARATE, .{.ZERO, .SRC_ALPHA, .ADD}, .{.ONE, .ZERO, .SUBTRACT}});
    check(cases.count == COLUMNS * ROWS, tprint("fill % cells with % cases", COLUMNS * ROWS, cases.count));
}

draw_cases :: (left: s32, top: s32) {
    for blend, index: cases {
        ok, error := true, "";
        color, alpha := blend.color, blend.alpha;
        if blend.mode == .CUSTOM ok, error = set_blend_factors(color.source, color.destination, color.equation);
        if blend.mode == .CUSTOM_SEPARATE {
            ok, error = set_blend_factors_separate(color.source, color.destination, alpha.source, alpha.destination, color.equation, alpha.equation);
        }
        check(ok, error);
        ok, error = begin_blend_mode(blend.mode);
        check(ok, error);
        ok, error = draw_rectangle(xx (left + (index % COLUMNS) * CELL), xx (top + (index / COLUMNS) * CELL), CELL, CELL, SOURCE);
        check(ok, error);
        ok, error = end_blend_mode();
        check(ok, error);
    }
}

draw_cases_into :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
    clear_background(TARGET_CLEAR);
    draw_cases(0, 0);
    ok, error = end_texture_mode();
    check(ok, error);
}

draw_lights :: (texture: Texture2D, small: RenderTexture2D) {
    begin_scissor_mode(150, 10, 150, 80);
    ok, error := begin_blend_mode(.ADDITIVE);
    check(ok, error);
    draw_circle(190, 40, 30, .{200, 0, 0, 255});
    draw_circle(220, 40, 30, .{0, 200, 0, 255});
    draw_circle(205, 65, 30, .{0, 0, 200, 255});
    draw_rectangle(240, 0, 200, 40, .{100, 0, 100, 255});

    ok, error = begin_blend_mode(.ALPHA);
    check_rejected(ok, error, "Call end_blend_mode() before starting another blend mode.");
    ok, error = begin_3d(.{position = .{0, 0, 5}});
    check_rejected(ok, error, "Call end_scissor_mode() before begin_3d().");
    end_scissor_mode();
    ok, error = begin_3d(.{position = .{0, 0, 5}});
    check_rejected(ok, error, "Call end_blend_mode() before begin_3d().");

    ok, error = begin_texture_mode(small);
    check(ok, error);
    clear_background(.{0, 100, 0, 255});
    draw_rectangle(0, 0, 10, 10, .{100, 0, 0, 255});
    begin_blend_mode(.ADDITIVE);
    draw_rectangle(5, 0, 10, 10, .{0, 0, 100, 255});
    ok, error = end_texture_mode();
    check_rejected(ok, error, "Call end_blend_mode() before end_texture_mode().");
    end_blend_mode();
    ok, error = end_texture_mode();
    check(ok, error);

    draw_texture(small.texture, .{150, 100}, 0, 2);
    draw_texture(texture, .{0, 0, 2, 1}, .{200, 100, 40, 20}, .{}, 0);
    begin_mode_2d(.{offset = .{250, 100}, zoom = 10});
    draw_rectangle(0, 0, 2, 2, .{10, 20, 30, 255});
    end_mode_2d();
    end_blend_mode();
    draw_rectangle(260, 110, 20, 20, .{10, 20, 30, 255});
}

clear_inside_a_blend :: () {
    begin_scissor_mode(150, 130, 60, 20);
    begin_blend_mode(.MULTIPLIED);
    ok, error := clear_background(.{90, 80, 70, 255});
    check(ok, error);
    draw_rectangle(180, 130, 30, 20, .{51, 102, 204, 255});
    end_blend_mode();
    end_scissor_mode();
}

keep_factors_of_an_open_mode :: () {
    set_blend_factors(.ONE, .ONE, .ADD);
    ok, error := begin_blend_mode(.CUSTOM);
    check(ok, error);
    ok, error = set_blend_factors(.ONE, .ZERO, .ADD);
    check(ok, error);
    draw_rectangle(230, 130, 20, 20, .{10, 20, 30, 0});
    end_blend_mode();
    ok, error = set_blend_factors(cast(BlendFactor) 2, .ZERO, .ADD);
    check_rejected(ok, error, "Use the values of BlendFactor and BlendEquation.");
    begin_blend_mode(.CUSTOM);
    draw_rectangle(250, 130, 20, 20, .{10, 20, 30, 0});
    end_blend_mode();
}

blend_an_effect :: () {
    begin_blend_mode(.ADDITIVE);
    ok, error := effects.begin_effect(.[0, 1, 0, 1]);
    check(ok, error);
    draw_rectangle(280, 130, 20, 20, .{100, 100, 100, 255});
    ok, error = effects.end_effect();
    check(ok, error);
    end_blend_mode();
}

factor :: (kind: BlendFactor, source: Vector4, destination: Vector4, channel: s64) -> float32 {
    alpha := channel == 3;
    if kind == {
        case .ZERO;                     return 0;
        case .ONE;                      return 1;
        case .SRC_COLOR;                return source.component[channel];
        case .ONE_MINUS_SRC_COLOR;      return 1 - source.component[channel];
        case .SRC_ALPHA;                return source.w;
        case .ONE_MINUS_SRC_ALPHA;      return 1 - source.w;
        case .DST_ALPHA;                return destination.w;
        case .ONE_MINUS_DST_ALPHA;      return 1 - destination.w;
        case .DST_COLOR;                return destination.component[channel];
        case .ONE_MINUS_DST_COLOR;      return 1 - destination.component[channel];
        case .SRC_ALPHA_SATURATE;       return ifx alpha then 1 else min(source.w, 1 - destination.w);
        case .CONSTANT_COLOR;           return 0;
        case .ONE_MINUS_CONSTANT_COLOR; return 1;
        case .CONSTANT_ALPHA;           return 0;
        case .ONE_MINUS_CONSTANT_ALPHA; return 1;
    }
    return 0;
}

combine :: (rule: Rule, source: Vector4, destination: Vector4, channel: s64) -> float32 {
    s, d := source.component[channel], destination.component[channel];
    if rule.equation == .MIN return min(s, d);
    if rule.equation == .MAX return max(s, d);
    s *= factor(rule.source, source, destination, channel);
    d *= factor(rule.destination, source, destination, channel);
    if rule.equation == .SUBTRACT return s - d;
    if rule.equation == .REVERSE_SUBTRACT return d - s;
    return s + d;
}

blended :: (blend: Case, background: Color) -> Color {
    source := Vector4.{SOURCE.r, SOURCE.g, SOURCE.b, SOURCE.a} / 255;
    destination := Vector4.{background.r, background.g, background.b, background.a} / 255;
    result: Vector4;
    for channel: 0..3 {
        s, d := source.component[channel], destination.component[channel];
        is_alpha := channel == 3;
        value: float32;
        if blend.mode == {
            case .ALPHA;             value = ifx is_alpha then s + d * (1 - s) else s * source.w + d * (1 - source.w);
            case .ADDITIVE;          value = ifx is_alpha then s + d else s * source.w + d;
            case .MULTIPLIED;        value = ifx is_alpha then d else s * d + d * (1 - source.w);
            case .ADD_COLORS;        value = s + d;
            case .SUBTRACT_COLORS;   value = ifx is_alpha then d else s - d;
            case .ALPHA_PREMULTIPLY; value = s + d * (1 - source.w);
            case;                    value = combine(ifx is_alpha then blend.alpha else blend.color, source, destination, channel);
        }
        result.component[channel] = clamp(value, 0, 1) * 255 + 0.5;
    }
    return .{xx result.x, xx result.y, xx result.z, xx result.w};
}

case_at :: (x: s64, y: s64) -> Case {
    return cases[(y / CELL) * COLUMNS + x / CELL];
}

light :: (x: float64, y: float64) -> Color {
    in_circle :: (cx: float64, cy: float64) -> bool #expand {
        return (x - cx) * (x - cx) + (y - cy) * (y - cy) < 30 * 30;
    }
    r, g, b: s64 = PANEL.r, PANEL.g, PANEL.b;
    if in_circle(190, 40) r += 200;
    if in_circle(220, 40) g += 200;
    if in_circle(205, 65) b += 200;
    if x >= 240 && y < 40 { r += 100; b += 100; }
    return .{xx r, xx g, xx min(b, 255), 255};
}

expected_color :: (x: s64, y: s64) -> Color {
    inside :: (left: s64, top: s64, width: s64, height: s64) -> bool #expand {
        return x >= left && y >= top && x < left + width && y < top + height;
    }
    if inside(10, 10, COLUMNS * CELL, ROWS * CELL) return blended(case_at(x - 10, y - 10), WINDOW_BACKGROUND);
    if inside(10, 60, COLUMNS * CELL, ROWS * CELL) {
        stored := blended(case_at(x - 10, y - 60), TARGET_STORED);
        return .{min(stored.r, stored.a), min(stored.g, stored.a), min(stored.b, stored.a), 255};
    }
    if inside(10, 110, COLUMNS * CELL, ROWS * CELL) {
        uncovered := 255 - blended(case_at(x - 10, y - 110), TARGET_STORED).a;
        return .{uncovered, uncovered, uncovered, 255};
    }
    if inside(150, 10, 150, 80) return light(cast(float64) x + 0.5, cast(float64) y + 0.5);
    if inside(150, 100, 10, 20) return .{120, 30, 40, 255};
    if inside(160, 100, 10, 20) return .{120, 30, 140, 255};
    if inside(170, 100, 10, 20) return .{20, 130, 140, 255};
    if inside(180, 100, 10, 20) return .{20, 130, 40, 255};
    if inside(200, 100, 20, 20) return .{120, 30, 40, 255};
    if inside(220, 100, 20, 20) return .{20, 80, 40, 255};
    if inside(260, 110, 20, 20) return .{10, 20, 30, 255};
    if inside(250, 100, 20, 20) return .{30, 50, 70, 255};
    if inside(180, 130, 30, 20) return .{18, 32, 56, 255};
    if inside(150, 130, 60, 20) return .{90, 80, 70, 255};
    if inside(230, 130, 20, 20) return .{30, 50, 70, 255};
    if inside(250, 130, 20, 20) return .{10, 20, 30, 255};
    if inside(280, 130, 20, 20) return .{20, 130, 40, 255};
    return PANEL;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := expected_color(x, y);
    return .[color.r, color.g, color.b];
}

reject_missing_factors :: () {
    begin_drawing();
    ok, error := begin_blend_mode(.CUSTOM);
    check_rejected(ok, error, "Call set_blend_factors() before begin_blend_mode(.CUSTOM).");
    ok, error = begin_blend_mode(.CUSTOM_SEPARATE);
    check_rejected(ok, error, "Call set_blend_factors_separate() before begin_blend_mode(.CUSTOM_SEPARATE).");
    ok, error = begin_blend_mode(cast(BlendMode) 8);
    check_rejected(ok, error, "Use the values of BlendMode.");
    ok, error = end_blend_mode();
    check_rejected(ok, error, "Call begin_blend_mode() before end_blend_mode().");
    end_drawing();
}

leave_blend_open :: () {
    begin_drawing();
    clear_background(MAGENTA);
    begin_blend_mode(.ADDITIVE);
    ok, error := end_drawing();
    check_rejected(ok, error, "Frame discarded. Call end_blend_mode() before the frame ends.");
}

count_draws_of_the_default_mode :: () {
    begin_drawing();
    draw_rectangle(0, 0, 10, 10, RED);
    begin_blend_mode(.ALPHA);
    draw_rectangle(10, 0, 10, 10, RED);
    end_blend_mode();
    draw_rectangle(20, 0, 10, 10, RED);
    ok, error := end_drawing();
    check(ok, error);
    check(frame_stats().native_draws == 1, tprint("the ALPHA mode must share the draw of the draws around it, got %", frame_stats()));
}

draw_scene :: (texture: Texture2D, target: RenderTexture2D, small: RenderTexture2D) {
    begin_drawing();
    clear_background(PANEL);
    draw_rectangle(10, 10, COLUMNS * CELL, ROWS * CELL, WINDOW_BACKGROUND);
    draw_cases(10, 10);
    draw_cases_into(target);
    draw_rectangle(10, 60, COLUMNS * CELL, ROWS * CELL, BLACK);
    draw_texture(target.texture, 10, 60, WHITE);
    draw_rectangle(10, 110, COLUMNS * CELL, ROWS * CELL, WHITE);
    draw_texture(target.texture, 10, 110, BLACK);
    draw_lights(texture, small);
    clear_inside_a_blend();
    keep_factors_of_an_open_mode();
    blend_an_effect();
    ok, error := end_drawing();
    check(ok, error);
}

show_in_a_new_window :: (file: string) {
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    pair := Color.[.{100, 0, 0, 255}, .{0, 100, 0, 128}];
    texture:, error = load_texture_from_image(.{data = .{8, cast(*u8) pair.data}, width = 2, height = 1});
    check(is_texture_valid(texture), error);
    target:, error = load_render_texture(COLUMNS * CELL, ROWS * CELL);
    check(is_render_texture_valid(target), error);
    small: RenderTexture2D;
    small, error = load_render_texture(20, 10);
    check(is_render_texture_valid(small), error);
    reject_missing_factors();
    count_draws_of_the_default_mode();
    for 1..3 {
        draw_scene(texture, target, small);
        leave_blend_open();
    }
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: blending.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := begin_blend_mode(.ALPHA);
    check_rejected(ok, error, "Call begin_drawing() before begin_blend_mode().");
    list_cases();
    show_in_a_new_window(tprint("%/blending.bmp", args[1]));
    show_in_a_new_window(tprint("%/blending-reopened.bmp", args[1]));
    print("PASS blending\n");
}
