#import "Basic";
#import "File";
#import "String";
files :: #import "File_Utilities";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";

FONT_PATH :: "assets/fonts/6x13.bdf";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    exit(1);
}

check_text :: (font: mrknlib.Font, name: string, text: string, width: s64,
               fallbacks: s64 = 0, scale: s32 = 1, height: s64 = 13, baselines: [] s64 = .[11]) {
    actual, error := mrknlib.measure_text_lines(font, text, xx (cast(s64) font.base_size * scale), 0);
    if error || actual.width != cast(float32) width || actual.height != cast(float32) height || actual.fallback_count != fallbacks ||
       actual.line_count != baselines.count || actual.line_height != cast(float32) (13 * cast(s64) scale + 2) {
        print("FAIL % at scale % expected % by %, baselines %, % fallbacks, got % %\n",
              name, scale, width, height, baselines, fallbacks, actual, error);
        exit(1);
    }

    for expected, line: baselines {
        y := actual.first_baseline + line * actual.line_height;
        check(y == cast(float32) expected, tprint("% line % expected baseline %, got %", name, line + 1, expected, y));
    }
    print("% at scale % measured % by %, baselines %, % fallbacks\n",
          name, scale, width, height, baselines, fallbacks);
}

reject_measurement :: (name: string, font: mrknlib.Font, scale: s32 = 1) {
    metrics, error := mrknlib.measure_text_lines(font, "A", xx (13 * scale), 0);
    check(error.count > 0 && !metrics.width && !metrics.height && !metrics.first_baseline &&
          !metrics.line_height && !metrics.line_count && !metrics.fallback_count,
          tprint("% returned % %", name, metrics, error));
    print("Rejected % (%)\n", name, error);
}

reject_file :: (name: string, path: string) {
    font, error := mrknlib.load_font(path);
    check(font.id == mrknlib.get_font_default().id && error.count > 0, tprint("% returned % %", name, font, error));
    print("Rejected % (%)\n", name, error);
}

change_advance :: (data: string, code: s64, digit: u8) {
    found, width := contains(data, tprint("ENCODING %\nSWIDTH 480 0\nDWIDTH ", code));
    check(found && begins_with(width, "6 0\n"), tprint("find advance for encoding %", code));
    width.data[0] = digit;
}

load_variant :: () -> mrknlib.Font {
    path := tprint("build/measure-%.bdf", Win.GetCurrentProcessId());
    check(!files.file_exists(path), "use a fresh output path");
    reject_file("missing font", path);
    reject_file("embedded null in path", tprint("%\0extra", FONT_PATH));

    data, ok := read_entire_file(FONT_PATH);
    check(ok && data.count > 20, "read font for variants");
    defer free(data);
    check(write_entire_file(path, data.data, data.count - 20), "truncate final glyph");
    reject_file("truncated final glyph", path);
    check(file_delete(path), "delete truncated font");

    change_advance(data, 32, #char "3");
    change_advance(data, 63, #char "5");
    change_advance(data, 233, #char "7");
    check(write_entire_file(path, data), "write variable advances");
    font, error := mrknlib.load_font(path);
    check(file_delete(path), "delete variable font");
    check(font.id != 0 && !error, tprint("load variable font %", error));
    return font;
}

check_utf8 :: (font: mrknlib.Font) {
    check_text(font, "space", " ", 3);
    check_text(font, "literal question mark", "?", 5);
    check_text(font, "supported accent", "é", 7);
    check_text(font, "missing snowman", "☃", 5, 1);
    check_text(font, "repeated supplementary glyph", "é🙂é🙂", 24, 2);
    check_text(font, "mixed lines", "☃é \n?☃é", 34, 2, scale = 2, height = 54, baselines = .[22, 50]);
    check_text(font, "truncated pair", "\xc3", 5, 1);
    check_text(font, "truncated triple", "\xe2\x82", 10, 2);
    check_text(font, "truncated slice", slice("🙂", 0, 3), 15, 3);
    check_text(font, "overlong newline", "\xc0\x8a", 10, 2);
    check_text(font, "overlong triple", "\xe0\x80\xaf", 15, 3);
    check_text(font, "overlong quad", "\xf0\x80\x80\xaf", 20, 4);
    check_text(font, "surrogate", "\xed\xa0\x80", 15, 3);
    check_text(font, "above U+10FFFF", "\xf4\x90\x80\x80", 20, 4);
    check_text(font, "invalid continuation", "\xe2(\xa1é", 23, 2);
    check_text(font, "resume at valid pair", "\xe2\x82é", 17, 2);
}

main :: () {
    reject_measurement("invalid handle", .{});
    check(!mrknlib.unload_font(.{}), "released invalid font");
    check(!mrknlib.is_font_valid(.{}) && mrknlib.is_font_valid(mrknlib.get_font_default()), "only the default font is valid at the start");

    font: mrknlib.Font;
    {
        push_allocator(temp);
        error: string;
        font, error = mrknlib.load_font(FONT_PATH);
        check(mrknlib.is_font_valid(font) && !error, tprint("load % %", FONT_PATH, error));
    }
    reset_temporary_storage();
    bytes := context.temporary_storage.size;
    memset(talloc(bytes), 0, bytes);
    print("Reused % temporary bytes\n", bytes);

    reject_measurement("zero scale", font, 0);
    reject_measurement("negative scale", font, -1);
    check_text(font, "empty", "", 0);
    check_text(font, "double size empty", "", 0, scale = 2, height = 26, baselines = .[22]);
    check_text(font, "trailing spaces", "A  ", 18);
    check_text(font, "embedded null", "A\0B", 18);
    sample :: "Café ?\nA B";
    check_text(font, "example", sample, 36, height = 28, baselines = .[11, 26]);
    check_text(font, "example", sample, 72, scale = 2, height = 54, baselines = .[22, 50]);
    check_text(font, "mixed breaks", "A\r\n\nAAA\r", 18, height = 58, baselines = .[11, 26, 41, 56]);
    check_text(font, "wide metrics", "A", 12884901882, scale = 2147483647,
               height = 27917287411, baselines = .[23622320117]);

    variant := load_variant();
    check_text(font, "original font still live", "é", 6);
    check_utf8(variant);
    check(mrknlib.unload_font(font), "release original font");
    reject_measurement("released font", font);
    check_text(variant, "surviving font", "é", 7);
    check(mrknlib.unload_font(variant), "release variant");

    replacement, error := mrknlib.load_font(FONT_PATH);
    check(replacement.id != 0 && !error, tprint("reload font %", error));
    reject_measurement("stale copy after reload", font);
    check(!mrknlib.is_font_valid(font) && !mrknlib.unload_font(font), "released stale font");
    check_text(replacement, "replacement", "é☃\xc3", 18, 2);
    check(mrknlib.unload_font(replacement), "release replacement");
    print("PASS text measurement\n");
}
