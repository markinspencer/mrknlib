#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

main :: () {
    title := tprint("mrknlib clear %", Win.GetCurrentProcessId());
    ok, error := mrknlib.open_window(title, 400, 240);
    check(ok, error);
    mrknlib.poll_events();

    ok, error = mrknlib.present_clear(.{red = 17, green = 83, blue = 211});
    check(ok && !error, tprint("first clear %", error));
    info := mrknlib.renderer_info();
    check(begins_with(info, "Vulkan "), tprint("expected Vulkan renderer, got %", info));
    print("%\n", info);
    check(capture.check_clear(title, "blue.bmp", .[17, 83, 211]), "first frame");

    mrknlib.poll_events();
    ok, error = mrknlib.present_clear(.{red = 229, green = 121, blue = 34});
    check(ok && !error, tprint("second clear %", error));
    check(capture.check_clear(title, "orange.bmp", .[229, 121, 34]), "second frame");

    mrknlib.close_window();
    check(!mrknlib.renderer_info(), "renderer still active after closing window");
    ok, error = mrknlib.present_clear(.{red = 17, green = 83, blue = 211});
    check(!ok && contains(error, "window"), "drawing without a window");
    print("PASS Vulkan clears\n");
}
