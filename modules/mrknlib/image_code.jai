export_image_code :: (path: string, image: Image, name: string) -> bool, error: string {
    valid, invalid := image_is_valid(image);
    if !valid return false, invalid;
    if !can_name_constant(name) return false, tprint("\"%\" is not a valid name for a Jai constant.", name);

    start := tprint("% :: Library.Image.{width = %, height = %, format = .%, mip_levels = %, pixels = .[",
        name, image.width, image.height, image.format, image.mip_levels);
    line_count := (image.pixels.count + BYTES_PER_LINE - 1) / BYTES_PER_LINE;
    size := start.count + image.pixels.count * 6 + line_count * 4 + SOURCE_END.count;
    text := string.{size, alloc(size)};
    if !text.data return false, "There is not enough memory for the source text.";
    defer free(text.data);

    end := text.data;
    write :: (end: **u8, part: string) {
        memcpy(end.*, part.data, part.count);
        end.* += part.count;
    }
    write(*end, start);
    for image.pixels {
        write(*end, ifx it_index % BYTES_PER_LINE == 0 then "\n    0x" else " 0x");
        end[0] = HEX_DIGITS[it >> 4];
        end[1] = HEX_DIGITS[it & 15];
        end[2] = #char ",";
        end += 3;
    }
    write(*end, SOURCE_END);
    written, error := write_text(path, text);
    return written, error;
}

#scope_file

#import "Basic";

SOURCE_END :: "\n]};\n\n#scope_file\n\nLibrary :: #import \"mrknlib\";\n";
BYTES_PER_LINE :: 16;
HEX_DIGITS :: "0123456789abcdef";
RESERVED_NAMES :: string.[
    "_", "if", "ifx", "then", "else", "case", "for", "while", "break", "continue", "return", "remove", "defer",
    "push_context", "using", "struct", "union", "enum", "enum_flags", "operator", "inline", "no_inline", "interface",
    "cast", "xx", "true", "false", "null", "context", "size_of", "type_of", "type_info", "is_constant", "code_of",
    "initializer_of", "void", "int", "float", "bool", "string", "u8", "u16", "u32", "u64", "s8", "s16", "s32", "s64",
    "float32", "float64", "Any", "Code", "Type", "main",
];

can_name_constant :: (name: string) -> bool {
    if !name || is_digit(name[0]) return false;
    for name if !is_alnum(it) return false;
    for RESERVED_NAMES if it == name return false;
    return true;
}
