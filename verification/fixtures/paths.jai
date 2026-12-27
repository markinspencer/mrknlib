#import "Basic";
#import "String";
File :: #import "File";
File_Utilities :: #import "File_Utilities";
System :: #import "System";
Temporary :: #import "Extensions/File";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";

Name_Parts :: struct {
    path, directory, file, stem, extension: string;
    has_extension: bool;
}

folder: Temporary.Temp_Dir;
started_in: string;

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

check :: (condition: bool, name: string) {
    if condition return;
    print("FAIL %\n", name);
    set_working_directory(started_in);
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

check_text :: (actual: string, expected: string, name: string) {
    check(actual == expected, tprint("% gave [%] instead of [%]", name, actual, expected));
}

check_name_parts :: () {
    expected := Name_Parts.[
        .{"assets/level.v2.png", "assets/", "level.v2.png", "level.v2", "png", true},
        .{"assets\\level.v2.png", "assets\\", "level.v2.png", "level.v2", "png", true},
        .{"a\\b/c.txt", "a\\b/", "c.txt", "c", "txt", true},
        .{"dir.v2/readme", "dir.v2/", "readme", "readme", "", false},
        .{"readme", "", "readme", "readme", "", false},
        .{"dir/.gitignore", "dir/", ".gitignore", ".gitignore", "", false},
        .{"C:\\", "C:\\", "", "", "", false},
        .{"C:\\level.png", "C:\\", "level.png", "level", "png", true},
        .{"assets/levels/", "assets/levels/", "", "", "", false},
        .{"", "", "", "", "", false},
    ];
    for expected {
        extension, found := path_extension(it.path);
        check_text(path_strip_filename(it.path), it.directory, tprint("directory of %", it.path));
        check_text(path_filename(it.path), it.file, tprint("file name of %", it.path));
        check_text(basename(it.path), it.stem, tprint("stem of %", it.path));
        check_text(extension, it.extension, tprint("extension of %", it.path));
        check(found == it.has_extension, tprint("extension presence of %", it.path));
    }
    extension := path_extension("assets/level.v2.png");
    check_text(tprint(".%", extension), ".png", "extension with its dot");
}

check_parents :: () {
    pairs := [2] string.[
        .["assets/levels/one", "assets/levels"],
        .["assets/levels/", "assets"],
        .["assets\\levels", "assets"],
        .["assets", ""],
        .["", ""],
        .["C:\\raylib\\", "C:\\"],
        .["C:\\raylib\\src", "C:\\raylib"],
        .["C:/raylib", "C:/"],
        .["C:\\", "C:\\"],
        .["/usr", "/"],
        .["\\\\server\\share\\levels", "\\\\server\\share\\"],
        .["\\\\server\\share", "\\\\server\\share"],
    ];
    for pairs check_text(mrknlib.get_prev_directory_path(it[0]), it[1], tprint("parent of %", it[0]));

    check(File.make_directory_if_it_does_not_exist(in_folder("world")), "place a directory");
    check(File.write_entire_file(in_folder("world/map.txt"), "map"), "place a file in the directory");
    check_text(mrknlib.get_prev_directory_path(in_folder("world")), folder.path, "directory before an existing directory");
    check_text(mrknlib.get_prev_directory_path(in_folder("world/map.txt")), folder.path, "directory before the directory of an existing file");
}

check_extensions :: () {
    check(mrknlib.is_file_extension("tile.png", "png"), "extension without a dot");
    check(mrknlib.is_file_extension("tile.png", ".png"), "extension with a dot");
    check(mrknlib.is_file_extension("TILE.PnG", ".pNg"), "extension letter case");
    check(mrknlib.is_file_extension("art/tile.v2.jpg", "png;.bmp;jpg"), "last of several extensions");
    check(!mrknlib.is_file_extension("tile.jpeg", "png;jpg"), "none of several extensions");
    check(!mrknlib.is_file_extension("tile.png.bak", "png"), "only the final extension counts");
    check(!mrknlib.is_file_extension("tilepng", "png"), "a name that ends in the letters");
    check(!mrknlib.is_file_extension("art.png/readme", "png"), "a dotted directory");
    check(!mrknlib.is_file_extension(".png", "png"), "a leading dot starts a name");
    check(mrknlib.is_file_extension("dir/.png", ".png"), "a name that is only an extension in a directory");
    check(mrknlib.is_file_extension("dir\\.png", ".png"), "a name that is only an extension after a backslash");
    check(!mrknlib.is_file_extension("dir/.png", ".jpg"), "another name that is only an extension");
    check(!mrknlib.is_file_extension("tile.png", ""), "no extensions to match");
    check(!mrknlib.is_file_extension("", "png"), "an empty path");
}

check_absolute :: () {
    for string.["C:\\x", "C:/x", "z:\\", "\\\\server\\share", "//server/share", "\\\\?\\C:\\x"] {
        check(mrknlib.is_path_absolute(it), tprint("% should be absolute", it));
    }
    for string.["", "x", "C:x", "C:", "\\x", "/x", "1:\\x", "..\\x", "\\"] {
        check(!mrknlib.is_path_absolute(it), tprint("% should not be absolute", it));
    }
}

repeated :: (text: string, count: s64) -> string {
    builder: String_Builder;
    for 1..count append(*builder, text);
    return builder_to_string(*builder,, temp);
}

check_file_names :: () {
    for string.["level.v2.png", ".gitignore", "no extension", "caf\xc3\xa9.txt", "\xf0\x9f\x98\x80", "console", "CONX.txt",
                "COM10", "COM", "COM0", "lpt", "my.con", "a..b", " leading", "it's [ok] (1) #&%+,;=@~`{}!$^-_"] {
        check(mrknlib.is_file_name_valid(it), tprint("[%] should be valid", it));
    }
    for string.["", ".", "..", "...", "a.", "a ", " ", "a<b", "a>b", "a:b", "a\"b", "a/b", "a\\b", "a|b", "a?b", "a*b",
                "a\x00b", "a\x01b", "a\x1fb", "a\nb", "\xff.txt", "\xc3",
                "CON", "con", "Con.txt", "PRN", "AUX", "NUL", "nul.tar.gz", "nul .txt", "COM1", "com9.log", "LPT1", "lpt9",
                "COM\xc2\xb9", "LPT\xc2\xb3.txt", "CONIN$", "conout$"] {
        check(!mrknlib.is_file_name_valid(it), tprint("[%] should be invalid", it));
    }

    emoji := "\xf0\x9f\x98\x80";
    for limit: s64.[255, 256] {
        fits := limit == 255;
        ascii := repeated("n", limit);
        accented := repeated("\xc3\xa9", limit);
        paired := tprint("%1%2", repeated(emoji, 127), repeated("n", limit - 254));
        for name: string.[ascii, accented, paired] {
            check(mrknlib.is_file_name_valid(name) == fits, tprint("a name of % UTF-16 units", limit));
            long_path := tprint("\\\\?\\%\\%", copy_with_backslashes(folder.path), name);
            check(File.write_entire_file(long_path, "") == fits, tprint("Windows creates a name of % UTF-16 units", limit));
            check(File.file_delete(long_path) == fits, tprint("remove the name of % UTF-16 units", limit));
        }
    }
}

copy_with_backslashes :: (path: string) -> string {
    result := copy_temporary_string(path);
    path_overwrite_separators(result, #char "\\");
    return result;
}

check_directory_and_file :: () {
    check(File.write_entire_file(in_folder("three.bin"), "\x00\xff\x00"), "place a file");
    directory, exists := File_Utilities.is_directory(in_folder("three.bin"));
    check(exists && !directory, "a file is a file");
    directory, exists = File_Utilities.is_directory(folder.path);
    check(exists && directory, "a directory is a directory");
    directory, exists = File_Utilities.is_directory(in_folder("missing"));
    check(!exists && !directory, "a missing path is neither");
    check(File_Utilities.file_exists(in_folder("three.bin")), "a file exists");
    check(File_Utilities.file_exists(folder.path), "a directory exists");
    check(!File_Utilities.file_exists(in_folder("missing")), "a missing path does not exist");
    check(!File_Utilities.file_exists(in_folder("three.bin\x00.txt")), "an embedded zero does not cut the path");
}

check_length_and_time :: () {
    wide_name := u16.[0x74, 0x68, 0x72, 0x65, 0x65, 0x2e, 0x62, 0x69, 0x6e, 0];
    check(set_working_directory(folder.path), "enter the temporary directory");
    handle := Win.CreateFileW(wide_name.data, Win.GENERIC_WRITE, 0, null, Win.OPEN_EXISTING, 0, null);
    check(handle != Win.INVALID_HANDLE_VALUE, "open the file to date it");
    ticks_at_2001_09_09_01_46_40 := 126444736000000000;
    stamp: Win.FILETIME;
    stamp.dwLowDateTime = cast,trunc(u32) ticks_at_2001_09_09_01_46_40;
    stamp.dwHighDateTime = cast(u32) (ticks_at_2001_09_09_01_46_40 >> 32);
    check(Win.SetFileTime(handle, null, null, *stamp) != 0, "date the file");
    Win.CloseHandle(handle);

    modified, length, found := File_Utilities.file_modtime_and_size(in_folder("three.bin"));
    check(found && length == 3, "file length");
    seconds, ok := to_seconds(modified - APOLLO_TIME_FOR_JAN_1_1970);
    check(ok && seconds == 1000000000, tprint("modified time in Unix seconds, got %", seconds));
    _, length, found = File_Utilities.file_modtime_and_size(in_folder("missing"));
    check(!found && length == 0, "a missing file has no length or time");
}

check_hidden :: () {
    hidden, error := mrknlib.is_file_hidden(in_folder("three.bin"));
    check(!error && !hidden, "an ordinary file is visible");
    check(File.write_entire_file(in_folder(".dotfile"), ""), "place a dot file");
    hidden, error = mrknlib.is_file_hidden(in_folder(".dotfile"));
    check(!error && !hidden, "a leading dot does not hide a file on Windows");

    accented := u16.[0xe9, 0];
    check(File.write_entire_file(in_folder("\xc3\xa9"), ""), "place an accented file");
    check(set_working_directory(folder.path), "enter the temporary directory");
    check(Win.SetFileAttributesW(accented.data, Win.FILE_ATTRIBUTE_HIDDEN) != 0, "hide the accented file");
    hidden, error = mrknlib.is_file_hidden(in_folder("\xc3\xa9"));
    check(!error && hidden, "a hidden file");

    veiled := u16.[0x76, 0];
    check(File.make_directory_if_it_does_not_exist(in_folder("v")), "make a directory");
    hidden, error = mrknlib.is_file_hidden(in_folder("v"));
    check(!error && !hidden, "an ordinary directory is visible");
    check(Win.SetFileAttributesW(veiled.data, Win.FILE_ATTRIBUTE_HIDDEN) != 0, "hide the directory");
    hidden, error = mrknlib.is_file_hidden(in_folder("v"));
    check(!error && hidden, "a hidden directory");
    for string.["", in_folder("missing"), in_folder("v\x00x")] {
        hidden, error = mrknlib.is_file_hidden(it);
        check(error && !hidden, tprint("hidden state of missing path [%]", it));
    }
}

check_working_directory :: () {
    executable_directory := copy_string(path_strip_filename(System.get_path_of_running_executable()));
    check(ends_with(executable_directory, "\\"), "the executable directory ends in a separator");
    launched_as := path_filename(get_command_line_arguments()[0]);
    check(File_Utilities.file_exists(tprint("%1%2", executable_directory, launched_as)), "the executable is in its directory");

    nested := in_folder("made/\xf0\x9f\x98\x80/deep");
    check(!File.make_directory_if_it_does_not_exist(nested), "one level cannot make missing parents");
    check(File.make_directory_if_it_does_not_exist(nested, recursive = true), "make missing parents");
    check(File.make_directory_if_it_does_not_exist(nested, recursive = true), "making an existing directory succeeds");
    check(!File.make_directory_if_it_does_not_exist(in_folder("three.bin/deep"), recursive = true), "a file cannot be a parent");
    check(!File.make_directory_if_it_does_not_exist("", recursive = true), "an empty directory path");

    check(set_working_directory(nested), "enter the nested directory");
    current := get_working_directory();
    check(ends_with(current, "\\made\\\xf0\x9f\x98\x80\\deep"), tprint("working directory, got %", current));
    check(File.write_entire_file("relative.txt", ""), "write a relative path");
    check(File_Utilities.file_exists(in_folder("made/\xf0\x9f\x98\x80/deep/relative.txt")), "relative paths start at the working directory");
    for string.["", "missing", "relative.txt"] check(!set_working_directory(it), tprint("cannot enter [%]", it));
    check_text(get_working_directory(), current, "a failed change keeps the working directory");
    check_text(path_strip_filename(System.get_path_of_running_executable()), executable_directory, "executable directory after a change");
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-paths-");
    if Temporary.failed(failure) {
        print("FAIL could not create a temporary directory\n");
        exit(1);
    }
    started_in = get_working_directory();

    check_name_parts();
    check_parents();
    check_extensions();
    check_absolute();
    check_file_names();
    check_directory_and_file();
    check_length_and_time();
    check_hidden();
    check_working_directory();

    check(set_working_directory(started_in), "restore the working directory");
    check_text(get_working_directory(), started_in, "restored working directory");
    path := copy_temporary_string(folder.path);
    Temporary.remove_temp_dir(*folder);
    check(!File_Utilities.file_exists(path), "remove the temporary directory");
    print("PASS file metadata and paths\n");
}
