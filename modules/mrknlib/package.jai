package_asset_path :: (name: string, explicit_path: string = "") -> string, string {
    if explicit_path return explicit_path, "";
    component_start: s64;
    for byte, i: name {
        if byte == 0 || byte == #char ":" return "", tprint("Invalid package asset path %.", name);
        if byte == #char "/" || byte == #char "\\" {
            if !valid_component(name, component_start, i) return "", tprint("Invalid package asset path %.", name);
            component_start = i + 1;
        }
    }
    if !valid_component(name, component_start, name.count) return "", tprint("Invalid package asset path %.", name);
    base := paths.executable_directory();
    if !base return "", tprint("Could not locate the executable directory for asset %.", name);
    return tprint("%assets/%", base, name), "";
}

#scope_file

#import "Basic";

paths :: #import "mrknlib/package_paths";

valid_component :: (path: string, first: s64, end: s64) -> bool {
    return first < end && path[end - 1] != #char "." && path[end - 1] != #char " ";
}
