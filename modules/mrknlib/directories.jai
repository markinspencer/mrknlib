scan_directory :: (path: string, recursive := false, files := true, directories := false,
                   extensions: [] string = .[]) -> [] string, string {
    scan := Scan.{files = files, directories = directories, extensions = extensions};
    complete := File_Utilities.visit_files(joinable(path), recursive, *scan, collect, visit_directories = true);
    if !complete return scan.paths, tprint("Could not read all of the directory %.", path);
    return scan.paths, "";
}

release_paths :: (paths: [] string) {
    for paths  free(it);
    array_free(paths);
}

#scope_file

#import "Basic";

File_Utilities :: #import "File_Utilities";
String :: #import "String";

Scan :: struct {
    files, directories: bool;
    extensions: [] string;
    paths: [..] string;
}

collect :: (entry: *File_Utilities.File_Visit_Info, scan: *Scan) {
    if entry.is_directory {
        if !scan.directories return;
    } else {
        if !scan.files return;
        if scan.extensions && !has_extension(entry.short_name, ..scan.extensions) return;
    }
    array_add(*scan.paths, copy_string(entry.full_name));
}

joinable :: (path: string) -> string {
    if !String.ends_with(path, "\\") return path;
    return tprint("%/", String.slice(path, 0, path.count - 1));
}
