export_image_as_code :: (image: Image, file_name: string) -> bool, error: string {
    valid, invalid := is_image_valid(image);
    if !valid return false, reported(invalid);
    size := get_pixel_data_size(image.width, image.height, image.format, image.mipmaps);

    start := tprint("% :: Library.Image.{width = %, height = %, mipmaps = %, format = .%, data = .[",
        constant_name(file_name, "_IMAGE"), image.width, image.height, image.mipmaps, image.format);
    written, error := save_library_code(file_name, start, array_view(image.data, 0, size));
    return written, error;
}

#scope_module

save_library_code :: (file_name: string, start: string, bytes: [] u8) -> bool, error: string {
    line_count := (bytes.count + BYTES_PER_LINE - 1) / BYTES_PER_LINE;
    text_size := start.count + bytes.count * 6 + line_count * 4 + SOURCE_END.count;
    text := string.{text_size, alloc(text_size)};
    if !text.data return false, reported("There is not enough memory for the source text.");
    defer free(text.data);

    end := text.data;
    write :: (end: **u8, part: string) {
        memcpy(end.*, part.data, part.count);
        end.* += part.count;
    }
    write(*end, start);
    for bytes {
        write(*end, ifx it_index % BYTES_PER_LINE == 0 then "\n    0x" else " 0x");
        end[0] = HEX_DIGITS[it >> 4];
        end[1] = HEX_DIGITS[it & 15];
        end[2] = #char ",";
        end += 3;
    }
    write(*end, SOURCE_END);
    written, error := save_file_text(file_name, text);
    return written, error;
}

#scope_file

#import "Basic";

SOURCE_END :: "\n]};\n\n#scope_file\n\nLibrary :: #import \"mrknlib\";\n";
BYTES_PER_LINE :: 16;
HEX_DIGITS :: "0123456789abcdef";
