#import "Basic";
#import "Math";
Temporary :: #import "Extensions/File";
Raylib :: #import "Extensions/Raylib";
#import "mrknlib";

NOTO_SANS :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
WIDTH :: 640;
HEIGHT :: 480;
PAPER :: Color.{40, 60, 90, 255};
INK :: Color.{255, 203, 0, 255};
GLASS :: Color.{220, 90, 30, 128};

TEXTS :: string.[
    "A", "Score 120", "gjpq Ågé", "snow ☃ man \xff end", "tab\tstop", "one\n\nthree\n", "\n", "  ", "", "WWWWWWWW\niiiiiiiiii",
    "abcdefghijklmnopqrstuvwxyz{|}~", " !\"#$%&'()*+,-./0123456789:;<=>?"
];
AWAY_FROM_TEXEL_EDGES :: 0.25;
MOST_PIXELS_ON_AN_EDGE :: 10;
LINE_SPACINGS :: s32.[2, 0, -7, 15, -40];

Font_Pair :: struct {
    name: string;
    ours: Font;
    theirs: Raylib.Font;
}

Side :: enum {
    RAYLIB;
    WINDOW;
    IMAGE;
}

folder: Temporary.Temp_Dir;
output: string;
side: Side;
canvas: Image;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

their_color :: (color: Color) -> Raylib.Color {
    return .{color.r, color.g, color.b, color.a};
}

their_picture :: (image: Raylib.Image) -> Image {
    format := cast(PixelFormat) image.format;
    size := cast(s64) image.width * image.height * bytes_per_pixel(format);
    return .{data = .{size, image.data}, width = image.width, height = image.height, format = format};
}

set_both_line_spacings :: (spacing: s32) {
    set_text_line_spacing(spacing);
    Raylib.SetTextLineSpacing(spacing);
}

save_noto_sans_as_fnt :: (path: string, picture_path: string) {
    SIZE :: 32;
    PADDING :: 4;
    codepoints: [191] s32;
    for * codepoints it.* = xx (ifx it_index < 95 then 32 + it_index else 65 + it_index);
    font, error := load_font(NOTO_SANS, SIZE, codepoints);
    require(!error, error);
    defer unload_font(font);
    atlas, recs, atlas_error := gen_image_font_atlas(font.glyphs, SIZE, PADDING, 0);
    require(!atlas_error, atlas_error);
    defer { unload_image(atlas); array_free(recs); }
    saved, unsaved := export_image(atlas, picture_path);
    require(saved, unsaved);

    source: String_Builder;
    print_to_builder(*source, "info face=\"Noto Sans\" size=%\ncommon lineHeight=% base=26 scaleW=% scaleH=% pages=1 packed=0\n", SIZE, SIZE, atlas.width, atlas.height);
    print_to_builder(*source, "page id=0 file=\"noto.png\"\nchars count=%\n", font.glyphs.count);
    for font.glyphs {
        rec := recs[it_index];
        print_to_builder(*source, "char id=% x=% y=% width=% height=% xoffset=% yoffset=% xadvance=% page=0 chnl=15\n", it.value,
                         cast(s64) rec.x, cast(s64) rec.y, cast(s64) rec.width, cast(s64) rec.height, it.offset_x, it.offset_y, it.advance_x);
    }
    text := builder_to_string(*source);
    defer free(text);
    saved, unsaved = save_file_text(path, text);
    require(saved, unsaved);
}

FEW_LETTERS :: #string FNT
info face="Few letters" size=16
common lineHeight=16 base=12 scaleW=32 scaleH=16 pages=1 packed=0
page id=0 file="few.png"
chars count=4
char id=65 x=1 y=1 width=7 height=9 xoffset=1 yoffset=2 xadvance=9 page=0 chnl=15
char id=63 x=9 y=1 width=5 height=8 xoffset=2 yoffset=3 xadvance=6 page=0 chnl=15
char id=9 x=15 y=1 width=2 height=2 xoffset=0 yoffset=0 xadvance=13 page=0 chnl=15
char id=103 x=18 y=1 width=6 height=11 xoffset=1 yoffset=5 xadvance=-2 page=0 chnl=15
FNT

save_few_letters :: (path: string, picture_path: string) {
    picture, error := gen_image_gradient_linear(32, 16, 30, WHITE, .{255, 120, 0, 90});
    require(!error, error);
    defer unload_image(picture);
    saved, unsaved := export_image(picture, picture_path);
    require(saved, unsaved);
    saved, unsaved = save_file_text(path, FEW_LETTERS);
    require(saved, unsaved);
}

load_in_both :: (name: string, path: string) -> Font_Pair {
    font, error := load_font(path);
    require(!error, error);
    reference := Raylib.LoadFont(temp_c_string(path));
    require(Raylib.IsFontValid(reference) && reference.baseSize == font.base_size && reference.glyphCount == font.glyphs.count,
            "raylib loads size % and % characters", reference.baseSize, reference.glyphCount);
    return .{name, font, reference};
}

load_pairs :: () -> [3] Font_Pair {
    noto_sans, few := tprint("%/noto.fnt", folder.path), tprint("%/few.fnt", folder.path);
    save_noto_sans_as_fnt(noto_sans, tprint("%/noto.png", folder.path));
    save_few_letters(few, tprint("%/few.png", folder.path));
    return .[
        .{"the built-in font", get_font_default(), Raylib.GetFontDefault()},
        load_in_both("Noto Sans", noto_sans),
        load_in_both("a font with few letters", few)
    ];
}

compare_measures :: (pairs: [] Font_Pair) {
    count := 0;
    for pair: pairs for line_spacing: LINE_SPACINGS {
        set_both_line_spacings(line_spacing);
        for text: TEXTS for size: float32.[5, 10, 13, 32, 47.5, 200] for spacing: float32.[0, 1, 2.5, -1] {
            codepoints := load_codepoints(text);
            defer array_free(codepoints);
            ours := measure_text_codepoints(pair.ours, codepoints, size, spacing);
            theirs := Raylib.MeasureTextCodepoints(pair.theirs, codepoints.data, xx codepoints.count, size, spacing);
            require(ours.x == theirs.x && abs(ours.y - theirs.y) < 0.001, "the characters of \"%\" measure % instead of % with % at % and spacing %, line spacing %",
                    text, ours, theirs, pair.name, size, spacing, line_spacing);
            of_text := measure_text(pair.ours, text, size, spacing);
            theirs = Raylib.MeasureTextEx(pair.theirs, temp_c_string(text), size, spacing);
            require(of_text.x == theirs.x && abs(of_text.y - theirs.y) < 0.001, "\"%\" measures % instead of % with % at % and spacing %, line spacing %",
                    text, of_text, theirs, pair.name, size, spacing, line_spacing);
            count += 2;
        }
    }
    print("Measures: % equal\n", count);
}

codepoint :: (pair: Font_Pair, code: s32, x: float32, y: float32, size: float32, tint: Color) {
    if side == .RAYLIB {
        Raylib.DrawTextCodepoint(pair.theirs, code, .{x, y}, size, their_color(tint));
        return;
    }
    ok, error := draw_text_codepoint(pair.ours, code, .{x, y}, size, tint);
    require(ok, error);
}

codepoints :: (pair: Font_Pair, text: string, x: float32, y: float32, size: float32, spacing: float32, tint: Color) {
    list := load_codepoints(text);
    defer array_free(list);
    if side == .RAYLIB {
        Raylib.DrawTextCodepoints(pair.theirs, list.data, xx list.count, .{x, y}, size, spacing, their_color(tint));
        return;
    }
    ok, error := draw_text_codepoints(pair.ours, list, .{x, y}, size, spacing, tint);
    require(ok, error);
}

line_of_text :: (pair: Font_Pair, text: string, position: Vector2, origin: Vector2, rotation: float32, size: float32, spacing: float32) {
    if side == .RAYLIB {
        Raylib.DrawTextPro(pair.theirs, temp_c_string(text), .{position.x, position.y}, .{origin.x, origin.y}, rotation, size, spacing, their_color(INK));
        return;
    }
    ok: bool;
    error: string;
    if side == .WINDOW ok, error = draw_text(pair.ours, text, position, origin, rotation, size, spacing, INK);
    else ok, error = image_draw_text(*canvas, pair.ours, text, position, origin, rotation, size, spacing, INK);
    require(ok, error);
}

draw_characters :: (pair: Font_Pair) {
    base := cast(float32) pair.ours.base_size;
    y: float32 = 10;
    for factor: float32.[1, 2, 3, 0.5] {
        size := base * factor;
        x: float32 = ifx factor < 1 then 10 + AWAY_FROM_TEXEL_EDGES else 10;
        for code: s32.[#char "g", 0xc5, #char "j", 0x2603, #char "\t", #char "\n", 13, #char " ", -5, #char "|"] {
            codepoint(pair, code, x, ifx factor < 1 then y + AWAY_FROM_TEXEL_EDGES else y, size, ifx it_index % 2 then GLASS else INK);
            x += size;
        }
        y += size;
    }
    codepoint(pair, #char "Q", -base, HEIGHT - 2 * base, base * 4, INK);
    codepoint(pair, #char "Q", 10.25, y + 8.75, base, INK);
    codepoints(pair, "gjp ☃\tÅ\n\nlast", 420, 60, base, 1, INK);
    codepoints(pair, "Two\nlines", 420, 250, base * 2, 3, GLASS);
}

draw_turned :: (pair: Font_Pair) {
    base := cast(float32) pair.ours.base_size;
    for angle: float32.[0, 90, 180, 270, 30, -47, 200, 361.5] {
        center := Vector2.{xx (80 + 160 * (it_index % 4)), xx (120 + 240 * (it_index / 4))};
        line_of_text(pair, "Åg ☃j\ntab\tl", center, .{base, base / 2}, angle, base, 1);
    }
}

Scene :: struct {
    name: string;
    pair: Font_Pair;
    draw: #type (pair: Font_Pair);
}

raylib_shows :: (scene: Scene) -> Image {
    target := Raylib.LoadRenderTexture(WIDTH, HEIGHT);
    defer Raylib.UnloadRenderTexture(target);
    side = .RAYLIB;
    Raylib.BeginTextureMode(target);
    Raylib.ClearBackground(their_color(PAPER));
    scene.draw(scene.pair);
    Raylib.EndTextureMode();
    image := Raylib.LoadImageFromTexture(target.texture);
    Raylib.ImageFlipVertical(*image);
    Raylib.ImageFormat(*image, xx Raylib.PIXELFORMAT_UNCOMPRESSED_R8G8B8);
    return their_picture(image);
}

window_shows :: (scene: Scene) -> Image {
    side = .WINDOW;
    begin_drawing();
    clear_background(PAPER);
    scene.draw(scene.pair);
    ok, error := end_drawing();
    require(ok, error);
    image:, error = load_image_from_screen();
    require(!error, error);
    return image;
}

image_shows :: (scene: Scene) -> Image {
    side = .IMAGE;
    canvas = gen_image_color(WIDTH, HEIGHT, PAPER);
    scene.draw(scene.pair);
    return canvas;
}

on_paper :: (color: Color) -> Vector3 {
    mix :: (top: u8, paper: u8, opacity: float32) -> float32 {
        return (top * opacity + paper * (255 - opacity)) / 255;
    }
    opacity := cast(float32) color.a;
    return .{mix(color.r, PAPER.r, opacity), mix(color.g, PAPER.g, opacity), mix(color.b, PAPER.b, opacity)};
}

expect_same :: (ours: Image, theirs: Image, name: string, tolerance: float32 = 1, allowed := 0) {
    require(ours.width == theirs.width && ours.height == theirs.height, "% is %x% instead of %x%", name, ours.width, ours.height, theirs.width, theirs.height);
    count := 0;
    largest: float32;
    for y: 0..ours.height - 1 for x: 0..ours.width - 1 {
        a, b := get_image_color(ours, x, y), get_image_color(theirs, x, y);
        gap := on_paper(a) - on_paper(b);
        off := max(abs(gap.x), abs(gap.y), abs(gap.z), abs(cast(float32) a.a - b.a));
        if off > tolerance count += 1;
        largest = max(largest, off);
    }
    if output {
        file := tprint("%/%", output, name);
        export_image(ours, tprint("%-ours.png", file));
        export_image(theirs, tprint("%-raylib.png", file));
    }
    require(count <= allowed, "% has % other pixels than raylib, the largest difference is %", name, count, largest);
}

compare_windows :: (pairs: [] Font_Pair) {
    ok, error := init_window(WIDTH, HEIGHT, "mrknlib characters");
    require(ok, error);
    for pair, number: pairs {
        for spacing: s32.[2, -9, 20] {
            set_both_line_spacings(spacing);
            scene := Scene.{tprint("characters-%-%", number, spacing), pair, draw_characters};
            expect_same(window_shows(scene), raylib_shows(scene), scene.name);
        }
        set_both_line_spacings(2);
        scene := Scene.{tprint("turned-%", number), pair, draw_turned};
        expect_same(window_shows(scene), raylib_shows(scene), scene.name);
    }
    close_window();
    print("Characters, lists and lines in the window\n");
}

compare_new_images :: (pairs: [] Font_Pair) {
    SPACING :: 2;
    for pair, number: pairs {
        base := pair.ours.base_size;
        set_both_line_spacings(base / 2);
        for text, text_index: TEXTS for tint, tint_index: Color.[WHITE, GLASS] {
            ours, error := image_text(pair.ours, text, xx base, SPACING, tint);
            theirs := Raylib.ImageTextEx(pair.theirs, temp_c_string(text), xx base, SPACING, their_color(tint));
            if theirs.width <= 0 || theirs.height <= 0 {
                require(error.count > 0, "\"%\" gives an image", text);
                continue;
            }
            require(!error, error);
            expect_same(ours, their_picture(theirs), tprint("image-%-%-%", number, text_index, tint_index));
            unload_image(ours);
        }
    }
    set_both_line_spacings(2);
    print("New images with text\n");
}

Target :: struct {
    format: PixelFormat;
    tolerance: float32;
}

TARGETS :: Target.[
    .{.UNCOMPRESSED_R8G8B8A8, 3}, .{.UNCOMPRESSED_GRAYSCALE, 3}, .{.UNCOMPRESSED_GRAY_ALPHA, 3}, .{.UNCOMPRESSED_R8G8B8, 3},
    .{.UNCOMPRESSED_R5G6B5, 9}, .{.UNCOMPRESSED_R4G4B4A4, 22}
];

compare_painting :: (pairs: [] Font_Pair) {
    PAPERS :: Color.[BLANK, PAPER, .{200, 40, 120, 100}];
    PLACES :: Vector2.[.{-9, -5}, .{3, 34}, .{100, 60}];
    for pair, number: pairs for TARGETS for paper, paper_index: PAPERS for tint, tint_index: Color.[WHITE, GLASS] {
        ours, error := gen_image_color(140, 80, paper);
        image_format(*ours, it.format);
        copy := image_copy(ours);
        theirs := Raylib.Image.{copy.data.data, copy.width, copy.height, 1, xx copy.format};
        base := cast(float32) pair.ours.base_size;
        for PLACES {
            ok:, error = image_draw_text(*ours, pair.ours, "gÅ ☃j", it, base, 2, tint);
            require(ok, error);
            Raylib.ImageDrawTextEx(*theirs, pair.theirs, "gÅ ☃j", .{it.x, it.y}, base, 2, their_color(tint));
        }
        if number == 0 {
            image_draw_text(*ours, "Twice", 70, 10, 20, tint);
            Raylib.ImageDrawText(*theirs, "Twice", 70, 10, 20, their_color(tint));
        }
        expect_same(ours, their_picture(theirs), tprint("painted-%-%-%-%", number, it.format, paper_index, tint_index), it.tolerance);
        unload_image(ours);
        unload_image(copy);
    }
    print("Text painted into images\n");
}

compare_turned_images :: (pairs: [] Font_Pair) {
    for pair, number: pairs {
        scene := Scene.{tprint("turned-image-%", number), pair, draw_turned};
        expect_same(image_shows(scene), raylib_shows(scene), scene.name, tolerance = 2, allowed = MOST_PIXELS_ON_AN_EDGE);
    }
    print("Turned text in images\n");
}

compare_bytes :: () {
    for text: string.["", "abc", "Raw bytes \xff\x01 in an image"] {
        ours, error := gen_image_text(5, 3, text);
        require(!error, error);
        theirs := Raylib.GenImageText(5, 3, temp_c_string(text));
        require(cast(string) ours.data == cast(string) their_picture(theirs).data && ours.format == .UNCOMPRESSED_GRAYSCALE, "\"%\" as an image has the bytes %", text, ours.data);
    }
    print("Bytes of a text as an image\n");
}

main :: () {
    args := get_command_line_arguments();
    if args.count > 1 output = args[1];
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-characters-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    Raylib.SetTraceLogLevel(xx Raylib.LOG_WARNING);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(WIDTH, HEIGHT, "raylib reference");
    require(Raylib.IsWindowReady(), "raylib opens no window");
    pairs := load_pairs();
    compare_measures(pairs);
    compare_bytes();
    with_every_letter := array_view(pairs, 0, 2);
    compare_new_images(with_every_letter);
    compare_painting(with_every_letter);
    compare_turned_images(with_every_letter);
    compare_windows(pairs);
    Temporary.remove_temp_dir(*folder);
    print("PASS characters like raylib\n");
}
