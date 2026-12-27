Backend :: enum { VULKAN; D3D12; }

Shader_Set :: enum {
    DEFAULTS;
    LIGHTING;
    FILTERING;
    EFFECTS;
    VERTEX_COLORS;
}

load :: (backend: Backend, module: string, set: Shader_Set) -> [] u8, string {
    base := paths.executable_directory();
    format := ifx backend == .VULKAN then "Vulkan SPIR-V" else "Direct3D 12 DXIL";
    folder := ifx backend == .VULKAN then "shaders" else "dxil";
    extension := ifx backend == .VULKAN then "spv" else "dxil";
    name := tprint("%.%", module, extension);
    if !base return .{}, tprint("%: could not locate the executable directory for %/%.", format, folder, name);

    path := tprint("%%/%", base, folder, name);
    rebuild := ifx backend == .VULKAN then "tools/build-shaders.ps1 -Backend vulkan" else "tools/build-shaders.ps1 -Backend d3d12";
    help := tprint("Rebuild the package or run % with -OutputDirectory set to the executable directory.", rebuild);
    size: u64;
    code := SDL.SDL_LoadFile(temp_c_string(path), *size);
    if !code return .{}, tprint("%: could not load % (%). %", format, path, to_string(SDL.SDL_GetError()), help);

    bytes: [] u8 = .{xx size, xx code};
    error := validate(backend, format, folder, base, path, module, bytes, set, help);
    if error {
        SDL.SDL_free(code);
        return .{}, error;
    }
    return bytes, "";
}

#scope_file

#import "Basic";

Digest :: #import "Extensions/Digest";
SDL :: #import "Extensions/SDL3";
paths :: #import "mrknlib/package_paths";

default_modules :: string.["rectangle.vert", "rectangle.frag", "sprite.vert", "sprite.frag",
                            "triangle.vert", "triangle.frag", "mesh.vert", "instances.vert", "mesh.frag"];
lighting_modules :: string.["lit_mesh.vert", "lit_mesh.frag"];
filtered_modules :: string.["mesh.filtered.frag", "lit_mesh.filtered.frag"];
effect_modules :: string.["rectangle.effect.frag", "sprite.effect.frag"];
vertex_color_modules :: string.["colored_mesh.vert", "colored_instances.vert", "colored_mesh.frag", "colored_mesh.filtered.frag"];

manifest_of :: (set: Shader_Set) -> file_name: string, modules: [] string {
    if set == {
        case .LIGHTING;      return "lighting.sha256", lighting_modules;
        case .FILTERING;     return "filtering.sha256", filtered_modules;
        case .EFFECTS;       return "effects.sha256", effect_modules;
        case .VERTEX_COLORS; return "vertex-colors.sha256", vertex_color_modules;
    }
    return "defaults.sha256", default_modules;
}

validate :: (backend: Backend, format: string, folder: string, base: string, path: string,
             module: string, bytes: [] u8, set: Shader_Set, help: string) -> string {
    words := cast(*u32) bytes.data;
    valid := ifx backend == .VULKAN then bytes.count >= 20 && bytes.count % 4 == 0 && words[0] == 0x07230203
                                  else is_dxil_container(bytes);
    if !valid return tprint("%: invalid shader format in %. %", format, path, help);

    manifest_name, names := manifest_of(set);
    manifest := tprint("%%/%", base, folder, manifest_name);
    length: u64;
    sums := cast(*Digest.Sha256_Sum) SDL.SDL_LoadFile(temp_c_string(manifest), *length);
    defer SDL.SDL_free(sums);
    if !sums || length != cast(u64) names.count * size_of(Digest.Sha256_Sum) {
        return tprint("%: missing or invalid % for %. %", format, manifest, path, help);
    }
    for shader, index: names {
        if shader == module {
            if Digest.equal(Digest.digest(.SHA256, bytes), sums[index]) return "";
            return tprint("%: shader % does not match %. %", format, path, manifest, help);
        }
    }
    return tprint("%: shader % has no entry in %. %", format, path, manifest, help);
}

is_dxil_container :: (bytes: [] u8) -> bool {
    if bytes.count < 32 return false;
    words := cast(*u32) bytes.data;
    if words[0] != 0x43425844 || cast(s64) words[6] != bytes.count return false;
    count := cast(s64) words[7];
    if count > (bytes.count - 32) / 4 return false;
    for i: 0..count - 1 {
        offset := cast(s64) words[8 + i];
        if offset < 32 + 4 * count || offset > bytes.count - 8 return false;
        part := cast(*u32) (bytes.data + offset);
        if cast(s64) part[1] > bytes.count - offset - 8 return false;
        if part[0] == 0x4c495844 && part[1] >= 24 return true;
    }
    return false;
}
