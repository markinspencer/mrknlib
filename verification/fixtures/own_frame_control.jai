#import "Basic";
#import "Thread";
#import "mrknlib"()(CUSTOM_FRAME_CONTROL = true);
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";
capture :: #import,dir "capture";

TITLE :: "mrknlib own frame control";
WIDTH :: 320;
HEIGHT :: 200;
REST_MS :: 400;

shown: Picture;

check_shown :: (name: string) {
    in_window :: (x: s64, y: s64) -> [3] u8 {
        color := shown.pixels[y * shown.width + x];
        return .[color.r, color.g, color.b];
    }
    check(capture.check_image(TITLE, tprint("%/%.bmp", output, name), WIDTH, HEIGHT, in_window), name);
}

swap_and_check :: (name: string) {
    accept(#code swap_screen_buffer());
    start_picture(*shown, WIDTH, HEIGHT, BACKGROUND);
    copy_picture(*shown, expected, 0, 0);
    check_shown(name);
}

check_only_the_swap_shows :: () {
    start_frame();
    accept(#code draw_rectangle(20, 20, 60, 40, RED));
    paint(*expected, 20, 20, 60, 40, RED);
    accept(#code end_drawing());
    swap_and_check("swapped");

    start_frame();
    accept(#code draw_rectangle(100, 20, 60, 40, GOLD));
    paint(*expected, 100, 20, 60, 40, GOLD);
    accept(#code end_drawing());
    check_shown("ended-but-not-swapped");

    accept(#code begin_drawing());
    accept(#code draw_rectangle(100, 100, 60, 40, LIME));
    paint(*expected, 100, 100, 60, 40, LIME);
    accept(#code end_drawing());
    check_shown("ended-twice-but-not-swapped");
    swap_and_check("both-drawings");
    swap_and_check("swapped-again");

    start_frame();
    accept(#code draw_rectangle(200, 20, 60, 40, BLUE));
    paint(*expected, 200, 20, 60, 40, BLUE);
    swap_and_check("swapped-before-the-end");
    accept(#code end_drawing());
    swap_and_check("nothing-new-after-the-end");
}

check_no_waiting :: () {
    accept(#code set_window_state(.WINDOW_RESIZABLE));
    set_target_fps(2);
    before := get_time();
    for 1..10 {
        start_frame();
        accept(#code end_drawing());
        accept(#code swap_screen_buffer());
    }
    check(get_time() - before < 2, "set_target_fps must not slow down a loop of its own");
    check(get_frame_time() == 0 && get_fps() == 0, "the program measures its own frame time");
}

check_events :: () {
    accept(#code set_window_size(WIDTH + 20, HEIGHT));
    for 1..3 {
        start_frame();
        accept(#code end_drawing());
        accept(#code swap_screen_buffer());
        check(!is_window_resized(), "end_drawing and swap_screen_buffer must not read events");
    }
    deadline := Win.GetTickCount64() + 5000;
    while !is_window_resized() {
        poll_input_events();
        check(Win.GetTickCount64() < deadline, "wait for the new size");
    }
    accept(#code set_window_size(WIDTH, HEIGHT));
    poll_input_events();
}

window_handle: Win.HWND;

restore_later :: (thread: *Thread) -> s64 {
    sleep_milliseconds(REST_MS);
    Win.ShowWindow(window_handle, xx Win.SW_SHOWNOACTIVATE);
    return 0;
}

check_rest_while_minimized :: () {
    window_handle = Win.FindWindowA(null, TITLE);
    check(window_handle != null, "find the window of the fixture");
    Win.ShowWindow(window_handle, xx Win.SW_SHOWMINNOACTIVE);
    while !is_window_minimized() poll_input_events();
    start_frame();
    accept(#code draw_rectangle(0, 0, 50, 50, HIDDEN));
    accept(#code end_drawing());
    accept(#code swap_screen_buffer());

    outside: Thread;
    check(thread_init(*outside, restore_later), "start the second thread");
    defer thread_deinit(*outside);
    polls: s64;
    thread_start(*outside);
    while is_window_minimized() {
        poll_input_events();
        polls += 1;
    }
    check(polls < 100, tprint("poll_input_events must rest while the window is minimized, it ran % times", polls));
    start_frame();
    accept(#code draw_rectangle(40, 40, 50, 50, VIOLET));
    paint(*expected, 40, 40, 50, 50, VIOLET);
    accept(#code end_drawing());
    swap_and_check("restored");
}

check_open_mode :: () {
    start_frame();
    accept(#code begin_mode_2d(.{zoom = 1}));
    refuse("Frame discarded. Call end_mode_2d() before the frame ends.", #code end_drawing());
    accept(#code swap_screen_buffer());
    check_shown("discarded");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: own_frame_control.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_only_the_swap_shows();
    check_open_mode();
    check_no_waiting();
    check_events();
    check_rest_while_minimized();
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    array_free(expected.pixels);
    array_free(shown.pixels);
    print("PASS own frame control\n");
}
