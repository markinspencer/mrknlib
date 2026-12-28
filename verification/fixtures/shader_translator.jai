#import "Basic"()(MEMORY_DEBUGGER = true);
#import "File";
#import "File_Utilities";
#import "Math";
#import "String";
programs :: #import "mrknlib/shader_programs";
translator :: #import "mrknlib/shader_translator";
paths :: #import "mrknlib/package_paths";
Win :: #import "Windows";
#load "shader_device.jai";
#load "shader_translator_cases.jai";
#load "shader_reflection.jai";

IDENTITY :: float32.[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
WHOLE_PICTURE :: #run rectangle(-1, 1, -1, 1);
REFUSED_FRAGMENT :: "The fragment stage does not compile for Direct3D 12. ";

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

try_to_translate :: (vertex: string, fragment: string) -> Translated, error: string {
    names :: string.["test.vs", "test.fs"];
    program, error := programs.build(.[.{vertex, names[0]}, .{fragment, names[1]}], .HLSL);
    require(!error, "%", error);
    code:, error = translator.translate(.[.{program.modules[0], names[0]}, .{program.modules[1], names[1]}]);
    return .{program, code}, error;
}

translated :: (vertex: string, fragment: string) -> Translated {
    result, error := try_to_translate(vertex, fragment);
    require(!error, "%", error);
    check_layout(result);
    if programs.find_location(result.program, "mvp") >= 0 set(result.program, "mvp", IDENTITY);
    return result;
}

refusal_of :: (fragment: string) -> string {
    result, error := try_to_translate(programs.DEFAULT_VERTEX_STAGE, fragment);
    require(xx error, "Direct3D 12 took a shader that it cannot run");
    require(!result.code.stages[0].count && !result.code.stages[1].count, "a refused shader left code behind");
    release(*result);
    return error;
}

release :: (using result: *Translated) {
    translator.release(*code);
    programs.free_program(program);
}

set :: (program: *programs.Program, name: string, value: [] $T) {
    uniform, element := programs.find_uniform(program, programs.find_location(program, name));
    require(uniform != null, "the shader has no value '%'", name);
    programs.write(program, program.values.data, uniform, element, 1, value.data);
}

set_bytes :: (program: *programs.Program, name: string, bytes: ..u8) {
    parts: [..] float32;
    parts.allocator = temp;
    for bytes array_add(*parts, it / 255.0);
    set(program, name, parts);
}

rectangle :: (left: float, right: float, bottom: float, top: float) -> [6] Corner {
    corner :: (x: float, y: float) -> Corner #expand {
        return .{position = .{ifx x == 0 then left else right, ifx y == 0 then bottom else top, 0}, texcoord = .{x, y}};
    }
    return .[corner(0, 0), corner(1, 0), corner(1, 1), corner(0, 0), corner(1, 1), corner(0, 1)];
}

expect :: (picture: Picture, name: string, row: s64, column: s64, color: [3] u8, tolerance := 0) {
    for color {
        difference := cast(s64) picture[row][column][it_index] - it;
        require(abs(difference) <= tolerance, "%: row %, column % is % instead of %", name, row, column, picture[row][column], color);
    }
}

check_names :: () {
    names := translated(programs.DEFAULT_VERTEX_STAGE, NAMES);
    defer release(*names);
    set_bytes(names.program, "saturate", 200, 100, 50);
    set_bytes(names.program, "frac", 30);
    set_bytes(names.program, "matrix.constant", 10);
    set_bytes(names.program, "matrix.linear", 20);
    set_bytes(names.program, "matrix.quadratic", 40);
    set_bytes(names.program, "matrix.point", 50, 60, 80);
    set_bytes(names.program, "matrix.line", 70);
    picture := draw(names, WHOLE_PICTURE);
    expect(picture, "names", 8, 0, .[100, 50, 25]);
    expect(picture, "names", 8, 1, .[10, 20, 40]);
    expect(picture, "names", 8, 2, .[50, 60, 80]);
    expect(picture, "names", 8, 3, .[70, 40, 30]);
    print("Names that HLSL knows\n");
}

check_nested_values :: () {
    nested := translated(programs.DEFAULT_VERTEX_STAGE, NESTED);
    defer release(*nested);
    set_bytes(nested.program, "first", 1);
    set_bytes(nested.program, "last", 2, 3);
    set_bytes(nested.program, "rooms[0].area", 4, 5);
    set_bytes(nested.program, "rooms[0].height", 6);
    set_bytes(nested.program, "rooms[1].lamps[0].color", 7, 8, 9);
    set_bytes(nested.program, "rooms[1].lamps[1].color", 10, 11, 12);
    set_bytes(nested.program, "rooms[0].lamps[1].size", 13, 14);
    set_bytes(nested.program, "rooms[0].lamps[1].power[1]", 15);
    set(nested.program, "rooms[1].steps", s32.[16, 17, 18]);
    set_bytes(nested.program, "rooms[1].lamps[1].turn", 19, 20, 21, 22, 23, 24, 25, 26, 27);
    set(nested.program, "rooms[1].lamps[1].on", s32.[1]);
    set_bytes(nested.program, "rooms[1].height", 28);
    picture := draw(nested, WHOLE_PICTURE);
    shown := ([3] u8).[.[1, 2, 3], .[4, 5, 6], .[7, 8, 9], .[10, 11, 12], .[13, 14, 15], .[16, 17, 18], .[19, 20, 21], .[25, 26, 27], .[0, 255, 28],
                         .[51, 102, 153], .[204, 0, 255]];
    for shown expect(picture, "nested values", 8, it_index, it);
    print("Nested values\n");
}

check_stages_that_differ :: () {
    differing := translated(WRITES_MUCH, READS_LITTLE);
    defer release(*differing);
    picture := draw(differing, WHOLE_PICTURE);
    for column: 0..SIDE - 1 expect(picture, "stages that differ", 8, column, .[xx ((column + 0.5) / SIDE * 255), 255, 102], 1);
    print("Stages that differ\n");
}

check_numbers :: () {
    numbered := translated(NUMBERED, SHOWS_NUMBERS);
    defer release(*numbered);
    require(numbered.code.reads_draw_start, "the shader reads gl_VertexID, but the renderer does not hear of it");
    corners: [9] Corner;
    for rectangle(-1, 0, -1, 1) corners[3 + it_index] = it;
    picture := draw(numbered, corners, .{first_vertex = 3, first_instance = 5}, copies = 2);
    BELOW_THE_DIAGONAL :: 15;
    ABOVE_THE_DIAGONAL :: 0;
    expect(picture, "numbers", BELOW_THE_DIAGONAL, 6, .[3, 5, 0]);
    expect(picture, "numbers", ABOVE_THE_DIAGONAL, 1, .[6, 5, 0]);
    expect(picture, "numbers", BELOW_THE_DIAGONAL, 14, .[3, 6, 0]);
    expect(picture, "numbers", ABOVE_THE_DIAGONAL, 9, .[6, 6, 0]);
    print("Numbers of vertices and copies\n");
}

check_directions :: () {
    coordinates := translated(programs.DEFAULT_VERTEX_STAGE, COORDINATES);
    defer release(*coordinates);
    require(!coordinates.code.reads_draw_start, "the shader reads no numbers");
    set(coordinates.program, programs.OUTPUT_AREA, float32.[1, 1, SIDE, 0]);
    picture := draw(coordinates, rectangle(-1, 0, 0, 1));
    expect(picture, "directions", 0, 0, .[5, 155, 255]);
    expect(picture, "directions", 7, 7, .[75, 85, 255]);
    expect(picture, "directions", 8, 0, .[0, 0, 0]);
    expect(picture, "directions", 0, 8, .[0, 0, 0]);
    print("Directions\n");
}

check_not_a_number :: () {
    asked := translated(programs.DEFAULT_VERTEX_STAGE, NOT_A_NUMBER);
    defer release(*asked);
    picture := draw(asked, WHOLE_PICTURE);
    for 0..6 expect(picture, "not a number", 8, it, .[255, 255, 255]);
    expect(picture, "not a number", 8, 7, .[0, 0, 0]);
    print("NaN and infinity\n");
}

check_partly_set_variables :: () {
    partly := translated(programs.DEFAULT_VERTEX_STAGE, PARTLY_SET);
    defer release(*partly);
    set(partly.program, "place", s32.[2]);
    expect(draw(partly, WHOLE_PICTURE), "partly set variables", 8, 8, .[204, 102, 0]);
    print("Partly set variables\n");
}

check_refusals :: () {
    looking_up :: (call: string) -> string { return replace(UNEVEN_LOOP, "LOOK_UP", call); }
    LINE_OF_THE_CALL :: 7;
    PLAIN :: string.["texture(texture0, place)", "dFdx(place)"];
    for PLAIN {
        error := refusal_of(looking_up(it));
        expected := tprint("%test.fs:%: Direct3D 12 cannot run texture() or dFdx() in a loop that takes a different number of steps for each pixel. Use textureLod() or textureGrad() there.",
                           REFUSED_FRAGMENT, LINE_OF_THE_CALL);
        require(error == expected, "the error is '%'", error);
    }
    WAYS_OUT :: string.["textureLod(texture0, place, 0.0)", "textureGrad(texture0, place, vec2(0.0), vec2(0.0))"];
    for WAYS_OUT {
        result := translated(programs.DEFAULT_VERTEX_STAGE, looking_up(it));
        release(*result);
    }
    writing :: (line: string) -> string { return replace(WRITES_A_PART, "WRITING", line); }
    error := refusal_of(writing("color[part] = 1.0;"));
    require(error == #run tprint("%test.fs:7: Direct3D 12 cannot write to a part of a vector or matrix whose index is only known while drawing. Write the whole value or use a list.", REFUSED_FRAGMENT),
            "the error is '%'", error);
    in_a_loop := translated(programs.DEFAULT_VERTEX_STAGE, writing("for (int i = 0; i < 4; i++) color[i] = 1.0 - color[i];"));
    release(*in_a_loop);
    error = refusal_of(NO_RETURN);
    require(begins_with(error, #run tprint("%test.fs:", REFUSED_FRAGMENT)) && contains(error, "'half_of'"), "the error is '%'", error);
    print("Refused shaders\n");
}

check_damaged_words :: () {
    whole := translated(programs.DEFAULT_VERTEX_STAGE, programs.DEFAULT_FRAGMENT_STAGE);
    defer release(*whole);
    words := whole.program.modules[0];
    for ([] u32).[.[], .[1, 2, 3], array_view(words, 0, words.count / 2)] {
        code, error := translator.translate(.[.{it, "damaged.vs"}, .{whole.program.modules[1], "whole.fs"}]);
        require(begins_with(error, "The vertex stage does not compile for Direct3D 12. damaged.vs: "), "% damaged words gave '%'", it.count, error);
        require(!code.stages[0].count && !code.stages[1].count, "damaged words gave code");
    }
    print("Damaged SPIR-V\n");
}

check_libraries :: () {
    folder := paths.executable_directory();
    library := tprint("%%", folder, translator.TRANSLATOR);
    aside := tprint("%%", folder, "aside.dll");
    stages := programs.Stage_Text.[.{programs.DEFAULT_VERTEX_STAGE, "test.vs"}, .{programs.DEFAULT_FRAGMENT_STAGE, "test.fs"}];
    program, _ := programs.build(stages, .HLSL);
    defer programs.free_program(program);
    error_now :: () -> string #expand {
        code, error := translator.translate(.[.{program.modules[0], "test.vs"}, .{program.modules[1], "test.fs"}]);
        translator.release(*code);
        return error;
    }
    require(!error_now(), "the translator does not start");
    translator.unload();
    require(!Win.GetModuleHandleA(translator.TRANSLATOR), "the translator is still loaded");
    require(file_move(library, aside), "% cannot be moved", library);
    without_library := error_now();
    copy_file(tprint("%%", folder, "SDL3.dll"), library);
    with_another_library := error_now();
    copy_file(tprint("%%", folder, "old_shader_translator.dll"), library);
    with_an_old_library := error_now();
    translator.unload();
    file_delete(library);
    require(file_move(aside, library), "% cannot be moved back", library);
    require(begins_with(without_library, translator.NEEDS_TRANSLATOR) && contains(without_library, folder),
            "without the library the error is '%'", without_library);
    require(contains(with_another_library, "is not a SPIRV-Cross library that fits"), "with another library the error is '%'", with_another_library);
    require(contains(with_an_old_library, "has version 0.30.0. Only version 0.70.0 is tested."), "with an old library the error is '%'", with_an_old_library);
    error := error_now();
    require(!error, "with the library back in place the error is '%'", error);
    print("Libraries\n");
}

check_memory :: () {
    for 0..1 {
        allocations_before_this_call_will_not_be_considered_leaks();
        auto_release_temp();
        whole := translated(NUMBERED, SHOWS_NUMBERS);
        release(*whole);
        refusal_of(NO_RETURN);
        translator.unload();
    }
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries require(false, "% arrays with % bytes were never released", it.count, it.bytes);
    print("Memory\n");
}

Text :: struct { name, text: string; }

texts_in :: (file: string) -> [] Text {
    texts: [..] Text;
    content, ok := read_entire_file(file);
    require(ok, "cannot read %", file);
    if !ends_with(file, ".jai") {
        array_add(*texts, .{file, content});
        return texts;
    }
    content = replace(content, "\r\n", "\n");
    blocks := split(content, "#string GLSL\n");
    for 1..blocks.count - 1 array_add(*texts, .{tprint("% block %", file, it), slice(blocks[it], 0, find_index_from_left(blocks[it], "\nGLSL") + 1)});
    strings := split(content, "\"#version");
    for 1..strings.count - 1 {
        text := slice(strings[it], 0, find_index_from_left(strings[it], "\""));
        array_add(*texts, .{tprint("% string %", file, it), tprint("#version%", replace(text, "\\n", "\n"))});
    }
    return texts;
}

translate_what_vulkan_takes :: (vertex: Text, fragment: Text) -> bool {
    auto_release_temp();
    stages := programs.Stage_Text.[.{vertex.text, vertex.name}, .{fragment.text, fragment.name}];
    for_vulkan, refused := programs.build(stages);
    if refused return false;
    program, error := programs.build(stages, .HLSL);
    require(!error, "% with %: %", vertex.name, fragment.name, error);
    require(same_names(program, for_vulkan), "% with % has other names on Vulkan", vertex.name, fragment.name);
    programs.free_program(for_vulkan);
    code:, error = translator.translate(.[.{program.modules[0], vertex.name}, .{program.modules[1], fragment.name}]);
    require(!error, "% with %: %", vertex.name, fragment.name, error);
    result := Translated.{program, code};
    check_layout(result);
    try_pipeline(result);
    release(*result);
    return true;
}

same_names :: (a: *programs.Program, b: *programs.Program) -> bool {
    if a.uniforms.count != b.uniforms.count || a.samplers.count != b.samplers.count || a.inputs.count != b.inputs.count return false;
    for a.uniforms {
        other := b.uniforms[it_index];
        if it.name != other.name || it.count != other.count || memcmp(*it.type, *other.type, size_of(programs.Value_Type)) return false;
    }
    for a.samplers if it.name != b.samplers[it_index].name || it.live != b.samplers[it_index].live return false;
    for a.inputs if it.name != b.inputs[it_index].name || it.live != b.inputs[it_index].live return false;
    return true;
}

DEFAULTS :: Text.[.{"the default vertex stage", programs.DEFAULT_VERTEX_STAGE}, .{"the default fragment stage", programs.DEFAULT_FRAGMENT_STAGE}];

translate_group :: (texts: [] Text) -> count: s64 {
    vertices, fragments: [..] Text;
    array_add(*vertices, DEFAULTS[0]);
    array_add(*fragments, DEFAULTS[1]);
    for texts array_add(ifx contains(it.text, "gl_Position") then *vertices else *fragments, it);
    count := 0;
    for vertex: vertices for fragment: fragments if translate_what_vulkan_takes(vertex, fragment) count += 1;
    return count;
}

check_repository :: () {
    count := 0;
    for folder: string.["examples", "verification/fixtures", "assets/shaders"] {
        for file: file_list(folder) {
            if path_filename(file) == "shader_translator_cases.jai" continue;
            if ends_with(file, ".jai") count += translate_group(texts_in(file));
        }
        count += translate_files(folder);
    }
    require(count >= 100, "only % programs of the repository were translated", count);
    print("% programs of the repository\n", count);
}

translate_files :: (folder: string) -> count: s64 {
    count := 0;
    for file: file_list(folder) if ends_with(file, ".fs") || ends_with(file, ".vs") {
        texts: [..] Text;
        array_add(*texts, ..texts_in(file));
        vertex := tprint("%.vs", slice(file, 0, file.count - 3));
        if vertex != file && file_exists(vertex) array_add(*texts, ..texts_in(vertex));
        count += translate_group(texts);
    }
    return count;
}

main :: () {
    args := get_command_line_arguments();
    devices :: string.["hardware", "software"];
    require(args.count >= 2 && array_find(devices, args[1]), "expected hardware or software and an optional folder with GLSL files");
    folder := ifx args.count > 2 then args[2] else "";
    open_device(args[1] == "software");
    check_names();
    check_nested_values();
    check_stages_that_differ();
    check_numbers();
    check_directions();
    check_not_a_number();
    check_partly_set_variables();
    check_refusals();
    check_damaged_words();
    check_libraries();
    check_memory();
    check_repository();
    if folder {
        count := translate_files(folder);
        require(count > 0, "there are no GLSL programs in %", folder);
        print("% programs in %\n", count, folder);
    }
    print("% offsets, % registers and % inputs compared with the compiled shaders\n", compared.offsets, compared.registers, compared.inputs);
    print("PASS shader translator\n");
}
