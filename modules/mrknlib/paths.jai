is_file_extension :: (file_name: string, ext: string) -> bool {
    dot := String.find_index_from_right(file_name, #char ".");
    if dot <= 0 return false;
    actual := String.slice(file_name, dot + 1, file_name.count - dot - 1);

    remaining := ext;
    while remaining {
        _, wanted, following := String.split_from_left(remaining, #char ";");
        remaining = following;
        if String.begins_with(wanted, ".") wanted = String.slice(wanted, 1, wanted.count - 1);
        if String.equal_nocase(actual, wanted) return true;
    }
    return false;
}

is_file_hidden :: (file_path: string) -> hidden: bool, error: string {
    _, exists := File_Utilities.is_directory(file_path);
    if !exists return false, tprint("There is no file or directory %.", file_path);

    wide_path := Windows_Utf8.utf8_to_wide(file_path);
    defer free(wide_path);
    attributes := Win.GetFileAttributesW(wide_path);
    if attributes == Win.INVALID_FILE_ATTRIBUTES return false, tprint("Windows cannot read the attributes of %.", file_path);
    return (attributes & Win.FILE_ATTRIBUTE_HIDDEN) != 0, "";
}

get_prev_directory_path :: (dir_path: string) -> string {
    is_directory, exists := File_Utilities.is_directory(dir_path);
    directory := ifx exists && !is_directory then Files.parent(dir_path) else dir_path;
    return Files.parent(directory);
}

is_path_absolute :: (path: string) -> bool {
    return String.is_absolute_path(path) || is_network_path(path);
}

is_file_name_valid :: (file_name: string) -> bool {
    if !file_name return false;
    for byte: file_name  if byte < 32 || String.is_any(byte, "<>:\"/\\|?*") return false;
    if String.is_any(file_name[file_name.count - 1], ". ") return false;
    if is_device_name(file_name) return false;

    units, ok := utf16_length(file_name);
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
