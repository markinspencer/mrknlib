decode_pep :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    layout, unreadable := read_pep_layout(bytes);
    if unreadable return .{}, unreadable;
    using layout;
    size, size_error := get_pixel_data_size(xx width, xx height, PixelFormat.UNCOMPRESSED_R8G8B8A8);
    if size_error return .{}, size_error;
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;

    indices := allocate_bytes(width * height);
    if !indices return .{}, OUT_OF_MEMORY;
    defer array_free(indices);
    damage := decode_pep_pixels(pixels, width, color_count, model, indices);
    if damage return .{}, damage, size;

    image, error := blank_image(xx width, xx height, PixelFormat.UNCOMPRESSED_R8G8B8A8);
    if error return .{}, error;
    colors := cast(*u32) image.data.data;
    for indices colors[it_index] = palette[it];
    return image, "", size;
}

encode_pep :: (image: Image) -> [] u8, error: string {
    if max(image.width, image.height) > MOST_PEP_EDGE return .[], "A PEP image can have at most 4096 pixels on each edge.";
    count := cast(s64) image.width * image.height;
    indices := allocate_bytes(count);
    if !indices return .[], OUT_OF_MEMORY;
    defer array_free(indices);
    layout, too_many := index_pep_colors(.{count, cast(*u32) image.data.data}, indices);
    if too_many return .[], too_many;
    layout.width, layout.height = image.width, image.height;

    best, trial := allocate_bytes(4 * count + MOST_PEP_EXTRA), allocate_bytes(4 * count + MOST_PEP_EXTRA);
    defer { array_free(best); array_free(trial); }
    if !best || !trial return .[], OUT_OF_MEMORY;
    for model: 0..PEP_MODELS-1 {
        size, complete := encode_pep_pixels(indices, layout.width, layout.color_count, model, trial);
        if !complete || (layout.pixels && size >= layout.pixels.count) continue;
        best, trial = trial, best;
        layout.pixels = array_view(best, 0, size);
        layout.model = model;
    }
    if !layout.pixels return .[], "The PEP format cannot hold this image.";
    bytes, error := write_pep_layout(layout);
    return bytes, error;
}

#scope_file

#import "Basic";
#import "Math";

MOST_PEP_EDGE :: 4096;
MOST_PEP_COLORS :: 256;
MOST_PEP_EXTRA :: 64;
MOST_PEP_HEADER :: 2 + 3 + 5 + 1 + 4 * MOST_PEP_COLORS;
PEP_EIGHT_BIT_CHANNELS :: 3 << 2;
PEP_SMALL :: 0x10;
PEP_WITHOUT_ALPHA :: 0x20;
PEP_BLACK_AND_WHITE :: 0x40;
BLACK : u32 : 0xff00_0000;
WHITE : u32 : 0xffff_ffff;

Pep_Layout :: struct {
    width, height: s64;
    model: s64;
    color_count: s64;
    palette: [MOST_PEP_COLORS] u32;
    pixels: [] u8;
}

read_pep_layout :: (bytes: [] u8) -> Pep_Layout, error: string {
    layout: Pep_Layout;
    reader := Byte_Reader.{bytes = bytes};
    flags := read_byte(*reader);
    layout.model = read_byte(*reader);
    if layout.model >= PEP_MODELS return .{}, "The PEP data uses an unknown model.";
    if flags & PEP_SMALL {
        layout.width = 1 + cast(s64) read_byte(*reader);
        layout.height = 1 + cast(s64) read_byte(*reader);
    } else {
        edges := (read_big16(*reader) << 8) | read_byte(*reader);
        layout.width, layout.height = 1 + (edges >> 12), 1 + (edges & 0xfff);
    }
    size := read_pep_size(*reader);
    if flags & PEP_BLACK_AND_WHITE {
        layout.color_count = 2;
        layout.palette[0], layout.palette[1] = BLACK, WHITE;
    } else {
        count := cast(s64) read_byte(*reader);
        layout.color_count = ifx count then count else MOST_PEP_COLORS;
        read_pep_palette(*reader, flags, array_view(layout.palette, 0, layout.color_count));
    }
    if reader.is_cut_short || remaining_bytes(reader) < size return .{}, cut_short("PEP");
    layout.pixels = array_view(bytes, reader.at, size);
    return layout, "";
}

read_pep_size :: (reader: *Byte_Reader) -> s64 {
    size: s64;
    for 0..4 {
        part := cast(s64) read_byte(reader);
        size |= (part & 0x7f) << (7 * it);
        if part < 0x80 break;
    }
    return size;
}

read_pep_palette :: (reader: *Byte_Reader, flags: u8, palette: [] u32) {
    channel_bits := cast(u32) 1 << ((flags >> 2) & 3);
    channels := ifx flags & PEP_WITHOUT_ALPHA then 3 else 4;
    waiting, waiting_bits: u32;
    for * palette {
        stored: [4] u8;
        stored[3] = 255;
        for channel: 0..channels-1 {
            if !waiting_bits {
                waiting = read_byte(reader);
                waiting_bits = 8;
            }
            waiting_bits -= channel_bits;
            stored[channel] = widened_pep_channel(waiting >> waiting_bits, channel_bits);
        }
        it.* = as_rgba(stored, flags & 3);
    }
}

widened_pep_channel :: (value: u32, channel_bits: u32) -> u8 {
    widened := (value << (8 - channel_bits)) & 0xff;
    if channel_bits < 8 widened |= widened >> channel_bits;
    if channel_bits < 4 widened |= widened >> (2 * channel_bits);
    return cast(u8) widened;
}

as_rgba :: (stored: [4] u8, channel_order: u8) -> u32 {
    color := stored;
    if channel_order == {
        case 1; color = .[stored[2], stored[1], stored[0], stored[3]];
        case 2; color = .[stored[3], stored[2], stored[1], stored[0]];
        case 3; color = .[stored[1], stored[2], stored[3], stored[0]];
    }
    return (cast(*u32) color.data).*;
}

index_pep_colors :: (colors: [] u32, indices: [] u8) -> Pep_Layout, error: string {
    SLOTS :: 1024;
    layout: Pep_Layout;
    slots: [SLOTS] s16;
    for color: colors {
        slot := (color * 0x9e37_79b1) >> 22;
        while slots[slot] && layout.palette[slots[slot] - 1] != color slot = (slot + 1) & (SLOTS - 1);
        if !slots[slot] {
            if layout.color_count == MOST_PEP_COLORS return .{}, "A PEP image can have at most 256 colors.";
            layout.palette[layout.color_count] = color;
            layout.color_count += 1;
            slots[slot] = cast(s16) layout.color_count;
        }
        indices[it_index] = cast(u8) (slots[slot] - 1);
    }
    return layout, "";
}

write_pep_layout :: (layout: Pep_Layout) -> [] u8, error: string {
    using layout;
    header: [MOST_PEP_HEADER] u8;
    at := 0;
    put :: (value: s64) #expand {
        header[at] = cast,trunc(u8) value;
        at += 1;
    }

    is_small := max(width, height) <= 256;
    is_black_and_white := color_count == 2 && palette[0] == BLACK && palette[1] == WHITE;
    has_alpha := false;
    for 0..color_count-1 if palette[it] < BLACK has_alpha = true;
    flags := PEP_EIGHT_BIT_CHANNELS;
    if is_small flags |= PEP_SMALL;
    if !has_alpha flags |= PEP_WITHOUT_ALPHA;
    if is_black_and_white flags |= PEP_BLACK_AND_WHITE;
    put(flags);
    put(model);

    if is_small {
        put(width - 1);
        put(height - 1);
    } else {
        edges := ((width - 1) << 12) | (height - 1);
        put(edges >> 16);
        put(edges >> 8);
        put(edges);
    }
    size := pixels.count;
    while size >= 0x80 {
        put(size | 0x80);
        size >>= 7;
    }
    put(size);
    if !is_black_and_white {
        put(color_count);
        for color: array_view(palette, 0, color_count) {
            for channel: 0..ifx has_alpha then 3 else 2 put(color >> (8 * cast(u32) channel));
        }
    }

    bytes := allocate_bytes(at + pixels.count);
    if !bytes return .[], OUT_OF_MEMORY;
    memcpy(bytes.data, header.data, at);
    memcpy(bytes.data + at, pixels.data, pixels.count);
    return bytes, "";
}
