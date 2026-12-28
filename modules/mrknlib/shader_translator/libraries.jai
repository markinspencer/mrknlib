TRANSLATOR :: "spirv-cross-c-shared.dll";
NEEDS_TRANSLATOR :: "Own shaders on Direct3D 12 need spirv-cross-c-shared.dll beside the program.";
WINDOWS_COMPILER :: "d3dcompiler_47.dll";

Version :: struct { major, minor, patch: u32; }

TESTED_VERSION :: Version.{0, 70, 0};

unload :: () {
    if translator_library libraries.close(translator_library);
    if windows_library libraries.close(windows_library);
    translator_library, windows_library = null, null;
    translator, windows = .{}, .{};
}

#scope_module

load_libraries :: () -> error: string {
    if windows_library return "";
    error := load_translator();
    if !error error = load_windows_compiler();
    if error unload();
    return error;
}

write_hlsl :: (words: [] u32, vertex: bool) -> hlsl: string, error: string {
    context_of_translation: Context;
    if translator.context_create(*context_of_translation) != .SUCCESS return "", "The shader translator ran out of memory.";
    defer translator.context_destroy(context_of_translation);
    parsed: Parsed;
    compiler: Compiler;
    options: Options;
    text: *u8;
    result := translator.context_parse_spirv(context_of_translation, words.data, xx words.count, *parsed);
    if result == .SUCCESS result = translator.context_create_compiler(context_of_translation, .HLSL, parsed, .TAKE_OWNERSHIP, *compiler);
    if result == .SUCCESS result = translator.compiler_create_options(compiler, *options);
    if result == .SUCCESS result = set_options(options, vertex);
    if result == .SUCCESS result = translator.compiler_install_options(compiler, options);
    if result == .SUCCESS result = translator.compiler_compile(compiler, *text);
    if result != .SUCCESS return "", copy_temporary_string(to_string(translator.context_get_last_error_string(context_of_translation)));
    return copy_string(to_string(text)), "";
}

compile_hlsl :: (hlsl: string, profile: string) -> code: [] u8, messages: string {
    IEEE_STRICTNESS     :: 0x2000;
    OPTIMIZATION_LEVEL3 :: 0x8000;
    code, messages: *ID3DBlob;
    defer release(code);
    defer release(messages);
    result := windows.compile(hlsl.data, xx hlsl.count, null, null, null, temp_c_string("main"), temp_c_string(profile),
                              IEEE_STRICTNESS | OPTIMIZATION_LEVEL3, 0, *code, *messages);
    if result < 0 return .[], copy_temporary_string(String.trim_right(cast(string) bytes_of(messages), "\n\0"));
    return array_copy(bytes_of(code)), "";
}

#scope_file

set_options :: (options: Options, vertex: bool) -> Result {
    ALWAYS_ON :: Option.[.EMIT_LINE_DIRECTIVES, .HLSL_POINT_SIZE_COMPAT, .HLSL_POINT_COORD_COMPAT,
                         .HLSL_NONZERO_FIRST_VERTEX_AND_INSTANCE, .HLSL_FLATTEN_MATRIX_INPUTS, .START_VARIABLES_AT_ZERO];
    result := translator.options_set_uint(options, .HLSL_SHADER_MODEL, 51);
    if result == .SUCCESS result = translator.options_set_bool(options, .FLIP_VERTEX_Y, vertex);
    for ALWAYS_ON if result == .SUCCESS result = translator.options_set_bool(options, it, true);
    return result;
}

#import "Basic";
#import "d3d_common";
Win :: #import "Windows";
Wide :: #import "Windows_Utf8";
libraries :: #import "mrknlib/package_libraries";

Context :: *void;
Parsed :: *void;
Compiler :: *void;
Options :: *void;
Result :: enum s32 { SUCCESS; }
Backend :: enum s32 { HLSL :: 2; }
Capture :: enum s32 { TAKE_OWNERSHIP :: 1; }

COMMON :: 0x100_0000;
HLSL :: 0x400_0000;

Option :: enum s32 {
    FLIP_VERTEX_Y                          :: 4 | COMMON;
    HLSL_SHADER_MODEL                      :: 13 | HLSL;
    HLSL_POINT_SIZE_COMPAT                 :: 14 | HLSL;
    HLSL_POINT_COORD_COMPAT                :: 15 | HLSL;
    HLSL_NONZERO_FIRST_VERTEX_AND_INSTANCE :: 16 | HLSL;
    EMIT_LINE_DIRECTIVES                   :: 37 | COMMON;
    START_VARIABLES_AT_ZERO                :: 54 | COMMON;
    HLSL_FLATTEN_MATRIX_INPUTS             :: 71 | HLSL;
}

Version_Call :: struct {
    get_version: #type (major: *u32, minor: *u32, patch: *u32) #c_call;
}

Translator_Calls :: struct {
    context_create: #type (created: *Context) -> Result #c_call;
    context_destroy: #type (destroyed: Context) #c_call;
    context_get_last_error_string: #type (failed: Context) -> *u8 #c_call;
    context_parse_spirv: #type (owner: Context, words: *u32, count: u64, parsed: *Parsed) -> Result #c_call;
    context_create_compiler: #type (owner: Context, backend: Backend, parsed: Parsed, mode: Capture, compiler: *Compiler) -> Result #c_call;
    compiler_create_options: #type (compiler: Compiler, options: *Options) -> Result #c_call;
    compiler_install_options: #type (compiler: Compiler, options: Options) -> Result #c_call;
    compiler_compile: #type (compiler: Compiler, text: **u8) -> Result #c_call;
    options_set_bool: #type (options: Options, option: Option, value: bool) -> Result #c_call;
    options_set_uint: #type (options: Options, option: Option, value: u32) -> Result #c_call;
}

Windows_Calls :: struct {
    compile: #type (text: *void, bytes: u64, name: *u8, defines: *void, include: *void, entry_point: *u8, profile: *u8, flags: u32,
                    effect_flags: u32, code: **ID3DBlob, messages: **ID3DBlob) -> s32 #c_call;
}

translator_library, windows_library: libraries.Library;
translator: Translator_Calls;
windows: Windows_Calls;

load_translator :: () -> error: string {
    error: string;
    translator_library, error = libraries.open_beside_program(TRANSLATOR, NEEDS_TRANSLATOR);
    if error return error;
    path := libraries.path_beside_program(TRANSLATOR);
    version_call: Version_Call;
    missing := libraries.find_calls(translator_library, *version_call, .["spvc_get_version"]);
    if !missing {
        found: Version;
        version_call.get_version(*found.major, *found.minor, *found.patch);
        if memcmp(*found, *TESTED_VERSION, size_of(Version)) {
            return tprint("% has version %. Only version % is tested. Take the file from Vulkan SDK 1.4.370.0.", path,
                          text_of(found), text_of(TESTED_VERSION));
        }
        missing = libraries.find_calls(translator_library, *translator, .[
            "spvc_context_create", "spvc_context_destroy", "spvc_context_get_last_error_string", "spvc_context_parse_spirv",
            "spvc_context_create_compiler", "spvc_compiler_create_compiler_options", "spvc_compiler_install_compiler_options",
            "spvc_compiler_compile", "spvc_compiler_options_set_bool", "spvc_compiler_options_set_uint"
        ]);
    }
    if missing return tprint("% is not a SPIRV-Cross library that fits. It has no %.", path, missing);
    return "";
}

load_windows_compiler :: () -> error: string {
    path: [Win.MAX_PATH] u16;
    count := Win.GetSystemDirectoryW(xx path.data, path.count);
    directory := Wide.wide_to_utf8(path.data, xx count,, temp);
    file := tprint("%\\%", directory, WINDOWS_COMPILER);
    error: string;
    windows_library, error = libraries.open(file);
    if error return tprint("Own shaders on Direct3D 12 need %, which is part of Windows. Windows says: %", file, error);
    missing := libraries.find_calls(windows_library, *windows, .["D3DCompile"]);
    return ifx missing then tprint("% has no %.", file, missing) else "";
}

text_of :: (version: Version) -> string {
    return tprint("%.%.%", version.major, version.minor, version.patch);
}

bytes_of :: (blob: *ID3DBlob) -> [] u8 {
    if !blob return .[];
    return .{xx ID3D10Blob_GetBufferSize(blob), xx ID3D10Blob_GetBufferPointer(blob)};
}

release :: (blob: *ID3DBlob) {
    if blob IUnknown_Release(blob);
}
