#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";
capture :: #import,dir "capture";

TITLE :: "mrknlib swap in a frame";
WIDTH :: 320;
HEIGHT :: 200;

swap_and_check :: (name: string) {
    accept(#code swap_screen_buffer());
    check_shown(name);
}

check_shown :: (name: string) {
    check(capture.check_image(TITLE, tprint("%/%.bmp", output, name), WIDTH, HEIGHT, expected_rgb), name);
    image, error := load_image_from_screen();
    check(!error && image.width == WIDTH && image.height == HEIGHT, error);
    defer unload_image(image);
    pixels: [] Color = .{WIDTH * HEIGHT, xx image.data.data};
    for pixels check(memcmp(*it, *expected.pixels[it_index], 3) == 0, tprint("%: load_image_from_screen differs at %", name, it_index));
}

continue_empty :: () {
    start_picture(*expected, WIDTH, HEIGHT, BLACK);
}

check_two_pictures_in_one_pass :: () {
    for pass: 0..2 {
        start_frame();
        accept(#code draw_rectangle(20 + 10 * pass, 20, 60, 40, RED));
        paint(*expected, 20 + 10 * pass, 20, 60, 40, RED);
        swap_and_check(tprint("first-of-pass-%", pass));

        continue_empty();
        accept(#code clear_background(DARKBLUE));
        accept(#code draw_rectangle(100, 100 + 10 * pass, 60, 40, GOLD));
        paint(*expected, 0, 0, WIDTH, HEIGHT, DARKBLUE);
        paint(*expected, 100, 100 + 10 * pass, 60, 40, GOLD);
        accept(#code end_drawing());
        check_shown(tprint("second-of-pass-%", pass));
    }
}

check_without_a_new_picture :: () {
    start_frame();
    accept(#code draw_rectangle(40, 40, 80, 80, LIME));
    paint(*expected, 40, 40, 80, 80, LIME);
    swap_and_check("shown-once");
    swap_and_check("swapped-again");
    accept(#code end_drawing());
    check_shown("end-with-nothing-new");
    swap_and_check("swapped-outside-a-frame");

    accept(#code begin_drawing());
    accept(#code swap_screen_buffer());
    continue_empty();
    check_shown("nothing-drawn-at-all");
    accept(#code clear_background(MAROON));
    accept(#code end_drawing());
    paint(*expected, 0, 0, WIDTH, HEIGHT, MAROON);
    check_shown("only-cleared-after-the-swap");
}

check_open_modes :: () {
    start_frame();
    accept(#code begin_mode_2d(.{offset = .{100, 0}, zoom = 2}));
    accept(#code begin_scissor_mode(110, 0, 200, 100));
    accept(#code begin_blend_mode(.ADDITIVE));
    accept(#code draw_rectangle(0, 10, 20, 20, RED));
    paint(*expected, 110, 20, 30, 40, Color.{247, 65, 94, 255});
    swap_and_check("open-modes-before");
    continue_empty();
    accept(#code draw_rectangle(0, 10, 20, 20, RED));
    accept(#code draw_rectangle(0, 40, 20, 20, GREEN));
    paint(*expected, 110, 20, 30, 40, RED);
    paint(*expected, 110, 80, 30, 20, GREEN);
    accept(#code end_blend_mode());
    accept(#code end_scissor_mode());
    accept(#code end_mode_2d());
    accept(#code end_drawing());
    check_shown("open-modes-after");

    start_frame();
    begin_view();
    draw_box(20, 20, 40, 40, 100, BLUE);
    paint(*expected, 20, 20, 40, 40, BLUE);
    swap_and_check("open-view-before");
    continue_empty();
    draw_box(20, 20, 80, 80, 200, ORANGE);
    paint(*expected, 20, 20, 80, 80, ORANGE);
    end_view();
    accept(#code end_drawing());
    check_shown("open-view-after");
}

check_open_stereo_mode :: () {
    config := VrStereoConfig.{view_offset = .[matrix_identity(), matrix_identity()]};
    for * config.projection it.* = matrix_ortho(-WIDTH / 4, WIDTH / 4, -HEIGHT / 2, HEIGHT / 2, 0.5, 1000);
    start_frame();
    accept(#code begin_vr_stereo_mode(config));
    accept(#code draw_rectangle(-60, 20, 40, 40, RED));
    for 0..1 paint(*expected, 20 + it * WIDTH / 2, 40, 40, 40, RED);
    swap_and_check("open-stereo-mode-before");
    continue_empty();
    accept(#code draw_rectangle(20, -60, 40, 40, GOLD));
    accept(#code end_vr_stereo_mode());
    for 0..1 paint(*expected, 100 + it * WIDTH / 2, 120, 40, 40, GOLD);
    accept(#code end_drawing());
    check_shown("open-stereo-mode-after");
}

check_textures :: () {
    target := new_target(60, 40);
    pixels := Color.[RED, RED];
    texture, error := load_texture_from_image(.{data = .{size_of(type_of(pixels)), xx *pixels}, width = 2, height = 1});
    check(!error, error);
    start_frame();
    begin_target(target, GRAY);
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 10, 10));
    accept(#code draw_texture(texture, .{100, 10}, 0, 20, WHITE));
    paint(*expected, 10, 10, 60, 40, GRAY);
    paint(*expected, 100, 10, 40, 20, RED);
    swap_and_check("textures-before");

    accept(#code begin_texture_mode(target));
    accept(#code draw_rectangle(0, 0, 20, 40, LIME));
    accept(#code end_texture_mode());
    pixels[1] = BLUE;
    accept(#code update_texture(texture, .{size_of(type_of(pixels)), xx *pixels}));
    accept(#code draw_texture(target.texture, 10, 10));
    accept(#code draw_texture(texture, .{100, 10}, 0, 20, WHITE));
    continue_empty();
    paint(*expected, 10, 10, 60, 40, GRAY);
    paint(*expected, 10, 10, 20, 40, LIME);
    paint(*expected, 100, 10, 20, 20, RED);
    paint(*expected, 120, 10, 20, 20, BLUE);
    accept(#code end_drawing());
    check_shown("textures-after");

    start_frame();
    paint(*expected, 0, 0, WIDTH, HEIGHT, DARKBLUE);
    accept(#code clear_background(DARKBLUE));
    swap_and_check("before-a-target-alone");
    begin_target(target, VIOLET);
    accept(#code end_texture_mode());
    accept(#code end_drawing());
    check_shown("a-target-alone");
    start_frame();
    accept(#code draw_texture(target.texture, 10, 10));
    paint(*expected, 10, 10, 60, 40, VIOLET);
    swap_and_check("the-target-was-drawn");
    accept(#code end_drawing());
    accept(#code unload_texture(texture));
    accept(#code unload_render_texture(target));
}

check_frame_time :: () {
    start_frame();
    wait_time(0.05);
    accept(#code swap_screen_buffer());
    accept(#code clear_background(DARKBLUE));
    wait_time(0.05);
    accept(#code end_drawing());
    check(get_frame_time() >= 0.1, "get_frame_time covers both pictures of a pass");
}

check_refusals :: () {
    owner, error := begin_frame(BLACK);
    check(owner.status == .READY, error);
    refuse("End this frame with end_frame(owner).", #code swap_screen_buffer());
    accept(#code cancel_frame(owner));
    target := new_target(20, 20);
    start_frame();
    accept(#code begin_texture_mode(target));
    refuse("Call end_texture_mode() before swap_screen_buffer().", #code swap_screen_buffer());
    accept(#code end_texture_mode());
    accept(#code begin_mode_2d(.{zoom = 1}));
    accept(#code swap_screen_buffer());
    refuse("Frame discarded. Call end_mode_2d() before the frame ends.", #code end_drawing());
    accept(#code unload_render_texture(target));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: swap_screen_buffer.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := swap_screen_buffer();
    check(!ok && error == "Call init_window() first.", error);
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_two_pictures_in_one_pass();
    check_without_a_new_picture();
    check_open_modes();
    check_open_stereo_mode();
    check_textures();
    check_frame_time();
    check_refusals();
    check_two_pictures_in_one_pass();
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    array_free(expected.pixels);
    print("PASS swap in a frame\n");
}
