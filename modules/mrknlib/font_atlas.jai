gen_image_font_atlas :: (glyphs: [] GlyphInfo, font_size: int, padding: int, pack_method: int) -> Image, [] Rectangle, string {
    error := atlas_error(glyphs, font_size, padding, pack_method);
    if error return .{}, .[], error;
    places := NewArray(glyphs.count, Rectangle);
    size: Atlas_Size;
    size, error = atlas_size(glyphs, font_size, padding);
    if !error {
        bottom := ifx pack_method == ROWS then pack_rows(glyphs, places, font_size, padding, size.width) else
            pack_tightly(glyphs, places, padding, size.width);
        while size.height <= LARGEST_FONT_TEXTURE && (size.height < bottom || corner_is_taken(places, size)) size.height *= 2;
        if size.height > LARGEST_FONT_TEXTURE error = TOO_LARGE;
    }
    atlas: Image;
    if !error atlas, error = white_picture(glyphs, places, size, white_corner = true);
    if error {
        array_free(places);
        return .{}, .[], error;
    }
    return atlas, places, "";
}

#scope_module

White_Texel :: struct {
    gray: u8 = 255;
    alpha: u8;
}

Atlas_Size :: struct {
    width, height: s64;
}

place_font_glyphs :: (loaded: *Loaded_Font) -> error: string {
    using loaded.font;
    recs = NewArray(glyphs.count, Rectangle);
    size, error := atlas_size(glyphs, base_size, glyph_padding);
    if error return error;
    size.height = pack_rows(glyphs, recs, base_size, glyph_padding, size.width);
    if corner_is_taken(recs, size) size.height += CORNER + glyph_padding;
    if size.height > LARGEST_FONT_TEXTURE return TOO_LARGE;
    loaded.white_corner = true;
    texture = .{width = xx size.width, height = xx size.height, format = .UNCOMPRESSED_GRAY_ALPHA};
    return "";
}

alpha_picture :: (glyphs: [] GlyphInfo, places: [] Rectangle, size: Atlas_Size, white_corner: bool) -> [] u8, error: string {
    alphas, error := allocate_bytes(size.width * size.height);
    if error return .[], error;
    memset(alphas.data, 0, alphas.count);
    for glyph, index: glyphs {
        image := glyph.image;
        if !image.data continue;
        x, y: s64 = xx places[index].x, xx places[index].y;
        for row: 0..cast(s64) image.height - 1 {
            target := alphas.data + (y + row) * size.width + x;
            if image.format == .UNCOMPRESSED_GRAYSCALE {
                memcpy(target, image.data.data + row * image.width, image.width);
                continue;
            }
            source := pixels_as(image.data, White_Texel).data + row * image.width;
            for column: 0..cast(s64) image.width - 1 target[column] = source[column].alpha;
        }
    }
    if white_corner for row: size.height - CORNER..size.height - 1 {
        memset(alphas.data + (row + 1) * size.width - CORNER, 255, CORNER);
    }
    return alphas, "";
}

white_picture :: (glyphs: [] GlyphInfo, places: [] Rectangle, size: Atlas_Size, white_corner: bool) -> Image, error: string {
    alphas, error := alpha_picture(glyphs, places, size, white_corner);
    if error return .{}, error;
    defer array_free(alphas);
    image:, error = white_with(alphas, size);
    return image, error;
}

white_with :: (alphas: [] u8, size: Atlas_Size) -> Image, error: string {
    image, error := blank_image(size.width, size.height, .UNCOMPRESSED_GRAY_ALPHA);
    if error return .{}, error;
    for * pixels_as(image.data, White_Texel) it.* = .{alpha = alphas[it_index]};
    return image, "";
}

#scope_file

#import "Basic";
Sort :: #import "Sort";

ROWS :: 0;
TIGHT :: 1;
CORNER :: 3;
SMALLEST_WIDTH :: 4;
SPARE_AREA : float32 : 1.2;
MOST_PADDING :: 1024;
TOO_LARGE :: #run tprint("The font needs a texture with more than % pixels in one direction. Choose a smaller size or fewer characters.", LARGEST_FONT_TEXTURE);

atlas_error :: (glyphs: [] GlyphInfo, font_size: s64, padding: s64, pack_method: s64) -> error: string {
    if !glyphs return "Provide glyphs for the atlas.";
    if font_size < 1 || font_size > LARGEST_FONT_TEXTURE return "The font size must be positive.";
    if padding < 0 || padding > MOST_PADDING return tprint("The padding must be 0 to % pixels.", MOST_PADDING);
    if pack_method != ROWS && pack_method != TIGHT return "Choose pack method 0 for rows or 1 for tight packing.";
    for glyphs {
        if !it.image.data.data continue;
        valid, invalid := is_image_valid(it.image);
        if !valid return tprint("The picture of glyph % has an error. %", it_index, invalid);
        if it.image.format != .UNCOMPRESSED_GRAYSCALE && it.image.format != .UNCOMPRESSED_GRAY_ALPHA {
            return tprint("The picture of glyph % must have the format UNCOMPRESSED_GRAYSCALE or UNCOMPRESSED_GRAY_ALPHA.", it_index);
        }
    }
    return "";
}

atlas_size :: (glyphs: [] GlyphInfo, font_size: s64, padding: s64) -> Atlas_Size, error: string {
    total, widest := 0, 0;
    for glyphs {
        total += it.image.width + 2 * padding;
        widest = max(widest, cast(s64) it.image.width);
    }
    area := cast(float32) (total * (font_size + 2 * padding)) * SPARE_AREA;
    width := SMALLEST_WIDTH;
    while xx (width * width) < area && width < LARGEST_FONT_TEXTURE width *= 2;
    height := ifx area < xx (width * width / 2) then width / 2 else width;
    while width <= widest + 3 * padding width *= 2;
    return .{width, height}, ifx width > LARGEST_FONT_TEXTURE then TOO_LARGE else "";
}

pack_rows :: (glyphs: [] GlyphInfo, places: [] Rectangle, font_size: s64, padding: s64, width: s64) -> bottom: s64 {
    x, y, tallest := padding, padding, font_size;
    for glyphs {
        if x > padding && x >= width - it.image.width - 2 * padding {
            x = padding;
            y += max(font_size + 2 * padding, tallest + padding);
            tallest = font_size;
        }
        places[it_index] = .{xx x, xx y, xx it.image.width, xx it.image.height};
        tallest = max(tallest, cast(s64) it.image.height);
        x += it.image.width + 2 * padding;
    }
    return y + tallest + padding;
}

Step :: struct {
    x, y, width: s64;
}

pack_tightly :: (glyphs: [] GlyphInfo, places: [] Rectangle, padding: s64, width: s64) -> bottom: s64 {
    order := NewArray(glyphs.count, *GlyphInfo);
    defer array_free(order);
    for glyphs order[it_index] = *glyphs[it_index];
    Sort.quick_sort(order, larger_first);

    skyline: [..] Step;
    defer array_free(skyline);
    array_add(*skyline, .{width = width});
    bottom := 0;
    for order {
        needed := Atlas_Size.{it.image.width + 2 * padding, it.image.height + 2 * padding};
        first, y := lowest_step(skyline, needed.width, width);
        places[it - glyphs.data] = .{xx (skyline[first].x + padding), xx (y + padding), xx it.image.width, xx it.image.height};
        raise(*skyline, first, y + needed.height, needed.width);
        bottom = max(bottom, y + needed.height);
    }
    return bottom;
}

larger_first :: (a: *GlyphInfo, b: *GlyphInfo) -> s64 {
    if a.image.height != b.image.height return b.image.height - a.image.height;
    if a.image.width != b.image.width return b.image.width - a.image.width;
    return a - b;
}

lowest_step :: (skyline: [] Step, needed_width: s64, width: s64) -> first: s64, y: s64 {
    first, lowest := 0, -1;
    for step, index: skyline {
        if step.x + needed_width > width break;
        y := 0;
        for index..skyline.count - 1 {
            if skyline[it].x >= step.x + needed_width break;
            y = max(y, skyline[it].y);
        }
        if lowest < 0 || y < lowest first, lowest = index, y;
    }
    return first, lowest;
}

raise :: (skyline: *[..] Step, first: s64, y: s64, width: s64) {
    if !width return;
    x := skyline.*[first].x;
    while first < skyline.count {
        step := *skyline.*[first];
        if step.x >= x + width break;
        covered := x + width - step.x;
        if step.width > covered {
            step.x += covered;
            step.width -= covered;
            break;
        }
        array_ordered_remove_by_index(skyline, first);
    }
    array_insert_at(skyline, .{x, y, width}, first);
}

corner_is_taken :: (places: [] Rectangle, size: Atlas_Size) -> bool {
    if size.height < CORNER return true;
    left, top: float32 = xx (size.width - CORNER), xx (size.height - CORNER);
    for places if it.x + it.width > left && it.y + it.height > top return true;
    return false;
}
