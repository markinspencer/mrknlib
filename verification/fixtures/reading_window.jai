#import "Basic";
#import "mrknlib";
File_Utilities :: #import "File_Utilities";
Win :: #import "Windows";
capture :: #import,dir "capture";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);

TITLE :: "mrknlib reading the window";
WIDTH :: 320;
HEIGHT :: 200;
SEE_THROUGH :: Color.{40, 60, 90, 100};

output: string;
stamp: RenderTexture2D;
seen: Image;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

path :: (name: string) -> string {
    return tprint("%/%", output, name);
}

exists :: (name: string) -> bool {
    return File_Utilities.file_exists(path(name));
}

box_color :: (step: s64) -> Color {
    return .{xx (20 * step), 230, 10, 255};
}

draw_picture :: (step: s64) {
    clear_background(SEE_THROUGH);
    draw_rectangle(10, 5, 60, 30, box_color(step));
    begin_texture_mode(stamp);
    clear_background(MAROON);
    draw_rectangle(0, 0, 20, 5, GOLD);
    end_texture_mode();
    draw_texture(stamp.texture, get_screen_width() - 20, 15);
}

picture :: (x: s64, y: s64, width: s64, step: s64) -> Color {
    if x >= 10 && x < 70 && y >= 5 && y < 35 return box_color(step);
    if x >= width - 20 && y >= 15 && y < 20 return GOLD;
    if x >= width - 20 && y >= 20 && y < 45 return MAROON;
    return SEE_THROUGH;
}

show_picture :: (step: s64) {
    begin_drawing();
    draw_picture(step);
    ok, error := end_drawing();
    check(ok, tprint("show picture %: %", step, error));
}

pixel_of :: (image: Image, x: s64, y: s64) -> Color {
    return (cast(*Color) image.data.data)[y * image.width + x];
}

read_window :: (action: string) -> Image {
    image, error := load_image_from_screen();
    check(!error, tprint("%: %", action, error));
    check(image.format == .UNCOMPRESSED_R8G8B8A8 && image.mipmaps == 1, tprint("%: wrong format", action));
    return image;
}

expect_picture :: (action: string, width: s32, height: s32, step: s64) {
    image := read_window(action);
    defer unload_image(image);
    check(image.width == width && image.height == height, tprint("%: got %x%", action, image.width, image.height));
    for y: 0..cast(s64) height - 1 for x: 0..cast(s64) width - 1 {
        expected := picture(x, y, width, step);
        expected.a = 255;
        color := pixel_of(image, x, y);
        same := color.r == expected.r && color.g == expected.g && color.b == expected.b && color.a == expected.a;
        check(same, tprint("%: pixel (%, %) is % instead of %", action, x, y, color, expected));
    }
    print("ok %\n", action);
}

expect_error :: (action: string, wanted: string) {
    image, error := load_image_from_screen();
    check(!image.data && error == wanted, tprint("%: reading gives '%'", action, error));
    ok:, error = take_screenshot(path("refused.png"));
    check(!ok && error == wanted && !exists("refused.png"), tprint("%: the screenshot gives '%'", action, error));
    print("ok %\n", action);
}

seen_color :: (x: s64, y: s64) -> [3] u8 {
    color := pixel_of(seen, x, y);
    return .[color.r, color.g, color.b];
}

expect_same_as_window :: (name: string) {
    seen = read_window(name);
    defer unload_image(seen);
    check(capture.check_image(TITLE, path(tprint("window-%.bmp", name)), seen.width, seen.height, seen_color), name);

    for extension: string.["png", "bmp"] {
        file := tprint("%.%", name, extension);
        ok, error := take_screenshot(path(file));
        check(ok, error);
        saved, unreadable := load_image(path(file));
        check(!unreadable, unreadable);
        defer unload_image(saved);
        converted, unusable := image_format(*saved, .UNCOMPRESSED_R8G8B8A8);
        check(converted, unusable);
        check(saved.width == seen.width && saved.height == seen.height, tprint("% has another size", file));
        for y: 0..cast(s64) seen.height - 1 for x: 0..cast(s64) seen.width - 1 {
            a, b := pixel_of(saved, x, y), pixel_of(seen, x, y);
            check(a.r == b.r && a.g == b.g && a.b == b.b && a.a == 255, tprint("% differs at (%, %)", file, x, y));
        }
    }
    print("ok % equals the window\n", name);
}

check_open_frame :: () {
    begin_drawing();
    draw_picture(2);
    expect_picture("inside a frame the last finished one", WIDTH, HEIGHT, 1);
    ok, error := end_drawing();
    check(ok, error);
    expect_picture("the frame after its end", WIDTH, HEIGHT, 2);
}

check_dropped_frames :: () {
    owner, error := begin_frame(BLACK);
    check(owner.status == .READY, error);
    draw_picture(3);
    cancel_frame(owner);
    expect_picture("after a canceled frame", WIDTH, HEIGHT, 2);

    begin_drawing();
    draw_picture(4);
    begin_mode_2d(.{});
    ok := end_drawing();
    check(!ok, "a frame with an open camera must be discarded");
    expect_picture("after a discarded frame", WIDTH, HEIGHT, 2);
}

wait_for_size :: (action: string, reached: () -> bool) {
    deadline := Win.GetTickCount64() + 5000;
    while !reached() {
        poll_input_events();
        check(Win.GetTickCount64() < deadline, action);
        sleep_milliseconds(1);
    }
}

check_sizes :: () {
    set_window_size(410, 260);
    wait_for_size("resize", () -> bool { return get_render_width() == 410 && get_render_height() == 260; });
    expect_picture("resized before the next frame", WIDTH, HEIGHT, 2);
    show_picture(5);
    expect_picture("resized", 410, 260, 5);
    expect_same_as_window("resized");

    toggle_fullscreen();
    wait_for_size("fullscreen", () -> bool { return get_render_width() == get_monitor_width(get_current_monitor()); });
    show_picture(6);
    expect_picture("fullscreen", get_render_width(), get_render_height(), 6);
    toggle_fullscreen();
    wait_for_size("leave fullscreen", () -> bool { return get_render_width() == 410 && get_render_height() == 260; });
    show_picture(7);
    expect_picture("after fullscreen", 410, 260, 7);
}

check_minimized :: () {
    window := cast(Win.HWND) get_window_handle();
    Win.ShowWindow(window, xx Win.SW_SHOWMINNOACTIVE);
    wait_for_size("minimize", is_window_minimized);
    show_picture(8);
    expect_picture("minimized", 410, 260, 7);
    Win.ShowWindow(window, xx Win.SW_SHOWNOACTIVATE);
    wait_for_size("restore", () -> bool { return !is_window_minimized(); });
}

check_covered :: () {
    place: Win.RECT;
    window := cast(Win.HWND) get_window_handle();
    Win.GetWindowRect(window, *place);
    style := Win.WS_EX_TOPMOST | Win.WS_EX_NOACTIVATE | Win.WS_EX_TOOLWINDOW;
    cover := Win.CreateWindowExA(xx style, "EDIT", "mrknlib cover", xx (Win.WS_POPUP | Win.WS_VISIBLE), place.left, place.top,
                                 place.right - place.left, place.bottom - place.top, null, null, null, null);
    check(cover != null, "open the covering window");
    middle := Win.POINT.{(place.left + place.right) / 2, (place.top + place.bottom) / 2};
    check(Win.WindowFromPoint(middle) != window, "cover the window");
    show_picture(9);
    expect_picture("covered", 410, 260, 9);
    Win.DestroyWindow(cover);
}

check_renderer_restart :: () {
    error := graphics.backend.shutdown();
    check(!error, error);
    expect_error("the renderer stopped", "The renderer had to restart after an error, so the last picture is gone. Read it after the next end_drawing().");
    begin_drawing();
    clear_background(LIME);
    ok:, error = end_drawing();
    check(ok, error);
    expect_same_as_window("restarted");
}

check_files :: () {
    check(set_working_directory(".."), "change the working directory");
    ok, error := take_screenshot("relative.png");
    check(ok && exists("relative.png"), tprint("a relative name belongs to the folder of init_window %", error));
    for name: string.["picture.xyz", "picture", ""] {
        ok, error = take_screenshot(name);
        check(!ok && error, tprint("'%' must be refused", name));
        check(!name || !exists(name), tprint("'%' must not appear", name));
    }
    print("ok files\n");
}

check_3d :: () {
    begin_drawing();
    clear_background(DARKBLUE);
    begin_mode_3d(.{position = .{4, 2, 1}, target = .{0, 2, 1}, fovy = 90});
    draw_triangle_3d(.{0, 0, 3}, .{0, 0, -1}, .{0, 5, 1}, ORANGE);
    end_mode_3d();
    ok, error := end_drawing();
    check(ok, error);
    image := read_window("3D");
    defer unload_image(image);
    middle, corner := pixel_of(image, image.width / 2, image.height / 2), pixel_of(image, 0, 0);
    check(middle.r == ORANGE.r && middle.b == ORANGE.b && corner.b == DARKBLUE.b, tprint("3D: % %", middle, corner));
    expect_same_as_window("3d");
}

open_window :: (width: s32, height: s32) {
    ok, error := init_window(width, height, TITLE);
    check(ok, error);
    check(set_clip_planes(1, 8), "set clip planes");
    set_exit_key(.NULL);
    expect_error("open without a frame", "The window has not shown a frame yet. Read it after the first end_drawing().");
    stamp, error = load_render_texture(20, 30);
    check(is_render_texture_valid(stamp), error);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: reading_window.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(set_working_directory(output), "work in the output directory");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    set_config_flags(.WINDOW_ALWAYS_RUN);

    expect_error("no window", "Call init_window() first.");
    open_window(WIDTH, HEIGHT);
    show_picture(1);
    expect_picture("the first frame", WIDTH, HEIGHT, 1);
    expect_same_as_window("first");
    check_open_frame();
    check_dropped_frames();
    check_sizes();
    check_minimized();
    check_covered();
    check_3d();
    check_files();
    check_renderer_restart();

    close_window();
    expect_error("closed", "Call init_window() first.");
    open_window(150, 90);
    show_picture(10);
    expect_picture("the next window", 150, 90, 10);
    close_window();
    print("PASS reading the window\n");
}
