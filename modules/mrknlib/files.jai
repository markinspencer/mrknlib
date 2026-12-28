LoadFileDataCallback :: #type (file_name: string, user_data: *void) -> data: [] u8, ok: bool;
SaveFileDataCallback :: #type (file_name: string, data: [] u8, user_data: *void) -> bool;
LoadFileTextCallback :: #type (file_name: string, user_data: *void) -> text: string, ok: bool;
SaveFileTextCallback :: #type (file_name: string, text: string, user_data: *void) -> bool;

set_load_file_data_callback :: (callback: LoadFileDataCallback, user_data: *void = null) {
    load_file_data_callback = callback;
    load_file_data_user_data = user_data;
}

set_save_file_data_callback :: (callback: SaveFileDataCallback, user_data: *void = null) {
    save_file_data_callback = callback;
    save_file_data_user_data = user_data;
}

set_load_file_text_callback :: (callback: LoadFileTextCallback, user_data: *void = null) {
    load_file_text_callback = callback;
    load_file_text_user_data = user_data;
}

set_save_file_text_callback :: (callback: SaveFileTextCallback, user_data: *void = null) {
    save_file_text_callback = callback;
    save_file_text_user_data = user_data;
}

load_file_data :: (file_name: string) -> [] u8, string {
    data, error := read_file_data(file_name);
    return data, reported(error);
}

save_file_data :: (file_name: string, data: [] u8) -> bool, string {
    if save_file_data_callback {
        if save_file_data_callback(file_name, data, save_file_data_user_data) return true, "";
        return false, reported(tprint("The file save callback declined %.", file_name));
    }

    if File.write_entire_file(file_name, data.data, data.count) return true, "";
    return false, reported(tprint("Could not write %.", file_name));
}

load_file_text :: (file_name: string) -> string, string {
    if load_file_text_callback {
        text, supplied := load_file_text_callback(file_name, load_file_text_user_data);
        if !supplied return "", reported(tprint("The text load callback declined %.", file_name));
        return text, "";
    }

    content, error := read_from_disk(file_name);
    return content, reported(error);
}

save_file_text :: (file_name: string, text: string) -> bool, string {
    if save_file_text_callback {
        if save_file_text_callback(file_name, text, save_file_text_user_data) return true, "";
        return false, reported(tprint("The text save callback declined %.", file_name));
    }

    if File.write_entire_file(file_name, text) return true, "";
    return false, reported(tprint("Could not write %.", file_name));
}

file_copy :: (src_path: string, dst_path: string) -> bool, string {
    data, error := load_file_data(src_path);
    if error return false, error;
    defer array_free(data);

    if !save_file_data_callback && !make_parent_directory(dst_path) {
        return false, reported(tprint("Could not create the directory for %.", dst_path));
    }
    copied, write_error := save_file_data(dst_path, data);
    return copied, write_error;
}

file_move :: (src_path: string, dst_path: string) -> bool, string {
    directory, exists := File_Utilities.is_directory(src_path);
    if !exists return false, reported(tprint("Could not move %. It does not exist.", src_path));
    if directory return false, reported(tprint("Could not move %. It is a directory.", src_path));

    if !make_parent_directory(dst_path) return false, reported(tprint("Could not create the directory for %.", dst_path));
    failure := Files.move(src_path, dst_path, overwrite = true);
    if Files.failed(failure) return false, reported(tprint("Could not move % to % (%).", src_path, dst_path, Files.describe(failure)));
    return true, "";
}

file_text_find_index :: (file_name: string, search: string) -> s64, string {
    text, error := load_file_text(file_name);
    if error return -1, error;
    defer free(text);
    return ifx search then String.find_index_from_left(text, search) else 0, "";
}

file_text_replace :: (file_name: string, search: string, replacement: string) -> bool, string {
    if !search return false, reported("Provide the text to replace.");

    text, error := load_file_text(file_name);
    if error return false, error;
    defer free(text);

    updated, count := String.replace(text, search, replacement);
    defer free(updated);
    if count == 0 return true, "";

    saved, write_error := save_file_text(file_name, updated);
    return saved, write_error;
}

export_data_as_code :: (data: [] u8, file_name: string) -> bool, string {
    source: String_Builder;
    print_to_builder(*source, "% :: u8.[", constant_name(file_name, "_DATA"));
    for byte, i: data {
        append(*source, ifx i % BYTES_PER_LINE == 0 then "\n    " else " ");
        print_to_builder(*source, "0x%,", formatInt(byte, base = 16, minimum_digits = 2));
    }
    append(*source, ifx data then "\n];\n" else "];\n");

    text := builder_to_string(*source);
    defer free(text);
    saved, error := save_file_text(file_name, text);
    return saved, error;
}

#scope_module

read_file_data :: (file_name: string) -> [] u8, string {
    if load_file_data_callback {
        data, supplied := load_file_data_callback(file_name, load_file_data_user_data);
        if !supplied return .[], tprint("The file load callback declined %.", file_name);
        return data, "";
    }

    content, error := read_from_disk(file_name);
    return cast([] u8) content, error;
}

can_load_file :: (file_name: string) -> bool {
    if load_file_data_callback {
        data, supplied := load_file_data_callback(file_name, load_file_data_user_data);
        if supplied array_free(data);
        return supplied;
    }
    directory, exists := File_Utilities.is_directory(file_name);
    return exists && !directory;
}

size_on_disk :: (file_name: string) -> s64 {
    if load_file_data_callback return 0;
    _, size := File_Utilities.file_modtime_and_size(file_name);
    return size;
}

constant_name :: (file_name: string, ending: string) -> string {
    name := tprint("%1%2", String.basename(file_name), ending);
    for * name it.* = ifx is_alnum(it.*) then to_upper(it.*) else #char "_";
    if is_digit(name[0]) return tprint("_%", name);
    return name;
}

#scope_file

#import "Basic";

File :: #import "File";
File_Utilities :: #import "File_Utilities";
Files :: #import "Extensions/File";
String :: #import "String";

BYTES_PER_LINE :: 16;

load_file_data_callback: LoadFileDataCallback;
load_file_data_user_data: *void;
save_file_data_callback: SaveFileDataCallback;
save_file_data_user_data: *void;
load_file_text_callback: LoadFileTextCallback;
load_file_text_user_data: *void;
save_file_text_callback: SaveFileTextCallback;
save_file_text_user_data: *void;

read_from_disk :: (file_name: string) -> content: string, error: string {
    if !file_name return "", "Could not read a file without a name.";
    content, ok := File.read_entire_file(file_name);
    if ok return content, "";

    directory, exists := File_Utilities.is_directory(file_name);
    if !exists return "", tprint("Could not read %. It does not exist.", file_name);
    if directory return "", tprint("Could not read %. It is a directory.", file_name);
    return "", tprint("Could not read %.", file_name);
}

make_parent_directory :: (path: string) -> bool {
    parent := String.path_strip_filename(path);
    if !parent return true;
    return File.make_directory_if_it_does_not_exist(parent, recursive = true);
}
