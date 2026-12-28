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

SHADER :: "draw_mesh() with a shader in the material needs the Vulkan renderer. Direct3D 12 does not support it yet.";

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

refuse_shader :: () {
    mesh, error := gen_mesh_cube(1, 1, 1);
    check(!error, error);
    ok:, error = begin_mode_3d(.{position = .{0, 0, 10}, up = .{0, 1, 0}, fovy = 45});
    check(ok, error);
    ok, error = draw_mesh(mesh, .{shader = .{id = 1}}, .{});
    check(!ok && error == SHADER, tprint("expected the error '%', got '%'", SHADER, error));
    ok, error = end_mode_3d();
    check(ok, error);
    ok, error = unload_mesh(mesh);
    check(ok, error);
}

check_warnings_of_a_new_window :: (level: TraceLogLevel, expected: .. string) {
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    set_trace_log_level(level);
    begin_drawing();
    for 1..2 refuse_shader();
    end_drawing();
    set_trace_log_level(.INFO);
    close_window();
    check_warnings(..expected);
}

draw_into :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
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
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    target:, error = load_render_texture(20, 20);
    check(is_render_texture_valid(target), error);
    for 1..3 {
        begin_drawing();
        clear_background(DARKBLUE);
        draw_rectangle(20, 20, 60, 40, GOLD);
        refuse_shader();
        draw_rectangle(60, 40, 80, 60, MAROON);
        draw_into(target);
        draw_texture(target.texture, 10, 90);
        ok, error = end_drawing();
        check(ok, error);
    }
    file := tprint("%/vulkan_only.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    check_warnings(SHADER);
    check_warnings_of_a_new_window(.INFO, SHADER);
    check_warnings_of_a_new_window(.ERROR);
    print("PASS Vulkan only\n");
}
