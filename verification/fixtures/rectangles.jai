#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "present_clear.jai";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

off_center :: (x: s64, y: s64) -> [3] u8 {
    if x >= 37 && x <= 137 && y >= 29 && y <= 81 return .[232, 64, 31];
    return .[17, 83, 211];
}

overlap :: (x: s64, y: s64) -> [3] u8 {
    if x <= 57 && y <= 39 return .[245, 190, 41];
    if x >= 377 && y >= 203 return .[39, 161, 242];
    if x >= 225 && x <= 272 && y >= 136 && y <= 164 return .[95, 132, 135];
    if x >= 217 && x <= 342 && y >= 118 && y <= 179 return .[21, 180, 102];
    if x >= 144 && x <= 266 && y >= 76 && y <= 157 return .[232, 64, 31];
    return .[41, 28, 73];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: rectangles.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib rectangles %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    mrknlib.poll_input_events();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    check(w == 400 && h == 240, tprint("expected 400x240 logical units, got %x%", w, h));

    owner: mrknlib.FrameOwner;
    owner, error = mrknlib.begin_frame(.{17, 83, 211, 255});
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    mrknlib.draw_rectangle(37, 29, 101, 53, .{232, 64, 31, 255});
    nested, nested_error := mrknlib.begin_frame(.{});
    check(nested.status == .FAILED && nested_error.count > 0, "nested frame must report an error");
    ok, error = present_clear(.{});
    check(!ok && error.count > 0, "present_clear during a frame must report an error");
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    check(capture.check_image(title, tprint("%/off-center.bmp", args[1]), 400, 240, off_center), "off-center rectangle");

    mrknlib.poll_input_events();
    owner, error = mrknlib.begin_frame(.{41, 28, 73, 255});
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    mrknlib.draw_rectangle(-31, -13, 89, 53, .{245, 190, 41, 255});
    mrknlib.draw_rectangle(377, 203, 37, 68, .{39, 161, 242, 255});
    mrknlib.draw_rectangle(144, 76, 123, 82, .{232, 64, 31, 255});
    mrknlib.draw_rectangle(217, 118, 126, 62, .{21, 180, 102, 255});
    mrknlib.draw_rectangle(225, 136, 48, 29, .{243, 36, 201, 85});
    mrknlib.draw_rectangle(67, 141, 0, 29, .{255, 0, 255, 255});
    mrknlib.draw_rectangle(67, 141, 29, 0, .{255, 0, 255, 255});
    mrknlib.draw_rectangle(94, 195, -48, 21, .{255, 0, 255, 255});
    mrknlib.draw_rectangle(94, 195, 35, -21, .{255, 0, 255, 255});
    mrknlib.draw_rectangle(-124, 144, 24, 29, .{255, 0, 255, 255});
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    check(capture.check_image(title, tprint("%/overlap.bmp", args[1]), 400, 240, overlap), "clipping and draw order");

    mrknlib.poll_input_events();
    owner, error = mrknlib.begin_frame(.{66, 38, 108, 255});
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    check(capture.check_clear(title, tprint("%/empty.bmp", args[1]), .[66, 38, 108]), "empty frame");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active, "renderer still active after closing window");
    print("PASS % rectangles\n", renderer_protocol_backend(DRAWING_RENDERER));
}
