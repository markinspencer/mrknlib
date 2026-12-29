export_font_as_code :: (font: Font, file_name: string) -> bool, string {
    loaded := find_font(font);
    if !loaded return false, reported(NO_FONT);
    atlas: Image;
    error: string;
    if !font.id atlas, error = load_image_from_texture(font.texture);
    else {
        atlas, error = font_picture(loaded);
        reported(error);
    }
    if error return false, error;
    defer unload_image(atlas);
    if !bytes_per_pixel(atlas.format) return false, reported("Compressed pictures of fonts cannot be written as code.");

    source: String_Builder;
    defer free_buffers(*source);
    write_font(*source, loaded.font, atlas, file_name);
    text := builder_to_string(*source);
    defer free(text);
    saved:, error = save_file_text(file_name, text);
    return saved, error;
}

#scope_file

#import "Basic";
String :: #import "String";

BYTES_PER_LINE :: 16;

write_font :: (source: *String_Builder, font: Font, atlas: Image, file_name: string) {
    name := constant_name(file_name, "_FONT");
    call := to_lower_copy(constant_name(file_name, ""),, temp);
    packed := compress_data(atlas.data);
    defer array_free(packed);

    print_to_builder(source, LOADING, call, name, atlas.data.count, atlas.width, atlas.height, atlas.format, font.base_size, font.glyph_padding);
    print_to_builder(source, "\n#scope_file\n\n#import \"Basic\";\nLibrary :: #import \"mrknlib\";\n\n%_PICTURE :: u8.[", name);
    for packed {
        append(source, ifx it_index % BYTES_PER_LINE == 0 then "\n    " else " ");
        print_to_builder(source, "0x%,", formatInt(it, base = 16, minimum_digits = 2));
    }
    print_to_builder(source, "\n];\n\n%_RECS :: Library.Rectangle.[\n", name);
    for rec: array_view(font.recs, 0, font.glyphs.count) {
        append(source, "    .{");
        for float32.[rec.x, rec.y, rec.width, rec.height] {
            number := tprint("%", formatFloat(it, trailing_width = 9, zero_removal = .YES));
            print_to_builder(source, "%1%2", ifx it_index then ", " else "", String.trim_right(number));
        }
        append(source, "},\n");
    }
    print_to_builder(source, "];\n\n%_GLYPHS :: Library.GlyphInfo.[\n", name);
    for font.glyphs print_to_builder(source, "    .{%, %, %, %, .{}},\n", it.value, it.offset_x, it.offset_y, it.advance_x);
    append(source, "];\n");
}

LOADING :: #string CODE
load_%1_font :: () -> Library.Font, string {
    pixels, error := Library.decompress_data(%2_PICTURE, max_size = %3);
    if error return .{}, error;
    defer array_free(pixels);
    picture := Library.Image.{data = pixels, width = %4, height = %5, format = .%6};
    texture:, error = Library.load_texture_from_image(picture);
    if error return .{}, error;

    font := Library.Font.{base_size = %7, glyph_padding = %8, texture = texture};
    font.recs = array_copy(%2_RECS);
    font.glyphs = array_copy(%2_GLYPHS);
    for * font.glyphs if font.recs[it_index].width && font.recs[it_index].height {
        it.image = Library.image_from_image(picture, font.recs[it_index]);
    }
    return font, "";
}
CODE
