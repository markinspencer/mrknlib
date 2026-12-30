#scope_module

is_fnt_file :: (file_name: string, bytes: [] u8) -> bool {
    text := cast(string) bytes;
    return is_file_extension(file_name, "fnt") || String.begins_with(text, "info ") || String.begins_with(text, BINARY_START);
}

read_fnt :: (file_name: string, text: string, codepoints: [] s32, loaded: *Loaded_Font) -> error: string {
    if !text || text.count > MOST_FILE_BYTES return "Expected a nonempty FNT file up to 16 MiB.";
    if String.begins_with(text, BINARY_START) return "This is the binary form of an FNT file. Export the text form.";
    push_allocator(context.default_allocator);
    pages: Pages;
    error := read_description(text, *pages, loaded);
    if !error error = choose_characters(loaded, codepoints);
    if !error error = read_pages(String.path_strip_filename(file_name), pages, loaded);
    if !error error = check_places(loaded);
    if !error error = cut_glyph_images(loaded);
    return error;
}

#scope_file

#import "Basic";
String :: #import "String";

MOST_FILE_BYTES :: 16 * 1024 * 1024;
MOST_PAGES :: 8;
BINARY_START :: "BMF";

Pages :: struct {
    count, width, height: s64;
    files: [MOST_PAGES] string;
}

read_description :: (text: string, pages: *Pages, loaded: *Loaded_Font) -> error: string {
    using loaded.font;
    character_count := -1;
    read_glyphs: [..] GlyphInfo;
    read_recs: [..] Rectangle;
    defer glyphs, recs = read_glyphs, read_recs;

    remaining := text;
    while remaining {
        _, line, following := String.split_from_left(remaining, #char "\n");
        remaining = following;
        _, tag, attributes := String.split_from_left(String.trim(line), #char " ");
        if tag == {
            case "common";
                line_height, first_baseline := number(attributes, "lineHeight"), number(attributes, "base");
                pages.width, pages.height = number(attributes, "scaleW"), number(attributes, "scaleH");
                pages.count = number(attributes, "pages");
                if line_height < 1 || first_baseline == MISSING return "Expected a line height and a base in the FNT file.";
                if pages.count < 1 || pages.count > MOST_PAGES return "Expected 1 to 8 pages in the FNT file.";
                if pages.width < 1 || pages.width > LARGEST_FONT_TEXTURE || pages.height < 1 || pages.count * pages.height > LARGEST_FONT_TEXTURE {
                    return tprint("The pages of the FNT file need a size of 1 to % pixels in all.", LARGEST_FONT_TEXTURE);
                }
                base_size, loaded.first_baseline = xx line_height, xx first_baseline;
            case "page";
                id, file := number(attributes, "id"), attribute(attributes, "file");
                if id < 0 || id >= pages.count || !file return "Expected a number and a file for each page of the FNT file.";
                pages.files[id] = file;
            case "chars";
                character_count = number(attributes, "count");
                if character_count < 1 || character_count > MOST_CHARACTERS return "Expected 1 to 65536 characters in the FNT file.";
            case "char";
                if read_glyphs.count == character_count continue;
                glyph, rec, page, complete := read_character(attributes);
                if !complete return tprint("Character % of the FNT file is incomplete.", read_glyphs.count + 1);
                if page >= pages.count return tprint("Character % of the FNT file is on a missing page.", read_glyphs.count + 1);
                if rec.y + rec.height > xx pages.height return outside_page(glyph.value);
                rec.y += xx (page * pages.height);
                array_add(*read_glyphs, glyph);
                array_add(*read_recs, rec);
        }
    }
    if !pages.count || character_count < 0 return "Expected the lines common, page, chars and char in the FNT file.";
    if read_glyphs.count < character_count return tprint("The FNT file has % of its % characters.", read_glyphs.count, character_count);
    return "";
}

read_character :: (attributes: string) -> GlyphInfo, Rectangle, page: s64, complete: bool {
    id, page := number(attributes, "id"), number(attributes, "page");
    x, y := number(attributes, "x"), number(attributes, "y");
    width, height := number(attributes, "width"), number(attributes, "height");
    offset_x, offset_y := number(attributes, "xoffset"), number(attributes, "yoffset");
    advance := number(attributes, "xadvance");
    complete := id != MISSING && page >= 0 && x >= 0 && y >= 0 && width >= 0 && height >= 0 &&
        offset_x != MISSING && offset_y != MISSING && advance != MISSING;
    glyph := GlyphInfo.{value = to_s32(id), offset_x = to_s32(offset_x), offset_y = to_s32(offset_y), advance_x = to_s32(advance)};
    return glyph, .{xx x, xx y, xx width, xx height}, page, complete;
}

MISSING :: -0x8000_0000;
LARGEST_NUMBER :: LAST_CODEPOINT;

number :: (attributes: string, name: string) -> s64 {
    text := attribute(attributes, name);
    value, ok, rest := string_to_int(text);
    return ifx ok && !rest && value >= -LARGEST_NUMBER && value <= LARGEST_NUMBER then value else MISSING;
}

attribute :: (attributes: string, wanted: string) -> string {
    remaining := attributes;
    while true {
        named, name, rest := String.split_from_left(remaining, #char "=");
        if !named return "";
        quoted := rest && rest[0] == #char "\"";
        if quoted rest = String.slice(rest, 1, rest.count - 1);
        _, value, following := String.split_from_left(rest, ifx quoted then #char "\"" else #char " ");
        if String.trim(name) == wanted return value;
        remaining = following;
    }
    return "";
}

read_pages :: (folder: string, pages: Pages, loaded: *Loaded_Font) -> error: string {
    pictures: [MOST_PAGES] Image;
    defer for pictures unload_image(it);
    only_gray := true;
    for file, page: array_view(pages.files, 0, pages.count) {
        if !file return tprint("The FNT file names no picture for page %.", page);
        path := tprint("%1%2", folder, file);
        bytes, unreadable := read_file_data(path);
        if unreadable return unreadable;
        defer array_free(bytes);
        error: string;
        pictures[page], error = decode_image(extension_of(path), bytes);
        if error return tprint("The picture % has an error. %", path, error);
        width, height := pictures[page].width, pictures[page].height;
        if width != pages.width || height != pages.height {
            return tprint("The picture % has %x% pixels. The FNT file says %x%.", path, width, height, pages.width, pages.height);
        }
        if pictures[page].format != .UNCOMPRESSED_GRAYSCALE only_gray = false;
    }
    for * array_view(pictures, 0, pages.count) {
        _, error := image_decompress(it);
        if it.format == .UNCOMPRESSED_GRAYSCALE error = turn_gray_into_alpha(it);
        if !error && !only_gray _, error = image_format(it, .UNCOMPRESSED_R8G8B8A8);
        if error return error;
    }
    error := join_pages(pages, pictures, loaded);
    return error;
}

join_pages :: (pages: Pages, pictures: [] Image, loaded: *Loaded_Font) -> error: string {
    if pages.count == 1 {
        loaded.picture = pictures[0];
        pictures[0] = .{};
        return show_whole_picture(loaded);
    }
    error: string;
    loaded.picture, error = blank_image(pages.width, pages.count * pages.height, pictures[0].format);
    if error return error;
    for picture, page: array_view(pictures, 0, pages.count) {
        for y: 0..cast(s64) picture.height - 1 {
            source := image_row(picture, y);
            memcpy(image_row(loaded.picture, page * pages.height + y).data, source.data, source.count);
        }
    }
    return show_whole_picture(loaded);
}

turn_gray_into_alpha :: (image: *Image) -> error: string {
    white, error := blank_image(image.width, image.height, .UNCOMPRESSED_GRAY_ALPHA);
    if error return error;
    for * pixels_as(white.data, White_Texel) it.* = .{alpha = image.data[it_index]};
    unload_image(image.*);
    image.* = white;
    return "";
}

check_places :: (loaded: *Loaded_Font) -> error: string {
    for loaded.font.recs {
        inside := it.x + it.width <= xx loaded.picture.width && it.y + it.height <= xx loaded.picture.height;
        if !inside return outside_page(loaded.font.glyphs[it_index].value);
    }
    return "";
}

outside_page :: (codepoint: s32) -> error: string {
    return tprint("Character % lies outside its page.", codepoint);
}
