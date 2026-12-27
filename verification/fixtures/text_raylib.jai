#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
Raylib :: #import "Extensions/Raylib";
capture :: #import,dir "capture";

TITLE :: "mrknlib text like raylib";
WIDTH :: 640;
HEIGHT :: 400;
INK :: Color.{255, 203, 0, 255};
PAPER :: Color.{0, 82, 172, 255};

TEXTS :: string.[
    "A", "GAME PAUSED", "Score 120   Lives 3", " !\"#$%&'()*+,-./0123456789:;<=>?", "@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`",
    "abcdefghijklmnopqrstuvwxyz{|}~\x7f", "\xc2\xa0¡¢£¤¥¦§¨©ª«¬\xc2\xad®¯°±²³´µ¶·¸¹º»¼½¾¿",
    "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖ×ØÙÚÛÜÝÞß", "àáâãäåæçèéêëìíîïðñòóôõö÷øùúûüýþÿ", "snow ☃ man \xff end",
    "A\xcc\x81", "A\xcc\x81BC", "A\xcc\x81\nA", "A\nA\xcc\x81", "A\xcc\x80\n", "\xcc\x81", "e\xcc\x81\xcc\x88 o\xcc\x82\n\xcc\x83",
    "tab\tstop", "iiiiiiiiiiiiiiii\nWWWW", "WWWWWWWW\niiiiiiiiii", "one\n\nthree\n", "\n", "  ", "",
];
SIZES :: s32.[-7, 0, 1, 5, 9, 10, 11, 13, 19, 20, 25, 26, 30, 32, 33, 40, 64, 100, 333];
SPACINGS :: float32.[0, 1, 2, 2.5, -1];
FONT_FILE :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
FONT_SIZES :: s32.[26, 32, SMALLEST_SIZE];
SMALLEST_SIZE :: 5;
LETTERS :: 191;
COMBINING_MARKS :: 0x70;

Line :: struct {
    text: string;
    x, y, size: s32;
}

LINES :: Line.[
    .{TEXTS[3], 5, 4, 10}, .{TEXTS[4], 5, 18, 10}, .{TEXTS[5], 5, 32, 10}, .{TEXTS[6], 5, 46, 10},
    .{TEXTS[7], 5, 60, 10}, .{TEXTS[8], 5, 74, 10}, .{TEXTS[9], 320, 4, 9}, .{"up\n\tand down", 320, 20, 10},
    .{TEXTS[3], 5, 92, 20}, .{TEXTS[4], 5, 116, 20}, .{TEXTS[5], 5, 140, 20}, .{TEXTS[8], 5, 164, 20},
    .{"Score 120\nLives ☃3", 5, 190, 40}, .{TEXTS[1], 300, 200, 40}, .{"Å?", 300, 250, 100},
];

expected: [] Color;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

compare_widths :: () {
    count := 0;
    for text: TEXTS for size: SIZES {
        ours, theirs := measure_text(text, size), Raylib.MeasureText(temp_c_string(text), size);
        check(ours == theirs, tprint("measure_text of \"%\" at %: expected %, got %", text, size, theirs, ours));
        count += 1;
    }
    print("MeasureText: % equal\n", count);
}

compare_areas :: (name: string, font: Font, reference: Raylib.Font) {
    count := 0;
    for text: TEXTS for size: SIZES if size > 0 for spacing: SPACINGS {
        for font_size: float32.[xx size, xx size + 0.3] {
            ours, theirs := measure_text(font, text, font_size, spacing), Raylib.MeasureTextEx(reference, temp_c_string(text), font_size, spacing);
            check(ours.x == theirs.x && abs(ours.y - theirs.y) < 0.001,
                  tprint("% measures \"%\" at % with spacing %: expected %, got %", name, text, font_size, spacing, theirs, ours));
            count += 1;
        }
    }
    print("MeasureTextEx with %: % equal\n", name, count);
}

compare_file :: (font_size: s32) {
    codepoints: [LETTERS + COMBINING_MARKS] s32;
    for *code, index: codepoints {
        code.* = xx (ifx index < 95 then 32 + index else ifx index < LETTERS then 160 + index - 95 else 0x300 + index - LETTERS);
    }
    font, error := load_font(FONT_FILE, font_size);
    check(!error, error);
    defer unload_font(font);
    reference := Raylib.LoadFontEx(FONT_FILE, font_size, codepoints.data, xx codepoints.count);
    defer Raylib.UnloadFont(reference);
    check(Raylib.IsFontValid(reference) && reference.baseSize == font_size, "raylib could not load the font file");
    compare_areas(tprint("Noto Sans at %", font_size), font, reference);
}

check_letters_without_advance :: () {
    font, error := load_font(FONT_FILE, SMALLEST_SIZE);
    check(!error, error);
    defer unload_font(font);
    width := measure_text(font, "iii", 20, 0).x;
    check(width == 12, tprint("width of three letters without advance: expected 12, got %", width));
    metrics: TextMetrics;
    metrics, error = measure_text_lines(font, "iii", 20, 2);
    check(!error && metrics.width == 16, tprint("drawn width of three letters without advance: expected 16, got %", metrics.width));
}

draw_with_raylib :: () {
    target := Raylib.LoadRenderTexture(WIDTH, HEIGHT);
    defer Raylib.UnloadRenderTexture(target);
    Raylib.BeginTextureMode(target);
    Raylib.ClearBackground(.{PAPER.r, PAPER.g, PAPER.b, PAPER.a});
    for LINES Raylib.DrawText(temp_c_string(it.text), it.x, it.y, it.size, .{INK.r, INK.g, INK.b, INK.a});
    Raylib.EndTextureMode();

    image := Raylib.LoadImageFromTexture(target.texture);
    defer Raylib.UnloadImage(image);
    check(image.data != null && image.width == WIDTH && image.height == HEIGHT, "read raylib's picture");
    expected = NewArray(WIDTH * HEIGHT, Color);
    for y: 0..HEIGHT - 1 {
        row := cast(*Color) image.data + (HEIGHT - 1 - y) * WIDTH;
        memcpy(*expected[y * WIDTH], row, WIDTH * size_of(Color));
    }
}

pixels :: (x: s64, y: s64) -> [3] u8 {
    color := expected[y * WIDTH + x];
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: text-raylib.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    Raylib.SetTraceLogLevel(xx Raylib.LOG_WARNING);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(WIDTH, HEIGHT, "raylib reference");
    check(Raylib.IsWindowReady(), "open raylib's hidden window");
    compare_widths();
    compare_areas("the default font", get_font_default(), Raylib.GetFontDefault());
    for FONT_SIZES compare_file(it);
    check_letters_without_advance();
    draw_with_raylib();

    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    for 1..3 {
        begin_drawing();
        clear_background(PAPER);
        for LINES {
            ok, error = draw_text(it.text, it.x, it.y, it.size, INK);
            check(ok, error);
        }
        ok, error = end_drawing();
        check(ok, error);
    }
    file := tprint("%/text-raylib.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, pixels), file);
    close_window();
    print("PASS text like raylib\n");
}
