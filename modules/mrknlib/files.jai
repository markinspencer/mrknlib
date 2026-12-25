Read_File_Callback :: #type (path: string, user_data: *void) -> data: [] u8, ok: bool;
Write_File_Callback :: #type (path: string, data: [] u8, user_data: *void) -> bool;
Read_Text_Callback :: #type (path: string, user_data: *void) -> text: string, ok: bool;
Write_Text_Callback :: #type (path: string, text: string, user_data: *void) -> bool;

set_read_file_callback :: (callback: Read_File_Callback, user_data: *void = null) {
    read_file_callback = callback;
    read_file_user_data = user_data;
}

set_write_file_callback :: (callback: Write_File_Callback, user_data: *void = null) {
    write_file_callback = callback;
    write_file_user_data = user_data;
}

set_read_text_callback :: (callback: Read_Text_Callback, user_data: *void = null) {
    read_text_callback = callback;
    read_text_user_data = user_data;
}

set_write_text_callback :: (callback: Write_Text_Callback, user_data: *void = null) {
    write_text_callback = callback;
    write_text_user_data = user_data;
}

read_file :: (path: string) -> [] u8, string {
    if read_file_callback {
        data, supplied := read_file_callback(path, read_file_user_data);
        if !supplied return .[], tprint("The file read callback declined %.", path);
        return data, "";
    }

    bytes, ok := File.read_entire_file(path);
    if !ok return .[], tprint("Could not read %.", path);
    return cast([] u8) bytes, "";
}

write_file :: (path: string, data: [] u8) -> bool, string {
    if write_file_callback {
        if write_file_callback(path, data, write_file_user_data) return true, "";
        return false, tprint("The file write callback declined %.", path);
    }

    if File.write_entire_file(path, data.data, data.count) return true, "";
    return false, tprint("Could not write %.", path);
}

read_text :: (path: string) -> string, string {
    if read_text_callback {
        text, supplied := read_text_callback(path, read_text_user_data);
        if !supplied return "", tprint("The text read callback declined %.", path);
        return text, "";
    }

    text, ok := File.read_entire_file(path);
    if !ok return "", tprint("Could not read %.", path);
    return text, "";
}

write_text :: (path: string, text: string) -> bool, string {
    if write_text_callback {
        if write_text_callback(path, text, write_text_user_data) return true, "";
        return false, tprint("The text write callback declined %.", path);
    }

    if File.write_entire_file(path, text) return true, "";
    return false, tprint("Could not write %.", path);
}

copy_file_to :: (source: string, destination: string) -> bool, string {
    data, error := read_file(source);
    if error return false, error;
    defer array_free(data);

    if !make_parent_directory(destination) return false, tprint("Could not create the directory for %.", destination);
    copied, write_error := write_file(destination, data);
    return copied, write_error;
}

move_file_to :: (source: string, destination: string) -> bool, string {
    directory, exists := File_Utilities.is_directory(source);
    if !exists return false, tprint("Could not move %. It does not exist.", source);
    if directory return false, tprint("Could not move %. It is a directory.", source);

    if !make_parent_directory(destination) return false, tprint("Could not create the directory for %.", destination);
    failure := Files.move(source, destination, overwrite = true);
    if Files.failed(failure) return false, tprint("Could not move % to % (%).", source, destination, Files.describe(failure));
    return true, "";
}

replace_in_file :: (path: string, search: string, replacement: string) -> s64, string {
    if !search return 0, "Provide the text to replace.";

    text, error := read_text(path);
    if error return 0, error;
    defer free(text);

    updated, count := String.replace(text, search, replacement);
    defer free(updated);
    if count == 0 return 0, "";

    saved, write_error := write_text(path, updated);
    if !saved return 0, write_error;
    return count, "";
}

write_bytes_as_code :: (path: string, data: [] u8) -> bool, string {
    source: String_Builder;
    print_to_builder(*source, "% :: u8.[", constant_name(path));
    for byte, i: data {
        append(*source, ifx i % BYTES_PER_LINE == 0 then "\n    " else " ");
        print_to_builder(*source, "0x%,", formatInt(byte, base = 16, minimum_digits = 2));
    }
    append(*source, ifx data then "\n];\n" else "];\n");

    text := builder_to_string(*source);
    defer free(text);
    saved, error := write_text(path, text);
    return saved, error;
}

#scope_file

#import "Basic";

File :: #import "File";
File_Utilities :: #import "File_Utilities";
Files :: #import "Extensions/File";
String :: #import "String";

BYTES_PER_LINE :: 16;

read_file_callback: Read_File_Callback;
read_file_user_data: *void;
write_file_callback: Write_File_Callback;
write_file_user_data: *void;
read_text_callback: Read_Text_Callback;
read_text_user_data: *void;
write_text_callback: Write_Text_Callback;
write_text_user_data: *void;

make_parent_directory :: (path: string) -> bool {
    parent := String.path_strip_filename(path);
    if !parent return true;
    return File.make_directory_if_it_does_not_exist(parent, recursive = true);
}

constant_name :: (path: string) -> string {
    name := tprint("%_DATA", String.basename(path));
    for *name  it.* = ifx is_alnum(it.*) then to_upper(it.*) else #char "_";
    if is_digit(name[0]) return tprint("_%", name);
    return name;
}
