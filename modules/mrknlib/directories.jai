load_directory_files :: (dir_path: string) -> [] string, string {
    files, error := load_directory_files(dir_path, EVERYTHING, false);
    return files, error;
}

load_directory_files :: (base_path: string, filter: string, scan_subdirs: bool) -> [] string, string {
    scan := Scan.{keeps_paths = true};
    error := run(*scan, base_path, filter, scan_subdirs);
    return scan.paths, reported(error);
}

unload_directory_files :: (files: [] string) {
    for files  free(it);
    array_free(files);
}

get_directory_file_count :: (dir_path: string) -> s64, string {
    count, error := get_directory_file_count(dir_path, EVERYTHING, false);
    return count, error;
}

get_directory_file_count :: (base_path: string, filter: string, scan_subdirs: bool) -> s64, string {
    scan: Scan;
    error := run(*scan, base_path, filter, scan_subdirs);
    return scan.count, error;
}

#scope_file

#import "Basic";

File_Utilities :: #import "File_Utilities";
String :: #import "String";

EXTENDED_PATH_PREFIX :: "\\\\?\\";
EVERYTHING :: "*.*";
ANY_FILE :: "FILES*";
ANY_DIRECTORY :: "DIRS*";

Scan :: struct {
    extensions: string;
    any_file, directories, keeps_paths: bool;
    paths: [..] string;
    count: s64;
}

run :: (scan: *Scan, path: string, filter: string, recursive: bool) -> error: string {
    if String.begins_with(path, EXTENDED_PATH_PREFIX) {
        return tprint("Cannot scan %. Give a path without the % prefix.", path, EXTENDED_PATH_PREFIX);
    }

    everything := String.contains(filter, EVERYTHING);
    scan.extensions = filter;
    scan.any_file = !filter || everything || String.contains(filter, ANY_FILE);
    scan.directories = everything || String.contains(filter, ANY_DIRECTORY);
    complete := File_Utilities.visit_files(joinable(path), recursive, scan, collect, visit_directories = true);
    return ifx complete then "" else tprint("Could not read all of the directory %.", path);
}

collect :: (entry: *File_Utilities.File_Visit_Info, scan: *Scan) {
    if entry.is_directory {
        if !scan.directories return;
    } else if !scan.any_file && !is_file_extension(entry.full_name, scan.extensions) return;

    scan.count += 1;
    if scan.keeps_paths array_add(*scan.paths, copy_string(entry.full_name));
}

joinable :: (path: string) -> string {
    names_only_a_drive := path.count == 2 && path[1] == #char ":";
    if names_only_a_drive return tprint("%.", path);
    if !String.ends_with(path, "\\") return path;
    return tprint("%/", String.slice(path, 0, path.count - 1));
}
