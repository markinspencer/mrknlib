#import "Basic"()(MEMORY_DEBUGGER = true);
#import "String";
#import "mrknlib";
SDL :: #import "Extensions/SDL3";
File :: #import "File";
Temporary :: #import "Extensions/File";
Environment :: #import "Windows";

BITMAP_FONT_FILE :: "verification/fixtures/default_font/override.bdf";
OUTLINE_FONT_FILE :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
FOUR_SAMPLES :: "RIFF\x2c\0\0\0WAVEfmt \x10\0\0\0\x01\0\x01\0\x40\x1f\0\0\x80\x3e\0\0\x02\0\x10\0data\x08\0\0\0\0\x80\xff\xff\0\0\xff\x7f";
TEXT :: "A?A ?";
MEBIBYTE :: 1024 * 1024;

folder: Temporary.Temp_Dir;
sdl_allocations: s64;
sdl_malloc: SDL.SDL_malloc_func;
sdl_calloc: SDL.SDL_calloc_func;
sdl_realloc: SDL.SDL_realloc_func;
sdl_free: SDL.SDL_free_func;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

live_allocations :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}

count_sdl_allocations :: () {
    count_malloc :: (size: u64) -> *void #c_call {
        sdl_allocations += 1;
        return sdl_malloc(size);
    }
    count_calloc :: (count: u64, size: u64) -> *void #c_call {
        sdl_allocations += 1;
        return sdl_calloc(count, size);
    }
    count_realloc :: (memory: *void, size: u64) -> *void #c_call {
        if !memory sdl_allocations += 1;
        return sdl_realloc(memory, size);
    }
    count_free :: (memory: *void) #c_call {
        sdl_allocations -= 1;
        sdl_free(memory);
    }
    SDL.SDL_GetOriginalMemoryFunctions(*sdl_malloc, *sdl_calloc, *sdl_realloc, *sdl_free);
    counted := SDL.SDL_SetMemoryFunctions(count_malloc, count_calloc, count_realloc, count_free);
    require(counted, "SDL did not take the counting functions");
}

let_sdl_prepare_files :: () {
    load_font(tprint("%/missing.font", folder.path));
    font, error := load_font(BITMAP_FONT_FILE);
    require(!error, error);
    unload_font(font);
}

live_with_sdl :: () -> s64 {
    return live_allocations() + sdl_allocations;
}

read :: (path: string) -> string {
    content, ok := File.read_entire_file(path);
    require(ok, "the fixture could not read %", path);
    return content;
}

place :: (name: string, content: string) -> string {
    path := tprint("%/%", folder.path, name);
    require(File.write_entire_file(path, content), "the fixture could not write %", path);
    return path;
}

expect_named :: (label: string, path: string, error: string, reason := "") {
    says_why := !reason || contains(error, reason);
    require(contains(error, path) && says_why, "% gives \"%\" without the file or \"%\"", label, error, reason);
}

expect_refused_font :: (label: string, content: string, reason := "", codepoints: [] s32 = .[]) {
    path := place("damaged.font", content);
    before := live_with_sdl();
    font, error := load_font(path, 18, codepoints);
    expect_named(label, path, error, reason);
    require(font.id == get_font_default().id, "% gives the font %", label, font);
    after := live_with_sdl();
    require(after == before, "% leaves % allocations", label, after - before);
}

expect_refused_sound :: (label: string, content: string, reason := "") {
    path := place("damaged.wav", content);
    before := live_allocations();
    sound, error := load_sound(path);
    expect_named(label, path, error, reason);
    require(!is_sound_valid(sound) && !sound.frame_count, "% gives the sound %", label, sound);
    after := live_allocations();
    require(after == before, "% leaves % allocations", label, after - before);
}

loaded_width :: (label: string, content: string, font_size: s64) -> width: float32, error: string {
    path := place("whole.font", content);
    before := live_with_sdl();
    font, error := load_font(path, font_size);
    width: float32;
    if error expect_named(label, path, error);
    else {
        width = measure_text(font, TEXT, xx font.base_size, 0).x;
        require(unload_font(font), "% did not unload", label);
    }
    after := live_with_sdl();
    require(after == before, "% leaves % allocations", label, after - before);
    return width, error;
}

filled_up :: (content: string, size: s64) -> string {
    result := alloc_string(size);
    memset(result.data, #char "\n", result.count);
    memcpy(result.data, content.data, content.count);
    return result;
}

check_bitmap_fonts :: () {
    ADVANCE :: 5;
    whole := read(BITMAP_FONT_FILE);
    defer free(whole);
    width, error := loaded_width("a BDF file", whole, 18);
    require(!error && width == TEXT.count * ADVANCE, "a BDF file is % wide: %", width, error);

    needed := trim_right(whole).count;
    for 0..needed - 1 {
        expect_refused_font(tprint("a BDF file cut to % of % bytes", it, needed), slice(whole, 0, it));
        reset_temporary_storage();
    }
    too_long := filled_up(whole, 32 * MEBIBYTE + 1);
    defer free(too_long);
    expect_refused_font("a BDF file above 32 MiB", too_long, "32 MiB");
    print("BDF files\n");
}

put_big_endian :: (bytes: string, at: s64, value: s64, size: s64) {
    for 0..size - 1 bytes[at + it] = cast,trunc(u8) (value >> (8 * (size - 1 - it)));
}

get_big_endian :: (bytes: string, at: s64, size: s64) -> s64 {
    value := 0;
    for 0..size - 1 value = (value << 8) | bytes[at + it];
    return value;
}

table_record :: (font: string, name: string) -> s64 {
    TABLE_COUNT_AT :: 4;
    FIRST_RECORD :: 12;
    RECORD_SIZE :: 16;
    for 0..get_big_endian(font, TABLE_COUNT_AT, 2) - 1 {
        record := FIRST_RECORD + RECORD_SIZE * it;
        if slice(font, record, 4) == name return record;
    }
    require(false, "the font has no table %", name);
    return 0;
}

with_broken_outlines :: (font: string) -> string {
    result := copy_string(font);
    record := table_record(font, "glyf");
    start, size := get_big_endian(font, record + 8, 4), get_big_endian(font, record + 12, 4);
    memset(result.data + start + size / 2, 0xff, size / 4);
    return result;
}

with_group_above_unicode :: (font: string) -> string {
    MANY_TO_ONE :: u32.[
        0x0000_0001, 0x0003_000a, 0x0000_000c,
        0x000d_0000, 40, 0, 2,
        0x20, 0x7f, 3,
        0x11_0000, 0xffff_ffff, 3
    ];
    start := align_forward(font.count, 4);
    result := alloc_string(start + MANY_TO_ONE.count * size_of(u32));
    memset(result.data, 0, result.count);
    memcpy(result.data, font.data, font.count);
    for MANY_TO_ONE put_big_endian(result, start + it_index * size_of(u32), it, size_of(u32));
    record := table_record(font, "cmap");
    put_big_endian(result, record + 8, start, 4);
    put_big_endian(result, record + 12, result.count - start, 4);
    return result;
}

with_widths_at_the_end :: (font: string) -> string {
    record := table_record(font, "hmtx");
    from, size := get_big_endian(font, record + 8, 4), get_big_endian(font, record + 12, 4);
    start := align_forward(font.count, 4);
    result := alloc_string(start + size);
    memset(result.data, 0, result.count);
    memcpy(result.data, font.data, font.count);
    memcpy(result.data + start, font.data + from, size);
    put_big_endian(result, record + 8, start, 4);
    return result;
}

check_outline_fonts :: () {
    whole := read(OUTLINE_FONT_FILE);
    defer free(whole);
    expected, whole_error := loaded_width("a TrueType file", whole, 18);
    require(!whole_error && expected > 0, "a TrueType file is % wide: %", expected, whole_error);

    expect_refused_font("an empty font file", "", "12 bytes to 64 MiB");
    expect_refused_font("text as a font", "This text is not a font.", "TrueType font");
    expect_refused_font("a TrueType file without the wanted character", whole, "wanted characters", .[0x2603]);
    too_long := filled_up(whole, 64 * MEBIBYTE + 1);
    defer free(too_long);
    expect_refused_font("a TrueType file above 64 MiB", too_long, "64 MiB");
    broken := with_broken_outlines(whole);
    defer free(broken);
    expect_refused_font("a TrueType file with broken outlines", broken, "outline");
    late_widths := with_widths_at_the_end(whole);
    defer free(late_widths);
    late_width, late_error := loaded_width("a TrueType file with the widths at its end", late_widths, 18);
    require(!late_error && late_width == expected, "a TrueType file with the widths at its end is % wide: %", late_width, late_error);
    for int.[1, 100, 5000] {
        expect_refused_font(tprint("a TrueType file without its last % bytes", it), slice(late_widths, 0, late_widths.count - it), "widths");
    }
    CUTS :: 64;
    refused := 0;
    for 1..CUTS - 1 {
        size := whole.count * it / CUTS;
        label := tprint("a TrueType file cut to % of % bytes", size, whole.count);
        width, error := loaded_width(label, slice(whole, 0, size), 18);
        if error refused += 1;
        else require(width == expected, "% is % wide instead of %", label, width, expected);
        reset_temporary_storage();
    }
    require(refused > CUTS / 2, "only % of % cut TrueType files give an error", refused, CUTS - 1);

    MOST_SECONDS :: 5;
    crowded := with_group_above_unicode(whole);
    defer free(crowded);
    start := seconds_since_init();
    width, error := loaded_width("a TrueType file with 4 billion characters above U+10FFFF", crowded, 18);
    seconds := seconds_since_init() - start;
    require(!error && width > 0, "characters above U+10FFFF give % and \"%\"", width, error);
    require(seconds < MOST_SECONDS, "characters above U+10FFFF take % seconds", seconds);
    print("TrueType files, % of % cuts refused\n", refused, CUTS - 1);
}

FNT_FILE :: #string FNT
info face="Two letters" size=4
common lineHeight=5 base=4 scaleW=8 scaleH=8 pages=2 packed=0
page id=0 file="page0.bmp"
page id=1 file="page1.bmp"
chars count=2
char id=63 x=0 y=0 width=3 height=4 xoffset=0 yoffset=1 xadvance=4 page=0 chnl=15
char id=65 x=5 y=4 width=3 height=4 xoffset=0 yoffset=1 xadvance=4 page=1 chnl=15
FNT

place_page :: (name: string, width: int, height: int, draw_letters := false) -> bytes: string {
    image := gen_image_color(width, height, MAGENTA);
    defer unload_image(image);
    if draw_letters for 0..2 image_draw_rectangle(*image, 1 + it * 3, 1, 2, 4, WHITE);
    ok, error := export_image(image, tprint("%/%", folder.path, name));
    require(ok, error);
    return read(tprint("%/%", folder.path, name));
}

FNT_FILE_WITH_ONE_PAGE :: #string FNT
info face="One letter" size=4
common lineHeight=5 base=4 scaleW=8 scaleH=8 pages=1 packed=0
page id=0 file="page0.bmp"
chars count=1
char id=63 x=0 y=0 width=3 height=4 xoffset=0 yoffset=1 xadvance=4 page=0 chnl=15
FNT

LARGE_PAGE :: 1024;
MOST_LARGE_GLYPHS :: 128;

with_repeated_glyph :: (count: s64) -> string {
    source: String_Builder;
    print_to_builder(*source, "info face=\"Large\"\ncommon lineHeight=5 base=4 scaleW=%1 scaleH=%1 pages=1\npage id=0 file=\"large.bmp\"\nchars count=%2\n", LARGE_PAGE, count);
    for 0..count - 1 {
        print_to_builder(*source, "char id=%1 x=0 y=0 width=%2 height=%2 xoffset=0 yoffset=0 xadvance=4 page=0\n", 32 + it, LARGE_PAGE);
    }
    return builder_to_string(*source);
}

check_fnt_files :: () {
    free(place_page("page0.bmp", 8, 8));
    free(place_page("page1.bmp", 8, 8));
    width, error := loaded_width("an FNT file", FNT_FILE, 18);
    require(!error && width == TEXT.count * 4, "an FNT file is % wide: %", width, error);

    needed := trim_right(FNT_FILE).count - "page=1 chnl=15".count;
    for 0..needed {
        expect_refused_font(tprint("an FNT file cut to % bytes", it), slice(FNT_FILE, 0, it));
        reset_temporary_storage();
    }
    Change :: struct {
        old, new, reason: string;
    }
    CHANGES :: Change.[
        .{"pages=2", "pages=9", "1 to 8 pages"},
        .{"pages=2", "pages=1", "each page"},
        .{"page=1 chnl", "page=2 chnl", "missing page"},
        .{"page=1 chnl", "page=-1 chnl", "incomplete"},
        .{"x=5", "x=6", "outside"},
        .{"y=4 width", "y=5 width", "outside"},
        .{"x=5", "x=99999999999", "incomplete"},
        .{"count=2", "count=3", "2 of its 3"},
        .{"count=2", "count=99999999", "65536"},
        .{"lineHeight=5", "lineHeight=0", "line height"},
        .{"scaleH=8", "scaleH=16000", "16384"},
        .{"page1.bmp", "absent.bmp", "absent.bmp"},
        .{"scaleW=8 scaleH=8", "scaleW=9 scaleH=8", "8x8 pixels"},
    ];
    for CHANGES {
        changed := replace(FNT_FILE, it.old, it.new);
        defer free(changed);
        require(changed != FNT_FILE, "the FNT file has no %", it.old);
        expect_refused_font(tprint("an FNT file with %", it.new), changed, it.reason);
    }
    width, error = loaded_width("an FNT file with one page", FNT_FILE_WITH_ONE_PAGE, 18);
    require(!error && width == TEXT.count * 4, "an FNT file with one page is % wide: %", width, error);
    for string.["scaleW=4 scaleH=8", "scaleW=8 scaleH=16"] {
        changed := replace(FNT_FILE_WITH_ONE_PAGE, "scaleW=8 scaleH=8", it);
        defer free(changed);
        expect_refused_font(tprint("an FNT file with one page of 8x8 pixels and %", it), changed, "8x8 pixels");
    }
    expect_refused_font("an FNT file without the wanted character", FNT_FILE, "wanted characters", .[0x2603]);
    expect_refused_font("a binary FNT file", "BMF\x03\x01\x0e\0\0\0", "text form");
    too_long := filled_up(FNT_FILE, 16 * MEBIBYTE + 1);
    defer free(too_long);
    expect_refused_font("an FNT file above 16 MiB", too_long, "16 MiB");

    free(place_page("large.bmp", LARGE_PAGE, LARGE_PAGE));
    repeated := with_repeated_glyph(MOST_LARGE_GLYPHS + 1);
    defer free(repeated);
    expect_refused_font("an FNT file with one large place for many characters", repeated, "128 million pixels");

    whole := place_page("page1.bmp", 8, 8);
    defer free(whole);
    for 0..whole.count - 1 {
        place("page1.bmp", slice(whole, 0, it));
        expect_refused_font(tprint("an FNT file with a page cut to % bytes", it), FNT_FILE, "page1.bmp");
        reset_temporary_storage();
    }
    print("FNT files\n");
}

check_picture_files :: () {
    whole := place_page("letters.bmp", 10, 6, draw_letters = true);
    defer free(whole);
    width, error := loaded_width("a picture font", whole, 18);
    require(!error && width == TEXT.count * 2, "a picture font is % wide: %", width, error);
    for 0..whole.count - 1 {
        expect_refused_font(tprint("a picture font cut to % bytes", it), slice(whole, 0, it));
        reset_temporary_storage();
    }
    empty := place_page("empty.bmp", 10, 6);
    defer free(empty);
    expect_refused_font("a picture in the key color", empty, "key color");
    expect_refused_font("a picture font without the wanted character", whole, "wanted characters", .[0x2603]);
    print("Picture fonts\n");
}

check_sounds :: () {
    path := place("whole.wav", FOUR_SAMPLES);
    sound, error := load_sound(path);
    require(!error && sound.frame_count == 4 && sound.stream.sample_rate == 8000, "a WAV file gives % and \"%\"", sound, error);
    unload_sound(sound);

    expect_refused_sound("an empty WAV file", "", "It has no bytes");
    for 1..FOUR_SAMPLES.count - 1 {
        expect_refused_sound(tprint("a WAV file cut to % bytes", it), slice(FOUR_SAMPLES, 0, it));
        reset_temporary_storage();
    }
    damaged := copy_string(FOUR_SAMPLES);
    defer free(damaged);
    refused := 0;
    for index: 0..damaged.count - 1 for bit: 0..7 {
        damaged[index] ^= cast(u8) (1 << bit);
        path = place("changed.wav", damaged);
        damaged[index] ^= cast(u8) (1 << bit);
        before := live_allocations();
        sound, error = load_sound(path);
        if error {
            refused += 1;
            expect_named(tprint("a WAV file with byte % changed", index), path, error);
        }
        if !error unload_sound(sound);
        after := live_allocations();
        require(after == before, "a WAV file with byte % changed leaves % allocations", index, after - before);
        reset_temporary_storage();
    }
    print("WAV files, % of % changed bits refused\n", refused, damaged.count * 8);
}

discard :: (message: string, data: *void, info: Log_Info) {
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-fonts-");
    if Temporary.failed(failure) {
        print("FAIL the fixture could not make a folder\n");
        exit(1);
    }
    count_sdl_allocations();
    set_trace_log_level(.NONE);
    context.logger = discard;
    let_sdl_prepare_files();

    check_bitmap_fonts();
    check_outline_fonts();
    check_fnt_files();
    check_picture_files();
    Environment.SetEnvironmentVariableA("SDL_AUDIO_DRIVER", "dummy");
    opened, error := init_audio_device();
    require(opened, error);
    check_sounds();
    close_audio_device();
    Temporary.remove_temp_dir(*folder);
    print("PASS font and sound files\n");
}
