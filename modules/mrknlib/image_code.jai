export_image_code :: (path: string, image: Image, name: string) -> bool, error: string {
    valid, invalid := image_is_valid(image);
    if !valid return false, invalid;
    if !can_name_constant(name) return false, tprint("\"%\" is not a valid name for a Jai constant.", name);

    source: String_Builder;
    print_to_builder(*source, "% :: Library.Image.{width = %, height = %, format = .%, mip_levels = %, pixels = .[",
        name, image.width, image.height, image.format, image.mip_levels);
    for image.pixels {
        append(*source, ifx it_index % BYTES_PER_LINE == 0 then "\n    " else " ");
        append(*source, "0x");
        append(*source, HEX_DIGITS[it >> 4]);
        append(*source, HEX_DIGITS[it & 15]);
        append(*source, #char ",");
    }
    append(*source, "\n]};\n\n#scope_file\n\nLibrary :: #import \"mrknlib\";\n");

    text := builder_to_string(*source);
    defer free(text);
    written, error := write_text(path, text);
    return written, error;
}

#scope_file

#import "Basic";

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
