#import "Basic";
#import "String";
File :: #import "File";
File_Utilities :: #import "File_Utilities";
Temporary :: #import "Extensions/File";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";

#insert #run exported_source("art/3d-café tiles.v2.jai", .[0x00, 0xff, 0x00]);
#insert #run exported_source("none.jai", .[]);
#insert #run exported_source("seventeen.jai", .[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]);

exported_source :: (path: string, data: [] u8) -> string {
    keep :: (path: string, text: string, user_data: *void) -> bool {
        destination := cast(*string) user_data;
        destination.* = copy_string(text);
        return true;
    }
    source: string;
    mrknlib.set_save_file_text_callback(keep, *source);
    mrknlib.export_data_as_code(data, path);
    mrknlib.set_save_file_text_callback(null);
    return source;
}

Virtual_File :: struct {
    path: string;
    content: string;
    accepts := true;
    requests: s64;
}

read_virtual_data :: (path: string, user_data: *void) -> data: [] u8, ok: bool {
    file := cast(*Virtual_File) user_data;
    file.requests += 1;
    if path != file.path return .[], false;
    return cast([] u8) copy_string(file.content), true;
}

write_virtual_data :: (path: string, data: [] u8, user_data: *void) -> bool {
    file := cast(*Virtual_File) user_data;
    if !file.accepts return false;
    file.path = copy_string(path);
    file.content = copy_string(cast(string) data);
    return true;
}

read_virtual_text :: (path: string, user_data: *void) -> text: string, ok: bool {
    file := cast(*Virtual_File) user_data;
    if path != file.path return "", false;
    return copy_string(file.content), true;
}

write_virtual_text :: (path: string, text: string, user_data: *void) -> bool {
    file := cast(*Virtual_File) user_data;
    if !file.accepts return false;
    file.path = copy_string(path);
    file.content = copy_string(text);
    return true;
}

LOCKED_NAME :: u16.[0x6c, 0x6f, 0x63, 0x6b, 0x65, 0x64, 0];

folder: Temporary.Temp_Dir;
started_in: string;
live_allocations: s64;

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

check :: (condition: bool, name: string) {
    if condition return;
    print("FAIL %\n", name);
    if set_working_directory(folder.path) Win.SetFileAttributesW(LOCKED_NAME.data, Win.FILE_ATTRIBUTE_NORMAL);
    set_working_directory(started_in);
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

check_disk :: (name: string, expected: string) {
    content, ok := File.read_entire_file(in_folder(name));
    check(ok, tprint("% is missing from disk", name));
    check(content == expected, tprint("% holds [%] instead of [%]", name, content, expected));
    free(content);
}

check_absent :: (name: string) {
    check(!File_Utilities.file_exists(in_folder(name)), tprint("% should not exist", name));
}

place :: (name: string, content: string) {
    check(File.write_entire_file(in_folder(name), content), tprint("fixture could not place %", name));
}

place_directory :: (name: string) {
    check(File.make_directory_if_it_does_not_exist(in_folder(name)), tprint("fixture could not make %", name));
}

set_locked_attributes :: (attributes: u32) {
    check(set_working_directory(folder.path), "fixture could not enter its directory");
    check(Win.SetFileAttributesW(LOCKED_NAME.data, attributes) != 0, "fixture could not set attributes");
}

exists_by_code_units :: (wide_name: [] u16) -> bool {
    return Win.GetFileAttributesW(wide_name.data) != Win.INVALID_FILE_ATTRIBUTES;
}

check_failed :: (ok: bool, error: string, name: string) {
    check(!ok, tprint("% reported success", name));
    check(error.count > 0, tprint("% gave no error", name));
}

check_bytes :: () {
    bytes := u8.[0x00, 0xff, 0x00];
    ok, error := mrknlib.save_file_data(in_folder("bytes.bin"), bytes);
    check(ok && !error, "write three bytes");
    check_disk("bytes.bin", "\x00\xff\x00");
    data, read_error := mrknlib.load_file_data(in_folder("bytes.bin"));
    check(!read_error && data.count == 3, "read three bytes");
    check(data[0] == 0x00 && data[1] == 0xff && data[2] == 0x00, "byte values");
    array_free(data);

    ok, error = mrknlib.save_file_data(in_folder("bytes.bin"), .[7]);
    check(ok && !error, "replace a longer file");
    check_disk("bytes.bin", "\x07");

    ok, error = mrknlib.save_file_data(in_folder("bytes.bin"), .[]);
    check(ok && !error, "write an empty file");
    check_disk("bytes.bin", "");
    data, read_error = mrknlib.load_file_data(in_folder("bytes.bin"));
    check(!read_error && data.count == 0, "an empty file reads without an error");
    array_free(data);
    text, text_error := mrknlib.load_file_text(in_folder("bytes.bin"));
    check(!text_error && text.count == 0, "an empty text file reads without an error");
    free(text);
}

check_text :: () {
    source := "caf\xc3\xa9\r\n\xf0\x9d\x84\x9e\n\x1a\ttail\x00end\r";
    ok, error := mrknlib.save_file_text(in_folder("text.txt"), source);
    check(ok && !error, "write text");
    check_disk("text.txt", source);
    text, read_error := mrknlib.load_file_text(in_folder("text.txt"));
    check(!read_error && text == source, "text keeps newlines, control bytes, zeros and UTF-8");
    free(text);
}

check_unicode_names :: () {
    accented := u16.[0x63, 0x61, 0x66, 0xe9, 0x2e, 0x74, 0x78, 0x74, 0];
    clef := u16.[0xd834, 0xdd1e, 0x2e, 0x62, 0x69, 0x6e, 0];
    check(set_working_directory(folder.path), "enter the temporary directory");
    check(mrknlib.save_file_text(in_folder("caf\xc3\xa9.txt"), "accent"), "write an accented name");
    check(exists_by_code_units(accented), "Windows sees café.txt");
    check(mrknlib.save_file_data(in_folder("\xf0\x9d\x84\x9e.bin"), .[1, 2]), "write a name outside the BMP");
    check(exists_by_code_units(clef), "Windows sees the G clef name");
    text := mrknlib.load_file_text("caf\xc3\xa9.txt");
    check(text == "accent", "read an accented relative name");
    data := mrknlib.load_file_data("\xf0\x9d\x84\x9e.bin");
    check(data.count == 2 && data[1] == 2, "read a name outside the BMP");
}

check_disk_failures :: () {
    place_directory("directory");
    for name: string.["missing.txt", "directory", "", "bytes.bin\x00.txt"] {
        path := ifx name then in_folder(name) else "";
        data, error := mrknlib.load_file_data(path);
        check_failed(data.count > 0, error, tprint("load_file_data(%)", name));
        text, text_error := mrknlib.load_file_text(path);
        check_failed(text.count > 0, text_error, tprint("load_file_text(%)", name));
    }
    for name: string.["directory", "absent/file.txt", "", "cut.txt\x00.txt"] {
        path := ifx name then in_folder(name) else "";
        ok, error := mrknlib.save_file_data(path, .[1]);
        check_failed(ok, error, tprint("save_file_data(%)", name));
        ok, error = mrknlib.save_file_text(path, "x");
        check_failed(ok, error, tprint("save_file_text(%)", name));
    }
    check_absent("cut.txt");
    check_absent("absent");
}

check_callbacks :: () {
    stored := Virtual_File.{path = "pack:/level", content = "\x00\xff\x00"};
    mrknlib.set_load_file_data_callback(read_virtual_data, *stored);
    data, error := mrknlib.load_file_data("pack:/level");
    check(!error && data.count == 3 && data[1] == 0xff, "virtual bytes");
    _, error = mrknlib.load_file_data(in_folder("text.txt"));
    check(error.count > 0, "a declined read does not fall back to the disk");
    _, error = mrknlib.load_file_text("pack:/level");
    check(error.count > 0, "a binary callback does not answer a text read");
    check(stored.requests == 2, "each binary read asks the callback once");

    other := Virtual_File.{path = "pack:/level", content = "other"};
    mrknlib.set_load_file_data_callback(read_virtual_data, *other);
    data, error = mrknlib.load_file_data("pack:/level");
    check(!error && cast(string) data == "other", "a replaced callback uses its own state");
    mrknlib.set_load_file_data_callback(null);
    _, error = mrknlib.load_file_data("pack:/level");
    check(error.count > 0, "a cleared read callback stops answering");
    data, error = mrknlib.load_file_data(in_folder("text.txt"));
    check(!error && data.count > 0, "a cleared read callback restores the disk");

    script := Virtual_File.{path = "pack:/script", content = "from memory"};
    mrknlib.set_load_file_text_callback(read_virtual_text, *script);
    text, text_error := mrknlib.load_file_text("pack:/script");
    check(!text_error && text == "from memory", "virtual text");
    text, text_error = mrknlib.load_file_text("pack:/other");
    check(text.count == 0 && text_error.count > 0, "a declined text read fails");
    mrknlib.set_load_file_text_callback(null);
    text, text_error = mrknlib.load_file_text("pack:/script");
    check(text_error.count > 0, "a cleared text read callback stops answering");

    saved: Virtual_File;
    mrknlib.set_save_file_data_callback(write_virtual_data, *saved);
    ok: bool;
    ok, error = mrknlib.save_file_data(in_folder("virtual.bin"), .[9, 0]);
    check(ok && !error && saved.content == "\x09\x00" && saved.path == in_folder("virtual.bin"), "binary write reaches the callback");
    check_absent("virtual.bin");
    saved.accepts = false;
    ok, error = mrknlib.save_file_data(in_folder("virtual.bin"), .[9]);
    check_failed(ok, error, "a declined binary write");
    check_absent("virtual.bin");
    mrknlib.set_save_file_data_callback(null);
    check(mrknlib.save_file_data(in_folder("virtual.bin"), .[5]), "a cleared write callback restores the disk");
    check_disk("virtual.bin", "\x05");

    note: Virtual_File;
    mrknlib.set_save_file_text_callback(write_virtual_text, *note);
    ok, error = mrknlib.save_file_text(in_folder("note.txt"), "line\r\n");
    check(ok && !error && note.content == "line\r\n", "text write reaches the callback");
    check_absent("note.txt");
    note.accepts = false;
    ok, error = mrknlib.save_file_text(in_folder("note.txt"), "line");
    check_failed(ok, error, "a declined text write");
    check_absent("note.txt");
    mrknlib.set_save_file_text_callback(null);
    check(mrknlib.save_file_text(in_folder("note.txt"), "disk"), "a cleared text write callback restores the disk");
    check_disk("note.txt", "disk");
}

check_callback_users :: () {
    source := Virtual_File.{path = "pack:/a", content = "one two one"};
    target: Virtual_File;
    mrknlib.set_load_file_data_callback(read_virtual_data, *source);
    mrknlib.set_save_file_data_callback(write_virtual_data, *target);
    ok, error := mrknlib.file_copy("pack:/a", in_folder("copied-virtual"));
    check(ok && !error && target.content == "one two one", "file_copy uses both binary callbacks");
    check_absent("copied-virtual");
    for destination: string.["pack:/b", "pack:/levels/b", in_folder("only-virtual/b")] {
        target.content = "";
        ok, error = mrknlib.file_copy("pack:/a", destination);
        check(ok && !error && target.content == "one two one" && target.path == destination, "file_copy to a virtual place");
    }
    check_absent("only-virtual");
    target.accepts = false;
    ok, error = mrknlib.file_copy("pack:/a", in_folder("only-virtual/b"));
    check_failed(ok, error, "a copy with a declined write");
    check_absent("only-virtual");

    place("real.txt", "real");
    ok, error = mrknlib.file_move(in_folder("real.txt"), in_folder("real-moved.txt"));
    check(ok && !error, "file_move works on the disk while callbacks are set");
    check_disk("real-moved.txt", "real");
    mrknlib.set_load_file_data_callback(null);
    mrknlib.set_save_file_data_callback(null);

    edited: Virtual_File;
    mrknlib.set_load_file_text_callback(read_virtual_text, *source);
    mrknlib.set_save_file_text_callback(write_virtual_text, *edited);
    ok, error = mrknlib.file_text_replace("pack:/a", "one", "1");
    check(ok && !error && edited.content == "1 two 1", "file_text_replace uses both text callbacks");
    ok, error = mrknlib.export_data_as_code(.[0], "pack:/zero.jai");
    check(ok && !error && edited.path == "pack:/zero.jai", "export_data_as_code uses the text save callback");
    edited.accepts = false;
    ok, error = mrknlib.file_text_replace("pack:/a", "one", "1");
    check_failed(ok, error, "a replacement with a declined save");
    ok, error = mrknlib.export_data_as_code(.[0], "pack:/zero.jai");
    check_failed(ok, error, "a declined code export");
    mrknlib.set_load_file_text_callback(null);
    mrknlib.set_save_file_text_callback(null);
}

check_copy_and_move :: () {
    place("source.txt", "new");
    place("target.txt", "old and longer");
    ok, error := mrknlib.file_copy(in_folder("source.txt"), in_folder("target.txt"));
    check(ok && !error, "copy over an existing file");
    check_disk("target.txt", "new");
    check_disk("source.txt", "new");
    ok, error = mrknlib.file_copy(in_folder("source.txt"), in_folder("made/by/copy.txt"));
    check(ok && !error, "copy creates missing directories");
    check_disk("made/by/copy.txt", "new");
    ok, error = mrknlib.file_copy(in_folder("source.txt"), in_folder("source.txt"));
    check(ok && !error, "copy a file onto itself");
    check_disk("source.txt", "new");
    place("empty.txt", "");
    check(mrknlib.file_copy(in_folder("empty.txt"), in_folder("empty-copy.txt")), "copy an empty file");
    check_disk("empty-copy.txt", "");

    ok, error = mrknlib.file_copy(in_folder("missing.txt"), in_folder("target.txt"));
    check_failed(ok, error, "copy of a missing file");
    check_disk("target.txt", "new");
    ok, error = mrknlib.file_copy(in_folder("missing.txt"), in_folder("unmade/target.txt"));
    check_failed(ok, error, "copy of a missing file to a new directory");
    check_absent("unmade");
    ok, error = mrknlib.file_copy(in_folder("directory"), in_folder("unmade/target.txt"));
    check_failed(ok, error, "copy of a directory");
    ok, error = mrknlib.file_copy(in_folder("source.txt"), in_folder("target.txt/child.txt"));
    check_failed(ok, error, "copy below a file");

    place("moving.txt", "moved");
    ok, error = mrknlib.file_move(in_folder("moving.txt"), in_folder("target.txt"));
    check(ok && !error, "move over an existing file");
    check_disk("target.txt", "moved");
    check_absent("moving.txt");
    ok, error = mrknlib.file_move(in_folder("target.txt"), in_folder("made/by/move/target.txt"));
    check(ok && !error, "move creates missing directories");
    check_disk("made/by/move/target.txt", "moved");
    check_absent("target.txt");
    ok, error = mrknlib.file_move(in_folder("source.txt"), in_folder("source.txt"));
    check(ok && !error, "move a file onto itself");
    check_disk("source.txt", "new");

    ok, error = mrknlib.file_move(in_folder("missing.txt"), in_folder("source.txt"));
    check_failed(ok, error, "move of a missing file");
    check_disk("source.txt", "new");
    ok, error = mrknlib.file_move(in_folder("source.txt"), in_folder("directory"));
    check_failed(ok, error, "move onto a directory");
    check_disk("source.txt", "new");
    ok, error = mrknlib.file_move(in_folder("directory"), in_folder("directory-moved"));
    check_failed(ok, error, "move of a directory");
    check_absent("directory-moved");
}

check_rename_and_delete :: () {
    place("first.txt", "first");
    place("second.txt", "second");
    check(!File.file_move(in_folder("first.txt"), in_folder("second.txt")), "rename onto an existing file fails");
    check_disk("first.txt", "first");
    check_disk("second.txt", "second");
    check(File.file_move(in_folder("first.txt"), in_folder("renamed.txt")), "rename");
    check_disk("renamed.txt", "first");
    check_absent("first.txt");
    check(!File.file_move(in_folder("first.txt"), in_folder("third.txt")), "rename of a missing file fails");
    check(File.file_delete(in_folder("renamed.txt")), "delete");
    check_absent("renamed.txt");
    check(!File.file_delete(in_folder("renamed.txt")), "delete of a missing file fails");
    check(!File.file_delete(in_folder("directory")), "delete of a directory fails");
    check(File_Utilities.file_exists(in_folder("directory")), "the directory survives a file delete");
}

expect_text_index :: (file: string, search: string, expected: s64, name: string) {
    index, error := mrknlib.file_text_find_index(in_folder(file), search);
    check(!error && index == expected, tprint("%: index % instead of %, error '%'", name, index, expected, error));
}

check_replace_and_find :: () {
    place("words.txt", "one\r\ntwo one\n");
    ok, error := mrknlib.file_text_replace(in_folder("words.txt"), "one", "one more");
    check(ok && !error, "replace two matches");
    check_disk("words.txt", "one more\r\ntwo one more\n");
    place("run.txt", "aaaaa");
    ok, error = mrknlib.file_text_replace(in_folder("run.txt"), "aa", "");
    check(ok && !error, "matches do not overlap");
    check_disk("run.txt", "a");

    place("locked", "fixed text");
    set_locked_attributes(Win.FILE_ATTRIBUTE_READONLY);
    ok, error = mrknlib.file_text_replace(in_folder("locked"), "absent", "x");
    check(ok && !error, "no match leaves a read-only file alone and succeeds");
    ok, error = mrknlib.file_text_replace(in_folder("locked"), "fixed", "x");
    check_failed(ok, error, "a replacement in a read-only file");
    check_disk("locked", "fixed text");
    ok, error = mrknlib.save_file_text(in_folder("locked"), "x");
    check_failed(ok, error, "write to a read-only file");
    set_locked_attributes(Win.FILE_ATTRIBUTE_NORMAL);

    ok, error = mrknlib.file_text_replace(in_folder("run.txt"), "", "x");
    check_failed(ok, error, "an empty search");
    check_disk("run.txt", "a");
    ok, error = mrknlib.file_text_replace(in_folder("missing.txt"), "a", "b");
    check_failed(ok, error, "a replacement in a missing file");
    check_absent("missing.txt");

    expect_text_index("words.txt", "two", 10, "first index counts the carriage return");
    expect_text_index("words.txt", "one", 0, "first of several matches");
    expect_text_index("words.txt", "three", -1, "no match");
    expect_text_index("words.txt", "", 0, "an empty search matches at the start");
    index, find_error := mrknlib.file_text_find_index(in_folder("missing.txt"), "two");
    check(index == -1 && find_error.count > 0, "a search in a missing file fails");
}

check_exported_code :: () {
    check(_3D_CAF___TILES_V2_DATA.count == 3, "compiled export length");
    check(_3D_CAF___TILES_V2_DATA[0] == 0x00 && _3D_CAF___TILES_V2_DATA[1] == 0xff && _3D_CAF___TILES_V2_DATA[2] == 0x00, "compiled export bytes");
    check(NONE_DATA.count == 0, "compiled empty export");
    check(SEVENTEEN_DATA.count == 17, "compiled export longer than one line");
    for SEVENTEEN_DATA  check(it == it_index + 1, "compiled export order");
    ok, error := mrknlib.export_data_as_code(.[0x00, 0xff, 0x00], in_folder("level.v2.jai"));
    check(ok && !error, "export to disk");
    check_disk("level.v2.jai", "LEVEL_V2_DATA :: u8.[\n    0x00, 0xff, 0x00,\n];\n");
    ok, error = mrknlib.export_data_as_code(.[1], in_folder("absent/level.jai"));
    check_failed(ok, error, "export to a missing directory");
}

count_allocations :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, allocator_data: *void) -> *void {
    heap := context.default_allocator;
    result := heap.proc(mode, size, old_size, old_memory, heap.data);
    if mode == .ALLOCATE && result live_allocations += 1;
    if mode == .RESIZE && !old_memory && result live_allocations += 1;
    if mode == .FREE && old_memory live_allocations -= 1;
    return result;
}

check_ownership :: () {
    place("owned.txt", "owned one");
    path := in_folder("owned.txt");
    copy := in_folder("owned-copy.txt");
    missing := in_folder("missing.txt");
    after_reads, after_release: s64;
    {
        push_allocator(.{count_allocations, null});
        data := mrknlib.load_file_data(path);
        text := mrknlib.load_file_text(path);
        after_reads = live_allocations;
        array_free(data);
        free(text);
        mrknlib.load_file_data(missing);
        mrknlib.load_file_text(missing);
        mrknlib.file_copy(path, copy);
        mrknlib.file_move(copy, path);
        mrknlib.file_text_replace(path, "one", "two");
        mrknlib.file_text_replace(path, "absent", "two");
        mrknlib.file_text_find_index(path, "two");
        mrknlib.export_data_as_code(.[1, 2], copy);
        after_release = live_allocations;
    }
    check(after_reads == 2, tprint("two reads leave two owned blocks, got %", after_reads));
    check(after_release == 0, tprint("everything else is released, % blocks remain", after_release));
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-files-");
    if Temporary.failed(failure) {
        print("FAIL could not create a temporary directory\n");
        exit(1);
    }
    started_in = get_working_directory();

    check_bytes();
    check_text();
    check_unicode_names();
    check_disk_failures();
    check_callbacks();
    check_callback_users();
    check_copy_and_move();
    check_rename_and_delete();
    check_replace_and_find();
    check_exported_code();
    check_ownership();

    check(set_working_directory(started_in), "restore the working directory");
    path := copy_temporary_string(folder.path);
    Temporary.remove_temp_dir(*folder);
    check(!File_Utilities.file_exists(path), "remove the temporary directory");
    print("PASS file contents and callbacks\n");
}
