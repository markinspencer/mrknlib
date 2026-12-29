#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
Temporary :: #import "Extensions/File";
#import "mrknlib";

NOTO_SANS :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
BDF_FONT :: "assets/fonts/6x13.bdf";
WIDTH :: 480;
HEIGHT :: 360;
PAPER :: Color.{40, 60, 90, 255};
INK :: Color.{255, 203, 0, 255};
GLASS :: Color.{220, 90, 30, 128};
SNOWMAN :: 0x2603;

Letter :: struct {
    letter: u8;
    color: Color;
}

LETTERS :: Letter.[
    .{#char ".", BLANK}, .{#char "R", .{255, 0, 0, 255}}, .{#char "G", .{0, 255, 0, 255}},
    .{#char "B", .{0, 0, 255, 255}}, .{#char "W", .{255, 255, 255, 255}}
];

folder: Temporary.Temp_Dir;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

accepted :: ($call: Code) #expand {
    ok, error := #insert call;
    require(ok && !error, error);
}

refused :: ($call: Code, what: string) #expand {
    ok, error := #insert call;
    require(!ok && error.count > 0, "% was accepted", what);
}

reason_of :: ($call: Code) -> string #expand {
    ok, error := #insert call;
    return error;
}

live_allocations :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}

letter_of :: (color: Color) -> u8 {
    if !color.a return #char ".";
    for LETTERS if color_is_equal(it.color, color) return it.letter;
    return #char "?";
}

picture_of :: (rows: ..string) -> Image {
    image, error := gen_image_color(rows[0].count, rows.count, MAGENTA);
    require(!error, error);
    for row, y: rows for x: 0..row.count - 1 for LETTERS if it.letter == row[x] image_draw_pixel(*image, x, y, it.color);
    return image;
}

expect_picture :: (name: string, image: Image, rows: ..string) {
    require(image.width == rows[0].count && image.height == rows.count, "% is %x%", name, image.width, image.height);
    for row, y: rows for x: 0..row.count - 1 {
        if letter_of(get_image_color(image, x, y)) == row[x] continue;
        for line: 0..image.height - 1 {
            for column: 0..image.width - 1 print_character(letter_of(get_image_color(image, column, line)));
            print("\n");
        }
        require(false, "% is wrong at %, %", name, x, y);
    }
}

font_from_space :: () -> Font {
    image := picture_of(
        "############",
        "#RR#GGG#B###",
        "#RR#GGG#B###",
        "#RR#G.G#B###",
        "############"
    );
    defer unload_image(image);
    font, error := load_font_from_image(image, MAGENTA, #char " ");
    require(!error && font.glyphs.count == 3, "the picture gives % characters and \"%\"", font.glyphs.count, error);
    return font;
}

font_from_a :: () -> Font {
    image := picture_of(
        "###########",
        "#RR#GGG#B.#",
        "#RR#GGG#BW#",
        "#RR#G.G#BW#",
        "###########"
    );
    defer unload_image(image);
    font, error := load_font_from_image(image, MAGENTA, #char "A");
    require(!error && font.glyphs.count == 3, "the picture gives % characters and \"%\"", font.glyphs.count, error);
    return font;
}

canvas :: (width: int, height: int, color: Color = BLANK, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> Image {
    image, error := gen_image_color(width, height, color);
    require(!error, error);
    accepted(#code image_format(*image, format));
    return image;
}

check_places :: () {
    font := font_from_a();
    defer unload_font(font);
    image, error := image_text(font, "AB\nC", 3, 1);
    require(!error, error);
    expect_picture("two lines", image,
        "RR.GGG",
        "RR.GGG",
        "RR.G.G",
        "......",
        "......",
        "B.....",
        "BW....",
        "BW...."
    );
    unload_image(image);

    image, error = image_text(font, "A", 3.5, 0);
    require(!error && image.width == 2 && image.height == 4, "a letter of 2.33x3.5 pixels gives a picture of %x%: %", image.width, image.height, error);
    unload_image(image);

    set_text_line_spacing(-1);
    image, error = image_text(font, "A\r\nC", 3, 0);
    require(!error, error);
    expect_picture("lines that overlap", image, "RR", "RR", "BR", "BW", "BW");
    unload_image(image);
    for spacing: s32.[-5, 0, 7, 2] {
        set_text_line_spacing(spacing);
        expected := cast(float32) (10 * 3 + 2 * spacing);
        LIST :: s32.[#char "A", 13, 10, #char "B", #char "\n", #char "C"];
        lines := measure_text_lines(font, "A\r\nB\nC", 10, 0);
        heights := float32.[measure_text(font, "A\r\nB\nC", 10, 0).y, measure_text_codepoints(font, LIST, 10, 0).y, lines.height];
        for heights require(abs(it - expected) < 0.001, "three lines of 10 pixels with % between them are % high in measurement %", spacing, it, it_index);
        require(lines.line_height == xx (10 + spacing), "a line with spacing % is % high", spacing, lines.line_height);
    }

    image = canvas(7, 6);
    accepted(#code image_draw_text(*image, font, "AC", .{6, 1}, .{}, 90, 3, 1));
    expect_picture("a quarter turn", image, ".......", "...RRR.", "...RRR.", ".......", "...BBB.", "...WW..");
    accepted(#code image_clear_background(*image, BLANK));
    accepted(#code image_draw_text(*image, font, "A", .{3, 3}, .{1, 1}, 0, 6, 0));
    expect_picture("twice as large around a point", image, ".......", ".......", "..RRRR.", "..RRRR.", "..RRRR.", "..RRRR.");
    accepted(#code image_clear_background(*image, BLANK));
    accepted(#code image_draw_text(*image, font, "BB", .{-2, 4}, 3, 6));
    expect_picture("cut at the edges", image, ".......", ".......", ".......", ".......", "G......", "G......");
    unload_image(image);
    image, error = image_text(font, "A C", 3, 1);
    require(!error, error);
    expect_picture("a font without a space", image, "RR....B.", "RR....BW", "RR....BW");
    unload_image(image);
    inked := font_from_space();
    defer unload_font(inked);
    image, error = image_text(inked, "Z Z", 3, 0);
    require(!error, error);
    expect_picture("letters that the font replaces by its space", image, "RR..RR", "RR..RR", "RR..RR");
    unload_image(image);
    print("Places of text in images\n");
}

expect_color :: (image: Image, x: int, y: int, expected: Color, what: string) {
    actual := get_image_color(image, x, y);
    require(color_is_equal(actual, expected), "% gives % instead of %", what, actual, expected);
}

check_colors :: () {
    HALF :: Color.{255, 100, 0, 128};
    default := get_font_default();
    image := canvas(4, 10);
    accepted(#code image_draw_text(*image, "|", 0, 0, 10, HALF));
    expect_color(image, 0, 4, HALF, "half transparent ink on a transparent image");
    expect_color(image, 1, 4, BLANK, "the space beside a letter");
    accepted(#code image_draw_text(*image, default, "|", .{}, 10, 1, HALF));
    expect_color(image, 0, 4, .{255, 100, 0, 192}, "the same ink twice");
    unload_image(image);

    image = canvas(4, 10, BLACK, .UNCOMPRESSED_GRAYSCALE);
    accepted(#code image_draw_text(*image, "|", 0, 0, 10, .{255, 255, 255, 128}));
    require(image.format == .UNCOMPRESSED_GRAYSCALE, "the image has the format %", image.format);
    expect_color(image, 0, 4, .{128, 128, 128, 255}, "half transparent white on a gray image");
    unload_image(image);

    raw, error := gen_image_text(3, 2, "AB\xff");
    require(!error && raw.format == .UNCOMPRESSED_GRAYSCALE && cast(string) raw.data == "AB\xff\0\0\0", "a text as bytes gives %", raw.data);
    unload_image(raw);
    raw, error = gen_image_text(2, 1, "ABCD");
    require(!error && cast(string) raw.data == "AB", "a text that is too long gives %", raw.data);
    unload_image(raw);
    print("Colors of text in images\n");
}

check_font_without_window :: () {
    font := Font.{base_size = 2, glyphs = NewArray(1, GlyphInfo), recs = NewArray(1, Rectangle)};
    defer unload_font(font);
    font.glyphs[0] = .{value = #char "A", image = canvas(2, 2, .{100, 100, 100, 255}, .UNCOMPRESSED_GRAYSCALE)};
    font.recs[0] = .{0, 0, 2, 2};
    image, error := image_text(font, "A", 2, 0, .{0, 255, 0, 255});
    require(!error, error);
    expect_color(image, 1, 1, .{0, 255, 0, 100}, "a gray glyph of an own font");
    unload_image(image);

    kept := font.glyphs[0].image;
    font.glyphs[0].image = .{};
    image, error = image_text(font, "A", 2, 0);
    require(!image.data && error.count > 0, "a glyph without a picture was accepted");
    font.glyphs[0].image = kept;
    print("Own font without a window\n");
}

check_refusals :: () {
    default := get_font_default();
    empty: Image;
    refused(#code image_draw_text(*empty, "A", 0, 0, 10, INK), "an empty image");
    image := canvas(20, 10, PAPER);
    accepted(#code image_draw_text(*image, "", 0, 0, 10, INK));
    accepted(#code image_draw_text(*image, default, " \n\t", .{}, 10, 1, INK));
    refused(#code image_draw_text(*image, default, "A", .{FLOAT32_NAN, 0}, 10, 1, INK), "a position that is no number");
    refused(#code image_draw_text(*image, default, "A", .{}, .{}, FLOAT32_INFINITY, 10, 1, INK), "an endless rotation");
    refused(#code image_draw_text(*image, default, "A", .{}, 0, 1, INK), "the size 0");
    refused(#code image_draw_text(*image, default, "A", .{}, 10, FLOAT32_NAN, INK), "a spacing that is no number");
    refused(#code image_draw_text(*image, .{}, "A", .{}, 10, 1, INK), "an empty font");
    for y: 0..image.height - 1 for x: 0..image.width - 1 expect_color(image, x, y, PAPER, "a refused text");
    unload_image(image);

    for text: string.["", "\n"] {
        none, error := image_text(text, 10, INK);
        require(!none.data && error.count > 0, "\"%\" gives an image", text);
    }
    for size: float32.[1.0e9, FLOAT32_MAX] {
        huge, error := image_text(default, "AAAA", size, 1, INK);
        require(!huge.data && error.count > 0, "the size % gives an image", size);
    }
    print("Refused texts\n");
}

begin :: () {
    accepted(#code begin_drawing());
    clear_background(PAPER);
}

finish :: () -> Image {
    accepted(#code end_drawing());
    shown, error := load_image_from_screen();
    require(!error && shown.width == WIDTH && shown.height == HEIGHT, "the window shows %x%: %", shown.width, shown.height, error);
    return shown;
}

same_color :: (a: Color, b: Color) -> bool {
    TOLERANCE :: 1;
    return max(abs(cast(s64) a.r - b.r), abs(cast(s64) a.g - b.g), abs(cast(s64) a.b - b.b)) <= TOLERANCE;
}

same_picture :: (a: Image, b: Image) -> bool {
    for y: 0..HEIGHT - 1 for x: 0..WIDTH - 1 if !same_color(get_image_color(a, x, y), get_image_color(b, x, y)) return false;
    return true;
}

expect_same :: (shown: Image, expected: Image, what: string, allowed := 0) {
    count := 0;
    for y: 0..HEIGHT - 1 for x: 0..WIDTH - 1 {
        a, b := get_image_color(shown, x, y), get_image_color(expected, x, y);
        if same_color(a, b) continue;
        count += 1;
        if count <= allowed continue;
        export_image(shown, "build/image-text-window.png");
        export_image(expected, "build/image-text-image.png");
        require(false, "% shows % at %, % in the window and % in the other picture", what, a, x, y, b);
    }
    unload_image(shown);
    unload_image(expected);
}

Named_Font :: struct {
    name: string;
    font: Font;
}

check_same_pixels :: (named: Named_Font) {
    using named;
    TEXT :: "Åg ☃j\nAB\tC\r\n\nlast";
    base := cast(float32) font.base_size;
    for factor: float32.[1, 2, 3] {
        begin();
        image := canvas(WIDTH, HEIGHT, PAPER);
        accepted(#code draw_text(font, TEXT, .{10, 8}, base * factor, 1, INK));
        accepted(#code image_draw_text(*image, font, TEXT, .{10, 8}, base * factor, 1, INK));
        accepted(#code draw_text(font, TEXT, .{260, -7}, base * factor, 0, GLASS));
        accepted(#code image_draw_text(*image, font, TEXT, .{260, -7}, base * factor, 0, GLASS));
        expect_same(finish(), image, tprint("% at size %", name, base * factor));
    }
    shift := Vector2.{0.1, 0.1};
    for spacing: float32.[1, 1.5] {
        for place: Vector2.[.{10.5, 8.5}, .{10.5, 8}, .{10, 8.5}, .{10.501961, 8.501961}, .{10.501968, 8.501968}, .{10.504, 8.504}, .{10.3, 8.7}] {
            begin();
            image := canvas(WIDTH, HEIGHT, PAPER);
            for angle: float32.[0, 90, 180, 270] {
                corner := Vector2.{place.x + 160 + 120 * (it_index % 2), place.y + 120 + 100 * (it_index / 2)} + shift;
                accepted(#code draw_text(font, TEXT, corner, shift, angle, base * 2, spacing, INK));
                accepted(#code image_draw_text(*image, font, TEXT, corner, shift, angle, base * 2, spacing, INK));
            }
            expect_same(finish(), image, tprint("% at % with the spacing %", name, place, spacing));
        }
    }
    for place: float32.[99.51, 99.7, 100.25, 100.49, 100.5] for factor: float32.[1, 2] {
        begin();
        whole := canvas(WIDTH, HEIGHT, PAPER);
        accepted(#code draw_text(font, TEXT, .{place, place}, base * factor, 1, INK));
        accepted(#code image_draw_text(*whole, font, TEXT, .{100, 100}, base * factor, 1, INK));
        expect_same(finish(), whole, tprint("% at % instead of 100 in size %", name, place, base * factor));
    }
    begin();
    upright := canvas(WIDTH, HEIGHT, PAPER);
    accepted(#code begin_mode_2d(.{offset = .{10.5, 8.5}, rotation = 30}));
    accepted(#code draw_text(font, TEXT, .{}, .{}, -30, base * 2, 1, INK));
    accepted(#code end_mode_2d());
    accepted(#code image_draw_text(*upright, font, TEXT, .{10.5, 8.5}, .{}, 0, base * 2, 1, INK));
    expect_same(finish(), upright, tprint("% upright in a turned camera", name));
    Turned_Camera :: struct { camera, zoom, text, size: float32; }
    for Turned_Camera.[.{10, 1, 80, 1}, .{10, 3, 80, 1}, .{-30, 3, 30, 1}, .{0, 1.2, 0, 2.5}] {
        BETWEEN_TWO_PIXELS :: 257.0 / 512;
        begin();
        accepted(#code begin_mode_2d(.{offset = .{200 + BETWEEN_TWO_PIXELS, 30 + BETWEEN_TWO_PIXELS}, rotation = it.camera, zoom = it.zoom}));
        accepted(#code draw_text(font, "Hello", .{}, .{}, it.text, base * it.size, 0, INK));
        accepted(#code end_mode_2d());
        shown := finish();
        is_complete := false;
        for x: 200..201 for y: 30..31 {
            whole := canvas(WIDTH, HEIGHT, PAPER);
            accepted(#code image_draw_text(*whole, font, "Hello", .{xx x, xx y}, .{}, it.camera + it.text, xx floor(base * it.size * it.zoom + 0.5), 0, INK));
            if same_picture(shown, whole) is_complete = true;
            unload_image(whole);
        }
        unload_image(shown);
        require(is_complete, "% loses a stroke with the camera %", name, it);
    }
    origin := Vector2.{base, xx (font.base_size / 2)};
    for angles: [3] float32.[.[90, 180, 270], .[30, -47, 200]] {
        begin();
        image := canvas(WIDTH, HEIGHT, PAPER);
        for angle: angles {
            center := Vector2.{xx (80 + 160 * it_index), 180};
            accepted(#code draw_text(font, TEXT, center, origin, angle, base, 1, INK));
            accepted(#code image_draw_text(*image, font, TEXT, center, origin, angle, base, 1, INK));
        }
        MOST_PIXELS_ON_AN_EDGE :: 10;
        expect_same(finish(), image, tprint("% turned by %", name, angles), allowed = ifx it_index then MOST_PIXELS_ON_AN_EDGE else 0);
    }
    print("% covers the same pixels in the window and in an image\n", name);
}

check_lists :: (named: Named_Font) {
    using named;
    TEXT :: "Åg ☃j\nAB\tC\r\n\nla\rst\xff";
    base := cast(float32) font.base_size;
    list := load_codepoints(TEXT);
    defer array_free(list);
    pictures: [2] Image;
    for * pictures {
        begin();
        if it_index == 0 accepted(#code draw_text(font, TEXT, .{10, 8}, base * 2, 3, GLASS));
        else accepted(#code draw_text_codepoints(font, list, .{10, 8}, base * 2, 3, GLASS));
        it.* = finish();
    }
    expect_same(pictures[1], pictures[0], tprint("A list of characters with %", name));

    for * pictures {
        begin();
        for code: s32.[#char "g", 0xc5, SNOWMAN, #char "\n", #char "\t", -5] {
            place := Vector2.{10.25 + it_index * base * 3, 20};
            text := ifx it_index < 2 then codepoint_to_utf8(code) else "?";
            if pictures.data == it accepted(#code draw_text(font, text, place, base * 3, 0, INK));
            else accepted(#code draw_text_codepoint(font, code, place, base * 3, INK));
        }
        it.* = finish();
    }
    expect_same(pictures[1], pictures[0], tprint("Single characters with %", name));
    print("Characters of %\n", name);
}

check_space_with_ink :: () {
    font := font_from_space();
    defer unload_font(font);
    begin();
    accepted(#code draw_text(font, " ", .{10, 10}, 3, 0, WHITE));
    accepted(#code draw_text_codepoint(font, #char " ", .{20, 10}, 3));
    shown := finish();
    defer unload_image(shown);
    expect_color(shown, 10, 10, PAPER, "a space in a text");
    expect_color(shown, 20, 10, .{255, 0, 0, 255}, "a space alone");
    expect_color(shown, 22, 10, PAPER, "the pixel beside a space");
}

check_refused_drawing :: () {
    default := get_font_default();
    for string.[
        reason_of(#code draw_text_codepoint(default, #char "A", .{}, 10)),
        reason_of(#code draw_text_codepoints(default, .[#char "A"], .{}, 10, 1))
    ] {
        name := ifx it_index then "draw_text_codepoints()" else "draw_text_codepoint()";
        found := false;
        for start: 0..it.count - name.count if string.{name.count, it.data + start} == name found = true;
        require(found, "outside a frame % gives \"%\"", name, it);
    }
    begin();
    refused(#code draw_text_codepoint(default, #char "A", .{}, 0), "the size 0");
    refused(#code draw_text_codepoint(.{}, #char "A", .{}, 10), "an empty font");
    accepted(#code draw_text_codepoints(default, .[], .{}, 10, 1));
    unload_image(finish());
}

check_wide_texture :: () {
    COLUMN :: 8000;
    letter := gen_image_color(10, 10, BLANK);
    accepted(#code image_draw_rectangle(*letter, 2, 1, 2, 7, INK));
    atlas := gen_image_color(COLUMN + 10, 10, GLASS);
    defer unload_image(atlas);
    accepted(#code image_draw_rectangle(*atlas, COLUMN, 0, 10, 10, BLANK));
    accepted(#code image_draw_image(*atlas, letter, COLUMN, 0));
    texture, error := load_texture_from_image(atlas);
    require(!error, error);
    font := Font.{base_size = 10, texture = texture, glyphs = NewArray(1, GlyphInfo), recs = NewArray(1, Rectangle)};
    font.glyphs[0] = .{value = #char "A", advance_x = 10, image = letter};
    font.recs[0] = .{COLUMN, 0, 10, 10};
    begin();
    image := canvas(WIDTH, HEIGHT, PAPER);
    accepted(#code draw_text(font, "A", .{120.5, 90.5}, 80, 1, WHITE));
    accepted(#code image_draw_text(*image, font, "A", .{120.5, 90.5}, 80, 1, WHITE));
    expect_same(finish(), image, "a letter at the end of a wide texture");
    accepted(#code unload_font(font));
}

own_font :: (size: s32) -> Font {
    bytes, unreadable := load_file_data(NOTO_SANS);
    require(!unreadable, unreadable);
    defer array_free(bytes);
    glyphs, error := load_font_data(bytes, size, .[], .DEFAULT);
    require(!error, error);
    font := Font.{base_size = size, glyphs = glyphs};
    atlas: Image;
    atlas, font.recs, error = gen_image_font_atlas(glyphs, size, 2, 1);
    require(!error, error);
    defer unload_image(atlas);
    font.texture, error = load_texture_from_image(atlas);
    require(!error, error);
    return font;
}

loaded :: (font: Font) -> Font {
    require(font.id != get_font_default().id, "a font of the fixture cannot be loaded");
    return font;
}

FNT :: #string FNT
info face="Boxes" size=9
common lineHeight=9 base=8 scaleW=16 scaleH=16 pages=1 packed=0
page id=0 file="boxes.png"
chars count=3
char id=63 x=1 y=1 width=4 height=6 xoffset=1 yoffset=2 xadvance=6 page=0 chnl=15
char id=65 x=6 y=1 width=5 height=5 xoffset=-1 yoffset=1 xadvance=4 page=0 chnl=15
char id=103 x=1 y=8 width=3 height=7 xoffset=0 yoffset=4 xadvance=0 page=0 chnl=15
FNT

fnt_font :: () -> Font {
    image, error := gen_image_gradient_linear(16, 16, 30, .{255, 80, 0, 255}, .{0, 120, 255, 90});
    require(!error, error);
    defer unload_image(image);
    accepted(#code export_image(image, tprint("%/boxes.png", folder.path)));
    accepted(#code save_file_text(tprint("%/boxes.fnt", folder.path), FNT));
    return loaded(load_font(tprint("%/boxes.fnt", folder.path)));
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-image-text-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    require(!is_window_ready(), "a window is open");
    check_colors();
    before := live_allocations();
    check_places();
    check_font_without_window();
    check_refusals();
    after := live_allocations();
    require(after == before, "text in images leaves % allocations", after - before);

    accepted(#code init_window(WIDTH, HEIGHT, "mrknlib text in images"));
    fonts := Named_Font.[
        .{"The built-in font", get_font_default()},
        .{"Noto Sans", loaded(load_font(NOTO_SANS, 32))},
        .{"A BDF font", loaded(load_font(BDF_FONT))},
        .{"An FNT font", fnt_font()},
        .{"A picture font", font_from_a()},
        .{"A font of the program", own_font(24)}
    ];
    for fonts {
        check_same_pixels(it);
        check_lists(it);
    }
    set_text_line_spacing(-6);
    check_same_pixels(fonts[1]);
    set_text_line_spacing(2);
    check_space_with_ink();
    check_wide_texture();
    check_refused_drawing();
    for fonts if it_index accepted(#code unload_font(it.font));
    close_window();
    Temporary.remove_temp_dir(*folder);
    print("PASS text in images\n");
}
