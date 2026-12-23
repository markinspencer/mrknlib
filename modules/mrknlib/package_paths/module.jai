executable_directory :: () -> string {
    return String.path_strip_filename(System.get_path_of_running_executable());
}

#scope_file

String :: #import "String";
System :: #import "System";
