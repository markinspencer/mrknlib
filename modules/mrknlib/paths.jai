has_extension :: (path: string, extensions: ..string) -> bool {
    actual, found := String.path_extension(path);
    if !found return false;

    for extensions {
        wanted := it;
        if String.begins_with(wanted, ".") wanted = String.slice(wanted, 1, wanted.count - 1);
        if String.equal_nocase(actual, wanted) return true;
    }
    return false;
}

is_hidden :: (path: string) -> hidden: bool, ok: bool {
    _, exists := File_Utilities.is_directory(path);
    if !exists return false, false;

    wide_path := Windows_Utf8.utf8_to_wide(path);
    defer free(wide_path);
    attributes := Win.GetFileAttributesW(wide_path);
    if attributes == Win.INVALID_FILE_ATTRIBUTES return false, false;
    return (attributes & Win.FILE_ATTRIBUTE_HIDDEN) != 0, true;
}

parent_directory :: (path: string) -> string {
    return Files.parent(path);
}

path_is_absolute :: (path: string) -> bool {
    return String.is_absolute_path(path) || is_network_path(path);
}

file_name_is_valid :: (name: string) -> bool {
    if !name return false;
    for byte: name  if byte < 32 || String.is_any(byte, "<>:\"/\\|?*") return false;
    if String.is_any(name[name.count - 1], ". ") return false;
    if is_device_name(name) return false;

    units, ok := utf16_length(name);
    return ok && units <= MAX_NAME_UNITS;
}

#scope_file

#import "Basic";

File_Utilities :: #import "File_Utilities";
Files :: #import "Extensions/File";
String :: #import "String";
Unicode :: #import "Unicode";
Win :: #import "Windows";
Windows_Utf8 :: #import "Windows_Utf8";

MAX_NAME_UNITS :: 255;
DEVICE_NAMES :: string.["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"];
NUMBERED_DEVICES :: string.["COM", "LPT"];
DEVICE_NUMBERS :: string.["1", "2", "3", "4", "5", "6", "7", "8", "9", "¹", "²", "³"];

is_network_path :: (path: string) -> bool {
    return path.count >= 2 && String.is_any(path[0], "/\\") && String.is_any(path[1], "/\\");
}

is_device_name :: (name: string) -> bool {
    has_dot, before_dot := String.split_from_left(name, #char ".");
    base := String.trim_right(ifx has_dot then before_dot else name, " ");
    for DEVICE_NAMES  if String.equal_nocase(base, it) return true;

    for NUMBERED_DEVICES {
        if !String.begins_with_nocase(base, it) continue;
        number := String.slice(base, it.count, base.count - it.count);
        for digit: DEVICE_NUMBERS  if number == digit return true;
    }
    return false;
}

utf16_length :: (text: string) -> s64, bool {
    units: s64;
    remaining := text;
    while remaining {
        code, status := Unicode.utf8_next_character(*remaining);
        if status != .CONVERSION_OK return 0, false;
        units += ifx code > 0xffff then 2 else 1;
    }
    return units, true;
}
