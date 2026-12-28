Library :: *SDL.SDL_SharedObject;

open_beside_program :: (file: string, need: string) -> Library, path: string, error: string {
    directory := paths.executable_directory();
    path := tprint("%%", directory, file);
    if !File_Utilities.file_exists(path) {
        return null, path, tprint("% tools/build-project.ps1 copies it there. It is missing in %.", need, directory);
    }
    library, reason := open(path);
    if !reason return library, path, "";
    return null, path, tprint("% needs the Microsoft Visual C++ runtime for x64 (2015 or newer). Install it on this computer. Windows says: %",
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
