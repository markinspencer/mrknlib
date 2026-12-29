#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "Pool";
Temporary :: #import "Extensions/File";
Library :: #import "mrknlib";
using Library;
#load "fonts/exported.jai";
#load "fonts/exported_bdf.jai";

NOTO_SANS :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
TITLE :: "mrknlib fonts";
WIDTH :: 320;
HEIGHT :: 200;
PAPER :: Color.{40, 60, 90, 255};
PURE_RED :: Color.{255, 0, 0, 255};
PURE_GREEN :: Color.{0, 255, 0, 255};
PURE_BLUE :: Color.{0, 0, 255, 255};
PURE_WHITE :: Color.{255, 255, 255, 255};

folder: Temporary.Temp_Dir;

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

same_place :: (a: Rectangle, b: Rectangle) -> bool {
    return a.x == b.x && a.y == b.y && a.width == b.width && a.height == b.height;
}

check_characters :: () {
    LETTER_A :: 65;
    LETTER_B :: 66;
    SNOWMAN :: 0x2603;
    font, error := load_font(NOTO_SANS, 32, .[LETTER_B, SNOWMAN, LETTER_A, LETTER_B]);
    require(!error, error);
    require(font.glyphs.count == 2, "the characters B, snowman, A, B give % glyphs", font.glyphs.count);
    require(font.glyphs[0].value == LETTER_B && font.glyphs[1].value == LETTER_A, "B, snowman, A, B give % and %", font.glyphs[0].value, font.glyphs[1].value);
    require(get_glyph_index(font, LETTER_A) == 1, "A has the number %", get_glyph_index(font, LETTER_A));
    require(get_glyph_info(font, SNOWMAN).value == LETTER_B, "without ? a missing character shows %", get_glyph_info(font, SNOWMAN).value);
    unload_font(font);

    font, error = load_font(NOTO_SANS, 32, .[SNOWMAN]);
    require(error.count > 0 && font.id == get_font_default().id, "a font without the wanted characters gives %", font.id);
    question := get_font_default().glyphs[get_glyph_index(get_font_default(), SNOWMAN)].value;
    require(question == #char "?", "the built-in font shows % for a missing character", question);
    print("Wanted characters\n");
}

check_distance_glyphs :: (bytes: [] u8) {
    SIZE :: 32;
    ASCENT_AND_DESCENT :: 1069 + 293;
    LEFT_EDGE :: 85;
    RIGHT_EDGE :: 173;
    PADDING :: 4;
    EDGE_VALUE :: 128;
    VALUE_PER_PIXEL :: 64;
    TOLERANCE :: 1.5;
    glyphs, error := load_font_data(bytes, SIZE, .[#char "l"], .SDF);
    require(!error && glyphs.count == 1, "SDF glyphs give %", error);
    defer unload_font_data(glyphs);
    glyph := glyphs[0];
    scale := cast(float32) SIZE / ASCENT_AND_DESCENT;
    left, right := LEFT_EDGE * scale, RIGHT_EDGE * scale;
    require(glyph.offset_x == cast(s32) floor(left) - PADDING + 1 || glyph.offset_x == cast(s32) floor(left) - PADDING,
            "the SDF glyph starts at %", glyph.offset_x);
    middle := cast(s64) (glyph.image.height / 2 * glyph.image.width);
    for x: 0..glyph.image.width - 1 {
        center := cast(float32) (glyph.offset_x + x) + 0.5;
        distance := min(center - left, right - center);
        expected := clamp(EDGE_VALUE + VALUE_PER_PIXEL * distance, 0, 255);
        value := cast(float32) glyph.image.data[middle + x];
        too_far := abs(distance) >= 2;
        require(abs(value - expected) <= TOLERANCE || (too_far && value == 0), "SDF column % is % instead of %", x, value, expected);
    }
    print("SDF glyphs\n");
}

check_bitmap_glyphs :: (bytes: [] u8) {
    THRESHOLD :: 80;
    smooth, error := load_font_data(bytes, 20, .[], .DEFAULT);
    require(!error, error);
    hard: [] GlyphInfo;
    hard, error = load_font_data(bytes, 20, .[], .BITMAP);
    require(!error && hard.count == smooth.count, "BITMAP gives % glyphs and \"%\"", hard.count, error);
    for smooth for value, pixel: it.image.data {
        expected: u8 = ifx value < THRESHOLD then 0 else 255;
        actual := hard[it_index].image.data[pixel];
        require(actual == expected, "coverage % of character % becomes %", value, it.value, actual);
    }
    unload_font_data(smooth);
    unload_font_data(hard);
    print("BITMAP glyphs\n");
}

check_atlas :: (bytes: [] u8) {
    SIZE :: 24;
    glyphs, error := load_font_data(bytes, SIZE, .[], .DEFAULT);
    require(!error, error);
    defer unload_font_data(glyphs);
    for padding: int.[0, 1, 4] for pack_method: 0..1 {
        atlas, recs, atlas_error := gen_image_font_atlas(glyphs, SIZE, padding, pack_method);
        require(!atlas_error && recs.count == glyphs.count, "the atlas gives % places and \"%\"", recs.count, atlas_error);
        for recs {
            glyph := glyphs[it_index];
            require(it.width == xx glyph.image.width && it.height == xx glyph.image.height, "glyph % has the place %", glyph.value, it);
            if !it.width || !it.height continue;
            left, top := cast(s64) it.x - padding, cast(s64) it.y - padding;
            right, bottom := cast(s64) (it.x + it.width) + padding, cast(s64) (it.y + it.height) + padding;
            require(left >= 0 && top >= 0 && right <= atlas.width && bottom <= atlas.height, "glyph % lies outside at %", glyph.value, it);
            for y: top..bottom - 1 for x: left..right - 1 {
                inside := x >= left + padding && x < right - padding && y >= top + padding && y < bottom - padding;
                expected: u8 = ifx inside then glyph.image.data[(y - top - padding) * glyph.image.width + x - left - padding] else 0;
                color := get_image_color(atlas, xx x, xx y);
                corner := x >= atlas.width - 3 && y >= atlas.height - 3;
                require(color.a == expected || corner, "method % with padding % shows alpha % instead of % around character %", pack_method, padding, color.a, expected, glyph.value);
            }
        }
        array_free(recs);
        unload_image(atlas);
    }
    print("Atlas in rows and packed tightly\n");
}

check_packing :: () {
    COUNT :: 64;
    SIDE :: 8;
    LINE :: 32;
    glyphs := NewArray(COUNT, GlyphInfo);
    defer unload_font_data(glyphs);
    for * glyphs {
        it.image = gen_image_color(SIDE, SIDE, PURE_WHITE);
        image_format(*it.image, .UNCOMPRESSED_GRAYSCALE);
    }
    bottoms: [2] float32;
    for * bottom, pack_method: bottoms {
        atlas, recs, error := gen_image_font_atlas(glyphs, LINE, 0, pack_method);
        require(!error && atlas.width < COUNT * SIDE, "method % gives a picture of % pixels width and \"%\"", pack_method, atlas.width, error);
        for recs bottom.* = max(bottom.*, it.y + it.height);
        if pack_method == 0 for recs require((cast(s64) it.y) % LINE == 0, "row packing puts character % at %, which is no line of % pixels", it_index, it.y, LINE);
        array_free(recs);
        unload_image(atlas);
    }
    require(bottoms[0] > LINE, "row packing uses only % pixels of height", bottoms[0]);
    require(bottoms[1] < LINE, "tight packing uses % pixels of height for squares of % pixels", bottoms[1], SIDE);
    print("Small glyphs in rows and packed tightly\n");
}

font_of_letters :: () -> Font {
    image := picture_of_letters();
    defer unload_image(image);
    font, error := load_font_from_image(image, Library.MAGENTA, #char "A");
    require(!error, error);
    return font;
}

LETTERS_BDF :: #string BDF
STARTFONT 2.1
FONT letters
SIZE 7 75 75
FONTBOUNDINGBOX 4 7 -1 -2
STARTPROPERTIES 2
FONT_ASCENT 5
FONT_DESCENT 2
ENDPROPERTIES
CHARS 2
STARTCHAR A
ENCODING 65
SWIDTH 480 0
DWIDTH 6 0
BBX 3 4 0 0
BITMAP
40
A0
E0
A0
ENDCHAR
STARTCHAR g
ENCODING 103
SWIDTH 480 0
DWIDTH 4 0
BBX 2 5 -1 -2
BITMAP
C0
C0
40
40
C0
ENDCHAR
ENDFONT
BDF

font_of_bdf :: () -> Font {
    font, error := load_font_from_memory("bdf", cast([] u8) LETTERS_BDF, 7);
    require(!error, error);
    return font;
}

exported_source :: (font: Font, file_name: string) -> string {
    source: string;
    keep :: (path: string, text: string, user_data: *void) -> bool {
        source := cast(*string) user_data;
        source.* = copy_string(text);
        return true;
    }
    set_save_file_text_callback(keep, *source);
    export_font_as_code(font, file_name);
    return source;
}

picture_of_letters :: () -> Image {
    KEY :: Library.MAGENTA;
    image := gen_image_color(12, 11, KEY);
    image_draw_rectangle(*image, 1, 1, 2, 4, PURE_RED);
    image_draw_rectangle(*image, 4, 1, 3, 4, PURE_GREEN);
    image_draw_rectangle(*image, 1, 6, 2, 4, PURE_BLUE);
    image_draw_rectangle(*image, 3, 6, 2, 4, PURE_WHITE);
    return image;
}

check_picture_font :: () -> Font {
    font := font_of_letters();
    RECS :: Rectangle.[.{1, 1, 2, 4}, .{4, 1, 3, 4}, .{1, 6, 4, 4}];
    require(font.base_size == 4 && font.glyphs.count == 3, "the picture gives the size % and % characters", font.base_size, font.glyphs.count);
    for RECS require(same_place(font.recs[it_index], it) && font.glyphs[it_index].value == #char "A" + it_index, "character % of the picture is % at %", it_index, font.glyphs[it_index].value, font.recs[it_index]);
    area := measure_text(font, "ABC", 8, 0);
    require(area.x == 18 && area.y == 8, "ABC measures %", area);
    return font;
}

FNT_WITH_TWO_PAGES :: #string FNT
info face="Two pages" size=6 bold=0 italic=0
common lineHeight=6 base=5 scaleW=8 scaleH=8 pages=2 packed=0
page id=0 file="first.png"
page id=1 file="second.png"
chars count=2
char id=65 x=1 y=2 width=3 height=2 xoffset=0 yoffset=1 xadvance=4 page=0 chnl=15
char id=66 x=4 y=5 width=2 height=3 xoffset=1 yoffset=2 xadvance=5 page=1 chnl=15
FNT

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

save_page :: (name: string, x: int, y: int, width: int, height: int, color: Color) {
    image := gen_image_color(8, 8, BLANK);
    image_draw_rectangle(*image, x, y, width, height, color);
    ok, error := export_image(image, in_folder(name));
    require(ok, error);
    unload_image(image);
}

check_fnt_font :: () -> Font {
    save_page("first.png", 1, 2, 3, 2, PURE_RED);
    save_page("second.png", 4, 5, 2, 3, PURE_GREEN);
    saved, unsaved := save_file_text(in_folder("two.fnt"), FNT_WITH_TWO_PAGES);
    require(saved, unsaved);

    font, error := load_font(in_folder("two.fnt"));
    require(!error, error);
    require(font.base_size == 6 && font.glyphs.count == 2, "the FNT file gives the size % and % characters", font.base_size, font.glyphs.count);
    b := get_glyph_info(font, 66);
    require(b.offset_x == 1 && b.offset_y == 2 && b.advance_x == 5 && b.image.width == 2 && b.image.height == 3, "B of the FNT file is %", b);
    require(color_is_equal(get_image_color(b.image, 1, 2), PURE_GREEN), "the picture of B has the color %", get_image_color(b.image, 1, 2));
    area := measure_text(font, "AB", 6, 0);
    require(area.x == 9, "AB of the FNT file is % wide", area.x);

    only_b:, error = load_font(in_folder("two.fnt"), 32, .[66]);
    require(!error && only_b.glyphs.count == 1 && only_b.glyphs[0].value == 66 && only_b.base_size == 6, "only B gives % characters and \"%\"", only_b.glyphs.count, error);
    unload_font(only_b);
    print("FNT files with two pages\n");
    return font;
}

expect_same_font :: (copy: Font, original: Font, what: string) {
    require(is_font_valid(copy) && !copy.id, "% cannot be used", what);
    require(copy.base_size == original.base_size && copy.glyphs.count == original.glyphs.count, "% has the size % and % characters", what, copy.base_size, copy.glyphs.count);
    for original.glyphs {
        glyph, rec := copy.glyphs[it_index], copy.recs[it_index];
        same_values := glyph.value == it.value && glyph.offset_x == it.offset_x && glyph.offset_y == it.offset_y && glyph.advance_x == it.advance_x;
        same_picture := cast(string) glyph.image.data == cast(string) it.image.data;
        require(same_values, "character % of % is % with the offsets %, % and the advance %", it.value, what, glyph.value, glyph.offset_x, glyph.offset_y, glyph.advance_x);
        require(same_place(rec, original.recs[it_index]) && same_picture, "character % of % has another picture at %", it.value, what, rec);
    }
}

check_export :: () {
    letters, bdf := font_of_letters(), font_of_bdf();
    before := live_allocations();
    copy, error := load_letters_2_font();
    require(!error, error);
    expect_same_font(copy, letters, "the compiled picture font");
    small:, error = load_small_letters_font();
    require(!error, error);
    expect_same_font(small, bdf, "the compiled BDF font");
    a, g := small.glyphs[0], small.glyphs[1];
    require(a.offset_x == 0 && a.offset_y == 1 && a.advance_x == 6, "A of the compiled BDF font has the offsets %, % and the advance %", a.offset_x, a.offset_y, a.advance_x);
    require(g.offset_x == -1 && g.offset_y == 2 && g.advance_x == 4, "g of the compiled BDF font has the offsets %, % and the advance %", g.offset_x, g.offset_y, g.advance_x);
    unload_font(copy);
    unload_font(small);
    after := live_allocations();
    require(after == before, "the compiled fonts leave % allocations", after - before);
    unload_font(letters);
    unload_font(bdf);
    print("Compiled fonts\n");
}

open :: () {
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    require(ok, error);
}

begin :: () {
    ok, error := begin_drawing();
    require(ok, error);
    clear_background(PAPER);
}

write :: (font: Font, text: string, x: float32, y: float32, size: float32) {
    ok, error := draw_text(font, text, .{x, y}, size, 0, PURE_WHITE);
    require(ok, "\"%\" was not drawn: %", text, error);
}

finish :: () -> Image {
    ok, error := end_drawing();
    require(ok, error);
    shown:, error = load_image_from_screen();
    require(shown.width == WIDTH && shown.height == HEIGHT, "the window shows %x%: %", shown.width, shown.height, error);
    return shown;
}

expect :: (shown: Image, x: s32, y: s32, expected: Color, what: string, tolerance := 0) {
    actual := get_image_color(shown, x, y);
    off := max(abs(cast(s64) actual.r - expected.r), abs(cast(s64) actual.g - expected.g), abs(cast(s64) actual.b - expected.b));
    require(off <= tolerance, "% at %, % is % instead of %", what, x, y, actual, expected);
}

expect_letters :: (picture: Font, fnt: Font, smooth: Font) {
    begin();
    write(picture, "AB\nC", 10, 10, 8);
    write(fnt, "AB", 60, 10, 12);
    write(smooth, "C", 100, 10, 32);
    shown := finish();
    defer unload_image(shown);
    expect(shown, 13, 17, PURE_RED, "A of the picture");
    expect(shown, 14, 10, PURE_GREEN, "B of the picture");
    expect(shown, 20, 10, PAPER, "the paper beside B");
    expect(shown, 13, 20, PURE_BLUE, "the left half of C");
    expect(shown, 14, 27, PURE_WHITE, "the right half of C");
    expect(shown, 60, 12, PURE_RED, "A of the FNT file");
    expect(shown, 60, 11, PAPER, "the paper above A");
    expect(shown, 70, 14, PURE_GREEN, "B of the FNT file");
    expect(shown, 73, 19, PURE_GREEN, "the last pixel of B");
    expect(shown, 74, 19, PAPER, "the paper beside B of the FNT file");
    MIXED :: Color.{143, 143, 255, 255};
    expect(shown, 116, 26, MIXED, "the middle of C with .BILINEAR", tolerance = 2);
    edge := get_image_color(shown, 100, 26);
    require(edge.r <= PAPER.r, "the key color shows at the edge of C: %", edge);
}

check_smaller_levels :: () {
    KEY :: Library.MAGENTA;
    image := gen_image_color(18, 18, KEY);
    defer unload_image(image);
    for y: 0..15 for x: 0..15 {
        image_draw_pixel(*image, 1 + x, 1 + y, ifx (x + y) & 1 then PURE_WHITE else BLACK);
    }
    font, error := load_font_from_image(image, KEY, #char "A");
    require(!error, error);
    defer unload_font(font);
    ok:, error = gen_texture_mipmaps(*font.texture);
    require(ok && font.texture.mipmaps > 1, "the font has % levels: %", font.texture.mipmaps, error);
    ok, error = set_texture_filter(font.texture, .TRILINEAR);
    require(ok, error);
    begin();
    write(font, "A", 20, 20, 4);
    shown := finish();
    defer unload_image(shown);
    expect(shown, 21, 21, .{128, 128, 128, 255}, "a small checkerboard with .TRILINEAR", tolerance = 2);
    expect(shown, 22, 22, .{128, 128, 128, 255}, "a small checkerboard with .TRILINEAR", tolerance = 2);
}

own_font :: (bytes: [] u8, size: s32) -> Font {
    glyphs, error := load_font_data(bytes, size, .[], .DEFAULT);
    require(!error, error);
    font := Font.{base_size = size, glyphs = glyphs};
    atlas: Image;
    atlas, font.recs, error = gen_image_font_atlas(glyphs, size, 2, 1);
    require(!error, error);
    font.texture, error = load_texture_from_image(atlas);
    require(!error, error);
    unload_image(atlas);
    return font;
}

check_own_font :: (bytes: [] u8) {
    SIZE :: 24;
    loaded, error := load_font(NOTO_SANS, SIZE);
    require(!error, error);
    defer unload_font(loaded);
    starts_the_list_of_unloaded_fonts := own_font(bytes, SIZE);
    unload_font(starts_the_list_of_unloaded_fonts);
    before := live_allocations();
    own := own_font(bytes, SIZE);
    require(is_font_valid(own) && measure_text(own, "AVA é", SIZE, 1) == measure_text(loaded, "AVA é", SIZE, 1), "an own font measures %", measure_text(own, "AVA é", SIZE, 1));
    pictures: [2] Image;
    for Font.[loaded, own] {
        begin();
        write(it, "Own é font\n123", 10, 10, SIZE * 2);
        pictures[it_index] = finish();
    }
    require(cast(string) pictures[0].data == cast(string) pictures[1].data, "an own font draws another picture than load_font");
    for pictures unload_image(it);

    copy := own;
    ok:, error = unload_font(own);
    require(ok, error);
    after := live_allocations();
    require(after == before, "unload_font leaves % allocations of an own font", after - before);
    ok, error = unload_font(copy);
    require(!ok && error.count > 0 && !is_font_valid(copy), "a second unload_font of an own font gives \"%\"", error);
    begin();
    ok, error = draw_text(copy, "x", .{10, 10}, SIZE, 0);
    require(!ok && error.count > 0, "an unloaded own font was drawn");
    end_drawing();
    print("Own font\n");
}

unload_once :: (font: Font, what: string) {
    LISTS :: 2;
    owned := LISTS;
    for font.glyphs if it.image.data owned += 1;
    before := live_allocations();
    ok, error := unload_font(font);
    require(ok && !error, "unload_font of % gives \"%\"", what, error);
    freed := before - live_allocations();
    require(freed >= owned, "unload_font of % frees % of % allocations", what, freed, owned);
}

expect_unloaded :: (copy: Font, what: string) {
    before := live_allocations();
    require(!is_font_valid(copy) && measure_text(copy, "A", 24, 0).x == 0, "% can still be measured", what);
    ok, error := unload_font(copy);
    require(!ok && error.count > 0, "a second unload_font of % gives % and \"%\"", what, ok, error);
    after := live_allocations();
    require(after == before, "a second unload_font of % frees % allocations", what, before - after);
}

check_font_without_texture :: (bytes: [] u8) {
    SIZE :: 24;
    font := Font.{base_size = SIZE};
    error: string;
    font.glyphs, error = load_font_data(bytes, SIZE, .[#char "A", #char "V"], .DEFAULT);
    require(!error, error);
    atlas: Image;
    atlas, font.recs, error = gen_image_font_atlas(font.glyphs, SIZE, 0, 0);
    require(!error, error);
    unload_image(atlas);
    require(measure_text(font, "AV", SIZE, 0).x == xx (font.glyphs[0].advance_x + font.glyphs[1].advance_x), "a font without a texture measures %", measure_text(font, "AV", SIZE, 0));
    unload_once(font, "a font without a texture");
}

check_place_of_an_unloaded_font :: (bytes: [] u8, textured: bool) {
    SIZE :: 24;
    pixel := gen_image_color(1, 1, PURE_WHITE);
    defer unload_image(pixel);
    memory: Pool;
    set_allocators(*memory);
    defer release(*memory);
    push_allocator(.{pool_allocator_proc, *memory});

    glyphs, error := load_font_data(bytes, SIZE, .[#char "A"], .DEFAULT);
    require(!error, error);
    for 1..4 {
        if it > 1 glyphs[0] = .{value = #char "A", advance_x = 12};
        font := Font.{base_size = SIZE, glyphs = glyphs, recs = NewArray(1, Rectangle)};
        if textured {
            font.texture, error = load_texture_from_image(pixel);
            require(!error, error);
        }
        width := measure_text(font, "A", SIZE, 0).x;
        require(width == xx glyphs[0].advance_x, "font % at the same place measures %", it, width);
        ok:, error = unload_font(font);
        require(ok, "font % at the same place gives \"%\"", it, error);
    }
}

check_many_fonts :: () {
    ROUNDS :: 100;
    COUNT :: 64;
    pixel := gen_image_color(1, 1, PURE_WHITE);
    defer unload_image(pixel);
    before := live_allocations();
    for 1..ROUNDS for textured: bool.[true, false] {
        font := Font.{base_size = 24, glyphs = NewArray(COUNT, GlyphInfo), recs = NewArray(COUNT, Rectangle)};
        if textured {
            error: string;
            font.texture, error = load_texture_from_image(pixel);
            require(!error, error);
        }
        unload_once(font, "a font with glyphs of the program");
    }
    after := live_allocations();
    require(after == before, "fonts with glyphs of the program leave % allocations", after - before);
    print("Many fonts\n");
}

check_own_fonts_after_the_window :: (bytes: [] u8) {
    SIZE :: 24;
    open();
    unloaded, left, kept := own_font(bytes, SIZE), own_font(bytes, SIZE), own_font(bytes, SIZE);
    unload_once(unloaded, "an own font in its window");
    check_many_fonts();
    check_place_of_an_unloaded_font(bytes, textured = true);
    close_window();
    expect_unloaded(unloaded, "an own font that lost its window");
    unload_once(left, "an own font after its window");
    expect_unloaded(left, "an own font after its window");

    open();
    next := own_font(bytes, SIZE);
    expect_unloaded(unloaded, "an own font of the first window");
    expect_unloaded(left, "an own font of the first window");
    require(!is_font_valid(kept), "an own font of the first window can be drawn in the second one");
    unload_once(kept, "an own font in the second window");
    expect_unloaded(kept, "an own font in the second window");
    begin();
    write(next, "next", 10, 10, SIZE);
    unload_image(finish());
    unload_once(next, "the own font of the second window");
    close_window();
    print("Own fonts after their window\n");
}

check_built_in_texture :: () {
    default := get_font_default();
    image, error := load_image_from_texture(default.texture);
    require(!error && image.width == default.texture.width && image.height == default.texture.height, "the built-in texture gives \"%\"", error);
    defer unload_image(image);
    rec := get_glyph_atlas_rec(default, #char "A");
    glyph := get_glyph_info(default, #char "A");
    for y: 0..glyph.image.height - 1 for x: 0..glyph.image.width - 1 {
        seen, expected := get_image_color(image, cast(s32) rec.x + x, cast(s32) rec.y + y), get_image_color(glyph.image, x, y);
        require(seen.a == expected.a, "pixel %, % of A has the alpha % in the texture and % in the glyph", x, y, seen.a, expected.a);
    }
    ok:, error = unload_texture(default.texture);
    require(!ok && error.count > 0 && is_texture_valid(default.texture), "unload_texture freed the built-in font");
    print("Texture of the built-in font\n");
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-more-fonts-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    bytes, unreadable := load_file_data(NOTO_SANS);
    require(!unreadable, unreadable);

    check_characters();
    check_distance_glyphs(bytes);
    check_bitmap_glyphs(bytes);
    check_atlas(bytes);
    check_packing();
    check_font_without_texture(bytes);
    check_place_of_an_unloaded_font(bytes, textured = false);
    fnt := check_fnt_font();
    picture, smooth := check_picture_font(), check_picture_font();
    textures := u64.[fnt.texture.id, picture.texture.id, smooth.texture.id];
    for textures require(it != 0, "a font without a window has no texture");

    open();
    ok, error := set_texture_filter(smooth.texture, .BILINEAR);
    require(ok, error);
    expect_letters(picture, fnt, smooth);
    check_smaller_levels();
    check_own_font(bytes);
    check_built_in_texture();
    check_export();
    close_window();
    open();
    expect_letters(picture, fnt, smooth);
    print("Same fonts in two windows\n");
    for Font.[fnt, picture, smooth] {
        ok, error = unload_font(it);
        require(ok, error);
    }
    close_window();
    check_own_fonts_after_the_window(bytes);
    array_free(bytes);
    Temporary.remove_temp_dir(*folder);
    print("PASS fonts\n");
}
