#scope_module

read_picture_file :: (file_name: string, bytes: [] u8, codepoints: [] s32, loaded: *Loaded_Font) -> error: string {
    image, error := decode_image(extension_of(file_name), bytes);
    if error return error;
    defer unload_image(image);
    FIRST_CHARACTER :: 32;
    return read_picture_font(image, MAGENTA, FIRST_CHARACTER, codepoints, loaded);
}

read_picture_font :: (image: Image, key: Color, first_char: s64, codepoints: [] s32, loaded: *Loaded_Font) -> error: string {
    valid, invalid := is_image_valid(image);
    if !valid return invalid;
    if first_char < 0 || first_char > LAST_CODEPOINT return "The first character must be a Unicode codepoint.";
    push_allocator(context.default_allocator);
    using loaded;
    error: string;
    picture, error = image_copy(image_level(image, 0));
    if !error _, error = image_format(*picture, .UNCOMPRESSED_R8G8B8A8);
    if !error error = show_whole_picture(loaded);
    if error return error;

    error = find_characters(picture, key, first_char, *font);
    if error return error;
    for * pixels_as(picture.data, Color) if same_color(it.*, key) it.* = BLANK;
    font.base_size = xx font.recs[0].height;
    first_baseline = font.base_size;
    error = choose_characters(loaded, codepoints);
    if !error error = cut_glyph_images(loaded);
    return error;
}

show_whole_picture :: (using loaded: *Loaded_Font) -> error: string {
    if picture.width > LARGEST_FONT_TEXTURE || picture.height > LARGEST_FONT_TEXTURE {
        return tprint("The picture of a font can have at most % pixels in each direction.", LARGEST_FONT_TEXTURE);
    }
    font.texture = .{width = picture.width, height = picture.height, format = picture.format};
    return "";
}

#scope_file

#import "Basic";

find_characters :: (picture: Image, key: Color, first_char: s64, font: *Font) -> error: string {
    is_gap :: (x: s64, y: s64) -> bool #expand {
        return x >= `picture.width || y >= `picture.height || same_color(`colors[y * `picture.width + x], `key);
    }
    colors := pixels_as(picture.data, Color);
    first := 0;
    while first < colors.count && same_color(colors[first], key) first += 1;
    column_gap, row_gap := first % picture.width, first / picture.width;
    if !column_gap || !row_gap || first == colors.count {
        return "The picture of a font needs a border and gaps in the key color around its characters.";
    }
    height := 0;
    while !is_gap(column_gap, row_gap + height) height += 1;

    glyphs: [..] GlyphInfo;
    recs: [..] Rectangle;
    defer font.glyphs, font.recs = glyphs, recs;
    y := row_gap;
    while y < picture.height {
        x := column_gap;
        while !is_gap(x, y) {
            width := 1;
            while !is_gap(x + width, y) width += 1;
            if first_char + glyphs.count > LAST_CODEPOINT || glyphs.count == MOST_CHARACTERS return "The picture has too many characters.";
            array_add(*glyphs, .{value = xx (first_char + glyphs.count)});
            array_add(*recs, .{xx x, xx y, xx width, xx min(height, picture.height - y)});
            x += width + column_gap;
        }
        y += height + row_gap;
    }
    return "";
}

same_color :: inline (a: Color, b: Color) -> bool {
    return a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a;
}
