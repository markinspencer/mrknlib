#import "Basic";
#import "String";
File :: #import "File";
File_Utilities :: #import "File_Utilities";
Process :: #import "Process";
Temporary :: #import "Extensions/File";
mrknlib :: #import "mrknlib";

folder: Temporary.Temp_Dir;
live_allocations: s64;

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

check :: (condition: bool, name: string) {
    if condition return;
    print("FAIL %\n", name);
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

check_paths :: (paths: [] string, error: string, root: string, expected: [] string, name: string) {
    check(!error, tprint("% reported %", name, error));
    check(paths.count == expected.count, tprint("% found % paths instead of %: %", name, paths.count, expected.count, paths));
    for wanted: expected {
        matches := 0;
        for path: paths  if path == tprint("%/%", root, wanted) matches += 1;
        check(matches == 1, tprint("% listed % % times: %", name, wanted, matches, paths));
    }
}

place :: (name: string) {
    check(File.write_entire_file(in_folder(name), name), tprint("fixture could not place %", name));
}

place_directory :: (name: string) {
    check(File.make_directory_if_it_does_not_exist(in_folder(name), recursive = true), tprint("fixture could not make %", name));
}

place_junction :: (name: string, target: string) {
    link := copy_temporary_string(in_folder(name));
    destination := copy_temporary_string(in_folder(target));
    path_overwrite_separators(link, #char "\\");
    path_overwrite_separators(destination, #char "\\");
    result := Process.run_command("cmd.exe", "/c", "mklink", "/J", link, destination, capture_and_return_output = true);
    check(result.type == .EXITED && result.exit_code == 0, tprint("fixture could not link % to %", name, target));
}

check_tree :: () {
    place_directory("tree/sub");
    place("tree/a.png");
    place("tree/b.txt");
    place("tree/sub/c.png");
    root := in_folder("tree");

    paths, error := mrknlib.load_directory_files(root, "FILES*", false);
    check_paths(paths, error, root, .["a.png", "b.txt"], "files only");
    paths, error = mrknlib.load_directory_files(root, "", false);
    check_paths(paths, error, root, .["a.png", "b.txt"], "an empty filter");
    paths, error = mrknlib.load_directory_files(root);
    check_paths(paths, error, root, .["a.png", "b.txt", "sub"], "files and directories");
    paths, error = mrknlib.load_directory_files(root, "DIRS*", false);
    check_paths(paths, error, root, .["sub"], "directories only");
    paths, error = mrknlib.load_directory_files(root, ".png", false);
    check_paths(paths, error, root, .["a.png"], "immediate PNG files");
    paths, error = mrknlib.load_directory_files(root, "PNG", true);
    check_paths(paths, error, root, .["a.png", "sub/c.png"], "recursive PNG files");
    paths, error = mrknlib.load_directory_files(root, "png;txt", true);
    check_paths(paths, error, root, .["a.png", "b.txt", "sub/c.png"], "recursive PNG and text files");
    paths, error = mrknlib.load_directory_files(root, "*.*", true);
    check_paths(paths, error, root, .["a.png", "b.txt", "sub", "sub/c.png"], "recursive files and directories");
    paths, error = mrknlib.load_directory_files(root, "DIRS*", true);
    check_paths(paths, error, root, .["sub"], "recursive directories");
    paths, error = mrknlib.load_directory_files(root, "DIRS*;txt", false);
    check_paths(paths, error, root, .["b.txt", "sub"], "text files and directories");
    paths, error = mrknlib.load_directory_files(root, "wav", false);
    check_paths(paths, error, root, .[], "no match");
}

expect_count :: (count: s64, error: string, expected: s64, name: string) {
    check(count == expected && !error, tprint("% counted % instead of %, error '%'", name, count, expected, error));
}

check_counts :: () {
    root := in_folder("tree");
    count, error := mrknlib.get_directory_file_count(root);
    expect_count(count, error, 3, "files and directories");
    count, error = mrknlib.get_directory_file_count(root, "", false);
    expect_count(count, error, 2, "an empty filter");
    count, error = mrknlib.get_directory_file_count(root, "png", true);
    expect_count(count, error, 2, "recursive PNG files");
    count, error = mrknlib.get_directory_file_count(in_folder("missing"));
    check(count == 0 && error.count > 0, "counting in a missing directory should fail");
}

check_names :: () {
    place_directory("names/folder.png");
    place("names/\xf0\x9d\x84\x9e.png");
    place("names/caf\xc3\xa9.png");
    place("names/.png");
    root := in_folder("names");
    paths, error := mrknlib.load_directory_files(root, "png", false);
    check_paths(paths, error, root, .["\xf0\x9d\x84\x9e.png", "caf\xc3\xa9.png", ".png"], "Unicode names without a dotted directory");
    paths, error = mrknlib.load_directory_files(tprint("%/", root), "png", false);
    check_paths(paths, error, root, .["\xf0\x9d\x84\x9e.png", "caf\xc3\xa9.png", ".png"], "a trailing slash");
    paths, error = mrknlib.load_directory_files(tprint("%\\", root), "png", false);
    check_paths(paths, error, root, .["\xf0\x9d\x84\x9e.png", "caf\xc3\xa9.png", ".png"], "a trailing backslash");
}

check_failures :: () {
    for string.["missing", "tree/a.png", "tree\x00x"] {
        paths, error := mrknlib.load_directory_files(in_folder(it), "FILES*", false);
        check(paths.count == 0 && error.count > 0, tprint("scan of % should fail", it));
        mrknlib.unload_directory_files(paths);
    }
    paths, error := mrknlib.load_directory_files("", "FILES*", false);
    check(paths.count == 0 && error.count > 0, "scan of an empty path should fail");

    place_directory("empty");
    paths, error = mrknlib.load_directory_files(in_folder("empty"), "*.*", true);
    check_paths(paths, error, in_folder("empty"), .[], "an empty directory");
    mrknlib.unload_directory_files(paths);
}

check_drive_without_separator :: () {
    drive := slice(folder.path, 0, 2);
    started_in := get_working_directory();
    check(set_working_directory(in_folder("tree")), "fixture could not enter the tree");
    paths, error := mrknlib.load_directory_files(drive);
    set_working_directory(started_in);
    check_paths(paths, error, tprint("%.", drive), .["a.png", "b.txt", "sub"], "the current directory of a drive");
}

check_extended_path :: () {
    root := tprint("\\\\?\\%", in_folder("tree"));
    path_overwrite_separators(root, #char "\\");
    directory := File_Utilities.is_directory(root);
    check(directory, "Windows accepts the extended path");
    for string.[root, tprint("%\\", root)] {
        paths, error := mrknlib.load_directory_files(it, "FILES*", true);
        check(paths.count == 0 && error.count > 0, "scan of an extended path should fail");
    }
}

check_junctions :: () {
    place_directory("linked/inside");
    place_directory("outside");
    place("linked/inside/one.txt");
    place("outside/two.txt");
    place_junction("linked/inside/back", "linked");
    place_junction("linked/away", "outside");
    root := in_folder("linked");
    paths, error := mrknlib.load_directory_files(root, "*.*", true);
    check_paths(paths, error, root, .["inside", "inside/one.txt", "inside/back", "away", "away/two.txt"], "junctions");
}

set_listing :: (name: string, allowed: bool) {
    path := copy_temporary_string(in_folder(name));
    path_overwrite_separators(path, #char "\\");
    everyone :: "*S-1-1-0";
    result: Process.Process_Result;
    if allowed result = Process.run_command("icacls.exe", path, "/remove:d", everyone, capture_and_return_output = true);
    else result = Process.run_command("icacls.exe", path, "/deny", tprint("%:(RD)", everyone), capture_and_return_output = true);
    check(result.type == .EXITED && result.exit_code == 0, tprint("fixture could not change access to %", name));
}

check_denied_directory :: () {
    place_directory("guarded/closed");
    place("guarded/open.txt");
    place("guarded/closed/secret.txt");
    root := in_folder("guarded");
    set_listing("guarded/closed", allowed = false);
    paths, error := mrknlib.load_directory_files(root, "*.*", true);
    set_listing("guarded/closed", allowed = true);
    check(error.count > 0, "a denied directory is reported");
    check_paths(paths, "", root, .["open.txt", "closed"], "paths outside a denied directory");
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
    root := in_folder("tree");
    after_scan, after_release: s64;
    {
        push_allocator(.{count_allocations, null});
        paths := mrknlib.load_directory_files(root, "FILES*", true);
        after_scan = live_allocations;
        mrknlib.unload_directory_files(paths);
        after_release = live_allocations;
    }
    check(after_scan > 0, "a scan returns owned memory");
    check(after_release == 0, tprint("unload_directory_files leaves % blocks", after_release));
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-directories-");
    if Temporary.failed(failure) {
        print("FAIL could not create a temporary directory\n");
        exit(1);
    }

    check_tree();
    check_counts();
    check_names();
    check_failures();
    check_drive_without_separator();
    check_extended_path();
    check_junctions();
    check_denied_directory();
    check_ownership();

    path := copy_temporary_string(folder.path);
    Temporary.remove_temp_dir(*folder);
    check(!File_Utilities.file_exists(path), "remove the temporary directory");
    print("PASS directory scans\n");
}
