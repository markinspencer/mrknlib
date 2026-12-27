#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib Vulkan only";
WIDTH :: 160;
HEIGHT :: 120;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_unsupported :: (ok: bool, error: string, name: string, circumstance := "") {
    expected := unsupported(name, circumstance);
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

UNCLEARED :: "Call clear_background() after begin_texture_mode(). Keeping the earlier contents needs the Vulkan renderer.";
DEPTH :: "The depth of a render texture needs the Vulkan renderer. Direct3D 12 does not support it yet.";
FLOAT_TARGET :: "A render texture with UNCOMPRESSED_R16G16B16A16 needs the Vulkan renderer. Direct3D 12 does not support it yet.";
CANNOT_REPEAT :: "The source rectangle must lie inside the texture. Repeating a texture needs the Vulkan renderer.";

warnings: [..] string;

collect_warning :: (level: TraceLogLevel, message: string) {
    check(level == .WARNING, tprint("a message with the level %: %", level, message));
    array_add(*warnings, copy_string(message));
}

check_warnings :: (expected: .. string) {
    check(warnings.count == expected.count, tprint("% warnings instead of %: %", warnings.count, expected.count, warnings));
    for expected check(warnings[it_index] == it, tprint("warning % is '%', expected '%'", it_index, warnings[it_index], it));
    for warnings free(it);
    warnings.count = 0;
}

ANISOTROPIC :: " with an anisotropic filter";
MIRRORED :: " with a mirrored texture";

unsupported :: (name: string, circumstance := "") -> string {
    return tprint("%()% needs the Vulkan renderer. Direct3D 12 does not support it yet.", name, circumstance);
}

refuse_without_a_window :: () {
    ok, error := begin_scissor_mode(0, 0, 40, 40);
    check(!ok && error.count != 0, "a call without a window must be refused");
    check_warnings();
}

check_warnings_of_a_new_window :: () {
    refuse_without_a_window();
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    begin_drawing();
    for 1..2 begin_scissor_mode(0, 0, 40, 40);
    set_trace_log_level(.ERROR);
    begin_blend_mode(.ADDITIVE);
    set_trace_log_level(.INFO);
    end_drawing();
    close_window();
    check_warnings(unsupported("begin_scissor_mode"));
}

draw_into :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
    ok, error = draw_rectangle(0, 0, 20, 20, MAGENTA);
    check(!ok && error == UNCLEARED, error);
    ok, error = clear_background(LIME);
    check(ok, error);
    ok, error = end_texture_mode();
    check(ok, error);
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := DARKBLUE;
    if x >= 20 && x < 80 && y >= 20 && y < 60 color = GOLD;
    if x >= 60 && x < 140 && y >= 40 && y < 100 color = MAROON;
    if x >= 10 && x < 30 && y >= 90 && y < 110 color = LIME;
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: vulkan_only.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    set_trace_log_callback(collect_warning);
    refuse_without_a_window();
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    target:, error = load_render_texture(20, 20);
    check(is_render_texture_valid(target), error);
    bright:, error = load_render_texture(20, 20, .UNCOMPRESSED_R16G16B16A16);
    check(!bright.id && error == FLOAT_TARGET, error);
    old := Color.[.{1, 2, 3, 255}];
    texture:, error = load_texture_from_image(.{width = 1, height = 1, data = .{4, cast(*u8) old.data}});
    check(is_texture_valid(texture), error);
    ok, error = update_texture(texture, u8.[9, 9, 9, 9]);
    check_unsupported(ok, error, "update_texture");
    ok, error = gen_texture_mipmaps(*texture);
    check_unsupported(ok, error, "gen_texture_mipmaps");
    ok, error = set_texture_filter(texture, .ANISOTROPIC_4X);
    check_unsupported(ok, error, "set_texture_filter", ANISOTROPIC);
    ok, error = set_texture_wrap(texture, .MIRROR_REPEAT);
    check_unsupported(ok, error, "set_texture_wrap", MIRRORED);
    kept, read_error := load_image_from_texture(texture);
    check(!read_error && memcmp(kept.data.data, old.data, 4) == 0, "a refused update keeps the pixels");
    unload_image(kept);
    screen, unreadable := load_image_from_screen();
    check_unsupported(screen.data.count != 0, unreadable, "load_image_from_screen");
    ok, error = take_screenshot(tprint("%/screenshot.png", args[1]));
    check_unsupported(ok, error, "take_screenshot");
    for 1..3 {
        begin_drawing();
        clear_background(DARKBLUE);
        draw_rectangle(20, 20, 60, 40, GOLD);
        ok, error = begin_scissor_mode(0, 0, 40, 40);
        check_unsupported(ok, error, "begin_scissor_mode");
        ok, error = end_scissor_mode();
        check_unsupported(ok, error, "end_scissor_mode");
        ok, error = begin_blend_mode(.ADDITIVE);
        check_unsupported(ok, error, "begin_blend_mode");
        ok, error = end_blend_mode();
        check_unsupported(ok, error, "end_blend_mode");
        ok, error = set_blend_factors(.ONE, .ONE, .ADD);
        check_unsupported(ok, error, "set_blend_factors");
        ok, error = set_blend_factors_separate(.ONE, .ONE, .ONE, .ONE, .ADD, .ADD);
        check_unsupported(ok, error, "set_blend_factors_separate");
        draw_rectangle(60, 40, 80, 60, MAROON);
        draw_into(target);
        draw_texture(target.texture, 10, 90);
        ok, error = draw_texture(texture, .{0, 0, 2, 1}, .{0, 0});
        check(!ok && error == CANNOT_REPEAT, error);
        ok, error = draw_texture(target.depth, 0, 0);
        check(!ok && error == DEPTH, error);
        ok, error = end_drawing();
        check(ok, error);
    }
    file := tprint("%/vulkan_only.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    check_warnings(FLOAT_TARGET, unsupported("update_texture"), unsupported("gen_texture_mipmaps"),
                   unsupported("set_texture_filter", ANISOTROPIC), unsupported("set_texture_wrap", MIRRORED),
                   unsupported("load_image_from_screen"), unsupported("take_screenshot"),
                   unsupported("begin_scissor_mode"), unsupported("begin_blend_mode"),
                   unsupported("set_blend_factors"), unsupported("set_blend_factors_separate"), UNCLEARED, CANNOT_REPEAT, DEPTH);
    check_warnings_of_a_new_window();
    print("PASS Vulkan only\n");
}
