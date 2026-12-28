LIBRARY :: "shaderc_shared.dll";
NEEDS_LIBRARY :: "Own shaders need shaderc_shared.dll beside the program.";

Stage :: enum s32 { VERTEX; FRAGMENT; }

Rules :: enum { VULKAN; OPENGL; OPENGL_WITH_330; }

Compilation :: struct {
    words: [] u32;
    ignored_start_values: bool;
}

Macro :: struct { name, value: string; }

compile :: (source: string, stage: Stage, name: string, macros: [] Macro, rules := Rules.VULKAN,
            keeps_lines := false) -> Compilation, messages: string, error: string {
    error := load_library();
    if !error && keeps_lines error = load_line_calls();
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
    if keeps_lines line_calls.set_generate_debug_info(options);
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
libraries :: #import "mrknlib/package_libraries";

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

Line_Calls :: struct {
    set_generate_debug_info: #type (options: Options) #c_call;
}

library: libraries.Library;
calls: Calls;
line_calls: Line_Calls;
compiler: Compiler;

load_library :: () -> error: string {
    if compiler return "";
    error: string;
    library, error = libraries.open_beside_program(LIBRARY, NEEDS_LIBRARY);
    if error return error;
    error = start_compiler();
    if error libraries.close(library);
    return error;
}

start_compiler :: () -> error: string {
    missing := libraries.find_calls(library, *calls, .[
        "shaderc_compiler_initialize", "shaderc_compile_options_initialize", "shaderc_compile_options_release",
        "shaderc_compile_options_set_target_env", "shaderc_compile_options_set_vulkan_rules_relaxed",
        "shaderc_compile_options_set_auto_bind_uniforms", "shaderc_compile_options_set_auto_map_locations",
        "shaderc_compile_options_set_optimization_level", "shaderc_compile_options_set_forced_version_profile",
        "shaderc_compile_options_add_macro_definition",
        "shaderc_compile_into_spv", "shaderc_result_get_compilation_status", "shaderc_result_get_error_message",
        "shaderc_result_get_length", "shaderc_result_get_bytes", "shaderc_result_release"
    ]);
    if missing return does_not_fit(missing);
    compiler = calls.compiler_initialize();
    return ifx compiler then "" else "The shader compiler could not start.";
}

load_line_calls :: () -> error: string {
    if line_calls.set_generate_debug_info return "";
    missing := libraries.find_calls(library, *line_calls, .["shaderc_compile_options_set_generate_debug_info"]);
    return ifx missing then does_not_fit(missing) else "";
}

does_not_fit :: (missing: string) -> error: string {
    return tprint("% is not a shaderc library that fits. It has no %.", libraries.path_beside_program(LIBRARY), missing);
}
