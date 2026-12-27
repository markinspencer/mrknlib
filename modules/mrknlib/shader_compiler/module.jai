LIBRARY :: "shaderc_shared.dll";
NEEDS_LIBRARY :: "Own shaders need shaderc_shared.dll beside the program.";

Stage :: enum s32 { VERTEX; FRAGMENT; }

Rules :: enum { VULKAN; OPENGL; OPENGL_WITH_330; }

Compilation :: struct {
    words: [] u32;
    ignored_start_values: bool;
}

Macro :: struct { name, value: string; }

compile :: (source: string, stage: Stage, name: string, macros: [] Macro, rules := Rules.VULKAN) -> Compilation, messages: string, error: string {
    error := load_library();
    if error return .{}, "", error;
    options := calls.compile_options_initialize();
    defer calls.compile_options_release(options);
    if rules == .VULKAN {
        calls.set_target_env(options, .VULKAN, VULKAN_1_1);
        calls.set_vulkan_rules_relaxed(options, true);
        calls.set_auto_bind_uniforms(options, true);
    } else {
        calls.set_target_env(options, .OPENGL, OPENGL_4_5);
    }
    if rules == .OPENGL_WITH_330 calls.set_forced_version_profile(options, 330, .CORE);
    calls.set_auto_map_locations(options, true);
    calls.set_optimization_level(options, .ZERO);
    for macros calls.add_macro_definition(options, it.name.data, xx it.name.count, it.value.data, xx it.value.count);

    result := calls.compile_into_spv(compiler, source.data, xx source.count, stage, temp_c_string(name), temp_c_string("main"), options);
    if !result return .{}, "", "The shader compiler ran out of memory.";
    defer calls.result_release(result);
    messages := to_string(calls.result_get_error_message(result));
    if calls.result_get_compilation_status(result) != .SUCCESS return .{}, copy_temporary_string(messages), "";
    bytes := cast(s64) calls.result_get_length(result);
    compiled := Compilation.{words = NewArray(bytes / size_of(u32), u32, initialize = false)};
    memcpy(compiled.words.data, calls.result_get_bytes(result), bytes);
    compiled.ignored_start_values = String.contains(messages, "Ignoring initializer");
    return compiled, "", "";
}

#scope_file

#import "Basic";
String :: #import "String";
File_Utilities :: #import "File_Utilities";
SDL :: #import "Extensions/SDL3";
paths :: #import "mrknlib/package_paths";

VULKAN_1_1 :: 0x40_1000;
OPENGL_4_5 :: 450;

Target :: enum s32 { VULKAN; OPENGL; }
Optimization :: enum s32 { ZERO; }
Profile :: enum s32 { CORE :: 1; }
Status :: enum s32 { SUCCESS; }

Compiler :: *void;
Options :: *void;
Result :: *void;

Calls :: struct {
    compiler_initialize: #type () -> Compiler #c_call;
    compile_options_initialize: #type () -> Options #c_call;
    compile_options_release: #type (options: Options) #c_call;
    set_target_env: #type (options: Options, target: Target, version: u32) #c_call;
    set_vulkan_rules_relaxed: #type (options: Options, enable: bool) #c_call;
    set_auto_bind_uniforms: #type (options: Options, enable: bool) #c_call;
    set_auto_map_locations: #type (options: Options, enable: bool) #c_call;
    set_optimization_level: #type (options: Options, level: Optimization) #c_call;
    set_forced_version_profile: #type (options: Options, version: s32, profile: Profile) #c_call;
    add_macro_definition: #type (options: Options, name: *u8, name_length: u64, value: *u8, value_length: u64) #c_call;
    compile_into_spv: #type (compiler: Compiler, source: *u8, source_length: u64, stage: Stage, file_name: *u8, entry_point: *u8,
                             options: Options) -> Result #c_call;
    result_get_compilation_status: #type (result: Result) -> Status #c_call;
    result_get_error_message: #type (result: Result) -> *u8 #c_call;
    result_get_length: #type (result: Result) -> u64 #c_call;
    result_get_bytes: #type (result: Result) -> *u8 #c_call;
    result_release: #type (result: Result) #c_call;
}

calls: Calls;
compiler: Compiler;

load_library :: () -> error: string {
    if compiler return "";
    path := tprint("%%", paths.executable_directory(), LIBRARY);
    if !File_Utilities.file_exists(path) {
        return tprint("% tools/build-project.ps1 copies it there. It is missing in %.", NEEDS_LIBRARY, paths.executable_directory());
    }
    library := SDL.SDL_LoadObject(temp_c_string(path));
    if !library {
        return tprint("% needs the Microsoft Visual C++ runtime for x64 (2015 or newer). Install it on this computer. Windows says: %",
                      LIBRARY, to_string(SDL.SDL_GetError()));
    }
    names :: string.[
        "shaderc_compiler_initialize", "shaderc_compile_options_initialize", "shaderc_compile_options_release",
        "shaderc_compile_options_set_target_env", "shaderc_compile_options_set_vulkan_rules_relaxed",
        "shaderc_compile_options_set_auto_bind_uniforms", "shaderc_compile_options_set_auto_map_locations",
        "shaderc_compile_options_set_optimization_level", "shaderc_compile_options_set_forced_version_profile",
        "shaderc_compile_options_add_macro_definition",
        "shaderc_compile_into_spv", "shaderc_result_get_compilation_status", "shaderc_result_get_error_message",
        "shaderc_result_get_length", "shaderc_result_get_bytes", "shaderc_result_release"
    ];
    #assert size_of(Calls) == names.count * size_of(*void);
    pointers := cast(**void) *calls;
    for names {
        pointers[it_index] = xx SDL.SDL_LoadFunction(library, temp_c_string(it));
        if !pointers[it_index] return tprint("% is not a shaderc library that fits. It has no %.", path, it);
    }
    compiler = calls.compiler_initialize();
    return ifx compiler then "" else "The shader compiler could not start.";
}
