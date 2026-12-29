decode_hdr :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    reader := Byte_Reader.{bytes = bytes};
    width, height, header_error := read_hdr_header(*reader);
    if header_error return .{}, header_error;
    size, size_error := get_pixel_data_size(xx width, xx height, PixelFormat.UNCOMPRESSED_R32G32B32);
    if size_error return .{}, size_error;

    can_have_runs := width >= LEAST_HDR_RUN_WIDTH && width <= MOST_HDR_RUN_WIDTH;
    smallest_row := ifx can_have_runs then 4 + 4 * 2 * divide_up(width, MOST_HDR_RUN) else width * 4;
    if remaining_bytes(reader) < height * smallest_row return .{}, HDR_CUT_SHORT;
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;

    row := allocate_bytes(width * 4);
    if !row return .{}, OUT_OF_MEMORY;
    defer free(row.data);
    image, error := blank_image(xx width, xx height, PixelFormat.UNCOMPRESSED_R32G32B32);
    if error return .{}, error;
    values := cast(*float32) image.data.data;
    for y: 0..height-1 {
        has_runs := can_have_runs && starts_hdr_run_row(reader);
        row_error := ifx has_runs then read_hdr_run_row(*reader, row, width) else read_hdr_flat_row(*reader, row);
        if row_error {
            unload_image(image);
            return .{}, row_error, size;
        }
        for x: 0..width-1 {
            exponent := cast(s64) row[x * 4 + 3];
            scale := ifx exponent then power_of_two(exponent - 136) else 0;
            for 0..2 values[(y * width + x) * 3 + it] = row[x * 4 + it] * scale;
        }
    }
    return image, "", size;
}

#scope_file

#import "Basic";
String :: #import "String";

LEAST_HDR_RUN_WIDTH :: 8;
MOST_HDR_RUN_WIDTH :: 32767;
MOST_HDR_RUN :: 128;
MOST_HDR_EDGE :: 0x7fff_ffff;
HDR_CUT_SHORT :: "The HDR data is cut short.";
HDR_LAYOUT :: "The HDR data does not store its rows from the top left.";

power_of_two :: (exponent: s64) -> float32 {
    bits := cast(u64) (exponent + 1023) << 52;
    return cast(float32) (cast(*float64) *bits).*;
}

read_hdr_line :: (reader: *Byte_Reader) -> string {
    start := reader.at;
    while reader.at < reader.bytes.count && reader.bytes[reader.at] != #char "\n" reader.at += 1;
    line := cast(string) array_view(reader.bytes, start, reader.at - start);
    read_byte(reader);
    return line;
}

read_hdr_edge :: (line: *string, label: string) -> s64, ok: bool {
    if !String.begins_with(line.*, label) return 0, false;
    at := label.count;
    while at < line.count && line.*[at] == #char " " at += 1;
    first_digit := at;
    edge := 0;
    while at < line.count && line.*[at] >= #char "0" && line.*[at] <= #char "9" {
        edge = edge * 10 + line.*[at] - #char "0";
        if edge > MOST_HDR_EDGE return 0, false;
        at += 1;
    }
    has_digits := at > first_digit;
    while at < line.count && line.*[at] == #char " " at += 1;
    line.* = String.slice(line.*, at, line.count - at);
    return edge, has_digits;
}

read_hdr_header :: (reader: *Byte_Reader) -> width: s64, height: s64, error: string {
    has_color_format := false;
    while !reader.is_cut_short {
        line := read_hdr_line(reader);
        if !line break;
        if line == "FORMAT=32-bit_rle_rgbe" has_color_format = true;
    }
    if reader.is_cut_short return 0, 0, HDR_CUT_SHORT;
    if !has_color_format return 0, 0, "The HDR data does not store RGBE colors.";

    line := read_hdr_line(reader);
    if reader.is_cut_short return 0, 0, HDR_CUT_SHORT;
    height, has_height := read_hdr_edge(*line, "-Y ");
    if !has_height return 0, 0, HDR_LAYOUT;
    width, has_width := read_hdr_edge(*line, "+X ");
    if !has_width return 0, 0, HDR_LAYOUT;
    return width, height, "";
}

starts_hdr_run_row :: (reader: Byte_Reader) -> bool {
    if remaining_bytes(reader) < 4 return false;
    start := reader.bytes.data + reader.at;
    return start[0] == 2 && start[1] == 2 && start[2] < 128;
}

read_hdr_flat_row :: (reader: *Byte_Reader, row: [] u8) -> error: string {
    if remaining_bytes(reader.*) < row.count return HDR_CUT_SHORT;
    memcpy(row.data, reader.bytes.data + reader.at, row.count);
    reader.at += row.count;
    return "";
}

read_hdr_run_row :: (reader: *Byte_Reader, row: [] u8, width: s64) -> error: string {
    marker := read_big16(reader);
    row_width := read_big16(reader);
    if reader.is_cut_short return HDR_CUT_SHORT;
    if marker != 0x0202 || row_width != width return "A row of the HDR data has another width.";
    for channel: 0..3 {
        x := 0;
        while x < width {
            count := cast(s64) read_byte(reader);
            is_run := count > MOST_HDR_RUN;
            if is_run count -= MOST_HDR_RUN;
            if reader.is_cut_short return HDR_CUT_SHORT;
            if !count || count > width - x return "A run in the HDR data does not fit its row.";
            value := ifx is_run then read_byte(reader) else 0;
            for 1..count {
                row[x * 4 + channel] = ifx is_run then value else read_byte(reader);
                x += 1;
            }
        }
    }
    return ifx reader.is_cut_short then HDR_CUT_SHORT else "";
}
