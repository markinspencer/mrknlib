Library :: *SDL.SDL_SharedObject;

path_beside_program :: (file: string) -> string {
    return tprint("%%", paths.executable_directory(), file);
}

open_beside_program :: (file: string, need: string) -> Library, error: string {
    path := path_beside_program(file);
    if !File_Utilities.file_exists(path) {
        return null, tprint("% tools/build-project.ps1 copies it there. It is missing in %.", need, paths.executable_directory());
    }
    library, reason := open(path);
    if !reason return library, "";
    return null, tprint("% needs the Microsoft Visual C++ runtime for x64 (2015 or newer). Install it on this computer. Windows says: %",
                              file, reason);
}

open :: (path: string) -> Library, error: string {
    library := SDL.SDL_LoadObject(temp_c_string(path));
    return library, ifx library then "" else to_string(SDL.SDL_GetError());
}

find_calls :: (library: Library, calls: *$T, names: [] string) -> missing: string {
    assert(size_of(T) == names.count * size_of(*void));
    pointers := cast(**void) calls;
    for names {
        pointers[it_index] = xx SDL.SDL_LoadFunction(library, temp_c_string(it));
        if !pointers[it_index] return it;
    }
    return "";
}

close :: (library: Library) {
    SDL.SDL_UnloadObject(library);
}

#scope_file

#import "Basic";
File_Utilities :: #import "File_Utilities";
SDL :: #import "Extensions/SDL3";
paths :: #import "mrknlib/package_paths";
