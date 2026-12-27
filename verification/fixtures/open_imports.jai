#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib open imports";
START :: Vector2.{20, 30};
END :: Vector2.{50, 70};
BACKGROUND :: Color.{12, 18, 30, 255};

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

pixels :: (x: s64, y: s64) -> [3] u8 {
    if x >= 50 && x < 100 && y >= 70 && y < 75 return .[230, 41, 55];
    return .[BACKGROUND.r, BACKGROUND.g, BACKGROUND.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: open-imports.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(160, 120, TITLE);
    check(ok, error);
    started := get_time();

    path := END - START;
    distance := length(path);
    direction := normalize(path);
    corner := START + direction * distance;
    check(nearly_equal(corner, END), tprint("expected %, got %", END, corner));

    for 1..3 {
        begin_drawing();
        clear_background(BACKGROUND);
        ok, error = draw_rectangle(corner, Vector2.{distance, 5}, RED);
        check(ok, error);
        ok, error = end_drawing();
        check(ok, error);
    }
    check(get_time() > started, "the clock did not advance");
    file := tprint("%/open-imports.bmp", args[1]);
    check(capture.check_image(TITLE, file, 160, 120, pixels), file);
    close_window();
    print("PASS open imports\n");
}
