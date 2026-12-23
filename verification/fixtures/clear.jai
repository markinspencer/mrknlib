#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

present :: (color: mrknlib.Color) {
    push_allocator(temp);
    ok, error := mrknlib.present_clear(color);
    check(ok && !error, tprint("present_clear %", error));
}

main :: () {
    expected := expected_renderer();
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    title := sprint("mrknlib clear %", Win.GetCurrentProcessId());
    defer free(title);
    ok, error := mrknlib.open_window(title, 400, 240);
    check(ok, error);
    mrknlib.poll_events();

    present(.{red = 17, green = 83, blue = 211});
    check_renderer(expected, mrknlib.renderer_info());
    check(capture.check_clear(title, "blue.bmp", .[17, 83, 211]), "first frame");

    reset_temporary_storage();
    bytes := context.temporary_storage.size;
    memset(talloc(bytes), 0, bytes);
    print("Reused % bytes of temporary storage between frames.\n", bytes);
    mrknlib.poll_events();
    present(.{red = 229, green = 121, blue = 34});
    check_renderer(expected, mrknlib.renderer_info());
    check(capture.check_clear(title, "orange.bmp", .[229, 121, 34]), "second frame");

    mrknlib.close_window();
    check(!mrknlib.renderer_info().active, "renderer still active after closing window");
    ok, error = mrknlib.present_clear(.{red = 17, green = 83, blue = 211});
    check(!ok && contains(error, "window"), "drawing without a window");
    print("PASS % clears\n", renderer_protocol_backend(expected));
}
