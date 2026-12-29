#load "source.jai";
#load "spirv.jai";
#load "live_names.jai";
#load "hlsl.jai";

MAX_TEXTURES :: 16;
BLOCK_ALIGNMENT :: 256;
STAGES :: 2;
INPUT_NAMES :: string.["vertexPosition", "vertexTexCoord", "vertexNormal", "vertexColor", "vertexTangent", "vertexTexCoord2",
                       "vertexBoneIndices", "vertexBoneWeights", "instanceTransform", "instanceTint"];

Base :: enum u8 { FLOAT; INT; UINT; BOOL; }

Value_Type :: struct {
    base: Base;
    rows: u8 = 1;
    columns: u8 = 1;
}

Uniform :: struct {
    name: string;
    location: s32;
    count: s32 = 1;
    type: Value_Type;
    stride, column_stride: s32;
    offsets: [STAGES] s64 = .[-1, -1];
    declared, started: bool;
}

Sampler :: struct {
    name: string;
    location: s32;
    texture_id: u64;
    live, cube: bool;
}

Input :: struct {
    name: string;
    location: s32;
    place: s64;
    live: bool;
}

Program :: struct {
    id: u64;
    version: u64;
    output_area: s32;
    uniforms: [..] Uniform;
    samplers: [..] Sampler;
    inputs: [..] Input;
    values: [] u8;
    block_starts: [STAGES] s64;
    block_bytes: [STAGES] s64;
    reads_textures: [STAGES] bool;
    moves_vertices: bool;
    lost_start_values: [STAGES] bool;
    modules: [STAGES] [] u32;
}

Stage_Text :: struct { text, name: string; }

Target :: enum { VULKAN; HLSL; }

build :: (stages: [STAGES] Stage_Text, target := Target.VULKAN) -> *Program, error: string {
    program := New(Program);
    program.moves_vertices = stages[0].text != DEFAULT_VERTEX_STAGE;
    modules: [STAGES] Module;
    defer for * modules release_module(it);
    needs_declarations, has_start_values: [STAGES] bool;
    error: string;
    for stages if !error {
        compiled:, error = compile_stage(it, cast(compiler.Stage) it_index, keeps_lines = target == .HLSL);
        if error break;
        has_start_values[it_index] = compiled.ignored_start_values;
        modules[it_index] = read_module(compiled.words);
        if target == .HLSL pack_values(*modules[it_index]);
    }
    if !error error = join(*modules[0], *modules[1], target);
    if !error error = place_outputs(*modules[1]);
    if !error error = compare_uniforms(*modules[0], *modules[1]);
    for * modules if !error error = add_resources(program, it, it_index);
    if !error error = lay_out(program, *modules[0]);
    for * needs_declarations it.* = has_start_values[it_index] || has_unsigned(program, it_index);
    for stages if !error && needs_declarations[it_index] {
        compiled, readable := compile_declarations(it, cast(compiler.Stage) it_index);
        if readable error = read_declarations(program, compiled.words, it_index);
        else program.lost_start_values[it_index] = has_start_values[it_index];
    }
    for * program.uniforms if it.type.base == .UINT && !it.declared it.type.base = .BOOL;
    if error {
        free_program(program);
        return null, error;
    }
    for * modules {
        remove_unused(it);
        if target == .HLSL {
            program.modules[it_index] = prepared_for_translator(it.words);
            continue;
        }
        program.modules[it_index] = it.words;
        it.words = .[];
    }
    program.output_area = find_location(program, OUTPUT_AREA);
    return program, "";
}

keep :: (program: *Program, id: u64) {
    program.id = id;
    if !programs.allocator.proc programs.allocator = context.default_allocator;
    table_set(*programs, id, program);
}

find :: (id: u64) -> *Program {
    if last && last.id == id return last;
    _, last = table_find(*programs, id);
    return last;
}

release :: (id: u64) {
    program := find(id);
    if !program return;
    table_remove(*programs, id);
    last = null;
    free_program(program);
}

release_all :: () {
    for programs free_program(it);
    deinit(*programs);
    programs = .{};
    last = null;
}

free_program :: (program: *Program) {
    for program.uniforms free(it.name);
    for program.samplers free(it.name);
    for program.inputs free(it.name);
    array_free(program.uniforms);
    array_free(program.samplers);
    array_free(program.inputs);
    array_free(program.values);
    free_modules(program);
    free(program);
}

free_modules :: (program: *Program) {
    for * program.modules {
        array_free(it.*);
        it.* = .[];
    }
}

find_location :: (program: *Program, name: string) -> s32 {
    for program.samplers if it.live && it.name == name return it.location;
    base, index := without_index(name);
    for program.uniforms {
        if it.name == name return it.location;
        if index >= 0 && index < it.count && it.stride && it.name == base return it.location + cast(s32) index;
    }
    return NO_LOCATION;
}

find_input :: (program: *Program, name: string) -> *Input {
    for * program.inputs if it.name == name return it;
    return null;
}

find_uniform :: (program: *Program, location: s64) -> *Uniform, element: s64 {
    for * program.uniforms if location >= it.location && location < cast(s64) it.location + it.count return it, location - it.location;
    return null, 0;
}

find_sampler :: (program: *Program, location: s64) -> *Sampler {
    for * program.samplers if it.location == location return it;
    return null;
}

write :: (program: *Program, values: *u8, uniform: *Uniform, first: s64, count: s64, data: *void) -> changed: bool {
    changed := false;
    column_bytes := cast(s64) uniform.type.rows * size_of(u32);
    for start, stage: uniform.offsets if start >= 0 {
        source := cast(*u8) data;
        for element: first..first + count - 1 for column: 0..cast(s64) uniform.type.columns - 1 {
            target := values + program.block_starts[stage] + start + element * uniform.stride + column * uniform.column_stride;
            if memcmp(target, source, column_bytes) {
                memcpy(target, source, column_bytes);
                changed = true;
            }
            source += column_bytes;
        }
    }
    return changed;
}

NO_LOCATION :: cast(s32) -1;

#scope_file

#import "Basic";
#import "Hash_Table";
String :: #import "String";
compiler :: #import "mrknlib/shader_compiler";

programs: Table(u64, *Program);
last: *Program;
last_location: s32 = -1;

take_locations :: (count: s32) -> first: s32 {
    first := last_location + 1;
    last_location += count;
    return first;
}

without_index :: (name: string) -> base: string, index: s64 {
    if !name || name[name.count - 1] != #char "]" return name, -1;
    open := String.find_index_from_right(name, #char "[");
    if open < 0 return name, -1;
    digits := String.slice(name, open + 1, name.count - open - 2);
    index, is_number, rest := string_to_int(digits);
    if !is_number || rest || index < 0 return name, -1;
    return String.slice(name, 0, open), index;
}

join :: (vertex: *Module, fragment: *Module, target: Target) -> error: string {
    outputs := variables_in(vertex, .OUTPUT);
    next: u32;
    places := NewArray(outputs.count, u32,, allocator = temp);
    for outputs {
        places[it_index] = next;
        vertex.words[vertex.ids[it].location] = next;
        next += locations_of(vertex, pointed_type(vertex, it), target);
    }
    for input: variables_in(fragment, .INPUT) {
        id := *fragment.ids[input];
        written := -1;
        for outputs if vertex.ids[it].name == id.name written = it_index;
        if written < 0 {
            if id.used return tprint("The fragment stage reads '%', but the vertex stage has no such output.", id.name);
            array_add(*fragment.unused, input);
            continue;
        }
        output := outputs[written];
        if !same_type(vertex, pointed_type(vertex, output), fragment, pointed_type(fragment, input)) {
            return tprint("'%' has one type in the vertex stage and another one in the fragment stage.", id.name);
        }
        fragment.words[id.location] = places[written];
    }
    find_live(fragment, .[]);
    find_live(vertex, ignored_outputs(vertex, fragment));
    return "";
}

ignored_outputs :: (vertex: *Module, fragment: *Module) -> [] u32 {
    ignored: [..] u32;
    ignored.allocator = temp;
    inputs := variables_in(fragment, .INPUT);
    for output: variables_in(vertex, .OUTPUT) {
        for inputs if fragment.ids[it].live && fragment.ids[it].name == vertex.ids[output].name continue output;
        array_add(*ignored, output);
    }
    return ignored;
}

compare_uniforms :: (vertex: *Module, fragment: *Module) -> error: string {
    others := live_uniforms(fragment);
    for uniform: live_uniforms(vertex) for others {
        if it.name == uniform.name && !same_type(vertex, uniform.type, fragment, it.type) return different_types(it.name);
    }
    return "";
}

different_types :: (name: string) -> string {
    return tprint("The uniform '%' has different types in the two stages.", name);
}

Named_Type :: struct {
    name: string;
    type: u32;
}

live_uniforms :: (module: *Module) -> [] Named_Type {
    found: [..] Named_Type;
    found.allocator = temp;
    for variables_in(module, .UNIFORM_CONSTANT) if module.ids[it].live array_add(*found, .{module.ids[it].name, pointed_type(module, it)});
    for variables_in(module, .UNIFORM) {
        structure := pointed_type(module, it);
        paths := paths_into(module, it);
        for 1..operand_count(module, structure) - 1 {
            if through(paths, 0, it - 1).count array_add(*found, .{find_member(module, structure, xx (it - 1)).name, operand(module, structure, it)});
        }
    }
    return found;
}

place_outputs :: (fragment: *Module) -> error: string {
    written: [..] u32;
    written.allocator = temp;
    for variables_in(fragment, .OUTPUT) array_add(ifx fragment.ids[it].used then *written else *fragment.unused, it);
    first: *Id;
    for written {
        id := *fragment.ids[it];
        place := fragment.words[id.location];
        for other: written if other != it && fragment.words[fragment.ids[other].location] == place {
            return tprint("The outputs '%' and '%' of the fragment stage have the same place. Write layout(location = 0) before the color and other numbers before the rest.",
                          id.name, fragment.ids[other].name);
        }
        if !first || place < fragment.words[first.location] first = id;
    }
    if first fragment.words[first.location] = 0;
    return "";
}

locations_of :: (module: *Module, type: u32, target: Target) -> u32 {
    if operation_of(module, type) == {
        case .TYPE_MATRIX;
            columns, rows := operand(module, type, 2), operand(module, operand(module, type, 1), 2);
            return ifx target == .HLSL then rows else columns;
        case .TYPE_ARRAY;  return locations_of(module, operand(module, type, 1), target) * constant_value(module, operand(module, type, 2));
        case .TYPE_STRUCT;
            count: u32;
            for 1..operand_count(module, type) - 1 count += locations_of(module, operand(module, type, it), target);
            return count;
    }
    return 1;
}

same_type :: (a: *Module, type_a: u32, b: *Module, type_b: u32) -> bool {
    operation := operation_of(a, type_a);
    if operation != operation_of(b, type_b) || operand_count(a, type_a) != operand_count(b, type_b) return false;
    if operation == {
        case .TYPE_VECTOR; #through;
        case .TYPE_MATRIX;
            return operand(a, type_a, 2) == operand(b, type_b, 2) && same_type(a, operand(a, type_a, 1), b, operand(b, type_b, 1));
        case .TYPE_ARRAY;
            return constant_value(a, operand(a, type_a, 2)) == constant_value(b, operand(b, type_b, 2)) &&
                same_type(a, operand(a, type_a, 1), b, operand(b, type_b, 1));
        case .TYPE_STRUCT;
            for 1..operand_count(a, type_a) - 1 {
                if find_member(a, type_a, xx (it - 1)).name != find_member(b, type_b, xx (it - 1)).name return false;
                if !same_type(a, operand(a, type_a, it), b, operand(b, type_b, it)) return false;
            }
            return true;
        case .TYPE_SAMPLED_IMAGE;
            return same_type(a, operand(a, type_a, 1), b, operand(b, type_b, 1));
        case .TYPE_IMAGE;
            for 2..operand_count(a, type_a) - 1 if operand(a, type_a, it) != operand(b, type_b, it) return false;
            return same_type(a, operand(a, type_a, 1), b, operand(b, type_b, 1));
    }
    for 1..operand_count(a, type_a) - 1 if operand(a, type_a, it) != operand(b, type_b, it) return false;
    return true;
}

add_resources :: (program: *Program, module: *Module, stage: s64) -> error: string {
    for variables_in(module, .UNIFORM_CONSTANT) {
        id := *module.ids[it];
        if !id.used {
            array_add(*module.unused, it);
            continue;
        }
        dimensions, single := dimensions_of_sampler(module, pointed_type(module, it));
        cube := dimensions == CUBE;
        if !single || (!cube && dimensions != PLANE) {
            return tprint("'%' is neither a sampler2D nor a samplerCube. Other kinds of textures and lists of textures are not supported yet.", id.name);
        }
        binding := -1;
        for program.samplers if it.name == id.name binding = it_index;
        if binding >= 0 && program.samplers[binding].cube != cube return different_types(id.name);
        if binding < 0 {
            if program.samplers.count == MAX_TEXTURES return #run tprint("A shader can read at most % textures.", MAX_TEXTURES);
            binding = program.samplers.count;
            array_add(*program.samplers, .{name = copy_string(id.name), location = take_locations(1), cube = cube});
        }
        if id.live program.samplers[binding].live = true;
        module.words[id.set] = TEXTURE_SET;
        module.words[id.binding] = xx binding;
        program.reads_textures[stage] = true;
    }
    for variables_in(module, .UNIFORM) {
        structure := pointed_type(module, it);
        if module.ids[structure].name != VALUE_BLOCK {
            return tprint("The block '%' is not supported. Write its values as single uniforms.", module.ids[structure].name);
        }
        module.words[module.ids[it].set] = VALUE_SET;
        module.words[module.ids[it].binding] = xx stage;
        paths := paths_into(module, it);
        for 1..operand_count(module, structure) - 1 {
            member := find_member(module, structure, xx (it - 1));
            type := operand(module, structure, it);
            end := member.offset + bytes_of(module, type, member.matrix_stride);
            program.block_bytes[stage] = max(program.block_bytes[stage], end);
            add_uniform(program, module, stage, member.name, type, member.offset, member.matrix_stride, through(paths, 0, it - 1), 1);
        }
    }
    return "";
}

TEXTURE_SET :: 1;
VALUE_SET :: 0;

PLANE :: 1;
CUBE :: 3;

dimensions_of_sampler :: (module: *Module, type: u32) -> dimensions: u32, single: bool {
    if operation_of(module, type) != .TYPE_SAMPLED_IMAGE return 0, false;
    image := operand(module, type, 1);
    if operation_of(module, operand(module, image, 1)) != .TYPE_FLOAT return 0, false;
    compares, layered, multisampled := operand(module, image, 3), operand(module, image, 4), operand(module, image, 5);
    return operand(module, image, 2), !compares && !layered && !multisampled;
}

bytes_of :: (module: *Module, type: u32, matrix_stride: s64) -> s64 {
    if operation_of(module, type) == {
        case .TYPE_VECTOR; return cast(s64) operand(module, type, 2) * size_of(u32);
        case .TYPE_MATRIX; return cast(s64) operand(module, type, 2) * matrix_stride;
        case .TYPE_ARRAY;  return cast(s64) constant_value(module, operand(module, type, 2)) * module.ids[type].stride;
        case .TYPE_STRUCT;
            end: s64;
            for 1..operand_count(module, type) - 1 {
                member := find_member(module, type, xx (it - 1));
                end = max(end, member.offset + bytes_of(module, operand(module, type, it), member.matrix_stride));
            }
            return end;
    }
    return size_of(u32);
}

add_uniform :: (program: *Program, module: *Module, stage: s64, name: string, type: u32, offset: s64, matrix_stride: s64,
                paths: [] [] s64, depth: s64) {
    if !paths.count return;
    operation := operation_of(module, type);
    if operation == .TYPE_STRUCT {
        for 1..operand_count(module, type) - 1 {
            member := find_member(module, type, xx (it - 1));
            add_uniform(program, module, stage, tprint("%.%", name, member.name), operand(module, type, it),
                        offset + member.offset, member.matrix_stride, through(paths, depth, it - 1), depth + 1);
        }
        return;
    }
    uniform := Uniform.{name = name};
    value := type;
    if operation == .TYPE_ARRAY {
        value = operand(module, type, 1);
        length := constant_value(module, operand(module, type, 2));
        stride := module.ids[type].stride;
        inner := operation_of(module, value);
        if inner == .TYPE_STRUCT || inner == .TYPE_ARRAY {
            for 0..cast(s64) length - 1 {
                add_uniform(program, module, stage, tprint("%[%]", name, it), value, offset + it * stride, matrix_stride,
                            through(paths, depth, it), depth + 1);
            }
            return;
        }
        uniform.count, uniform.stride = xx length, xx stride;
    }
    uniform.type = value_type(module, value);
    uniform.column_stride = xx matrix_stride;
    for * program.uniforms if it.name == name {
        it.offsets[stage] = offset;
        return;
    }
    uniform.name = copy_string(name);
    uniform.location = take_locations(uniform.count);
    uniform.offsets[stage] = offset;
    array_add(*program.uniforms, uniform);
}

has_unsigned :: (program: *Program, stage: s64) -> bool {
    for program.uniforms if it.type.base == .UINT && it.offsets[stage] >= 0 return true;
    return false;
}

value_type :: (module: *Module, type: u32) -> Value_Type {
    if operation_of(module, type) == {
        case .TYPE_INT;    return .{base = ifx operand(module, type, 2) then Base.INT else .UINT};
        case .TYPE_VECTOR;
            vector := value_type(module, operand(module, type, 1));
            vector.rows = xx operand(module, type, 2);
            return vector;
        case .TYPE_MATRIX;
            matrix := value_type(module, operand(module, type, 1));
            matrix.columns = xx operand(module, type, 2);
            return matrix;
    }
    return .{};
}

lay_out :: (program: *Program, vertex: *Module) -> error: string {
    MOST_BLOCK_BYTES :: 16384;
    for * bytes: program.block_bytes {
        if bytes.* > MOST_BLOCK_BYTES return #run tprint("The uniforms of one stage can have at most % bytes.", MOST_BLOCK_BYTES);
        bytes.* = align(max(bytes.*, 1), BLOCK_ALIGNMENT);
    }
    program.block_starts[1] = program.block_bytes[0];
    program.values = NewArray(program.block_bytes[0] + program.block_bytes[1], u8);
    for variables_in(vertex, .INPUT) {
        id := *vertex.ids[it];
        if !id.used {
            array_add(*vertex.unused, it);
            continue;
        }
        if !array_find(INPUT_NAMES, id.name) return tprint("The vertex stage reads '%'. No drawing call fills it.", id.name);
        type := value_type(vertex, pointed_type(vertex, it));
        if type.base != .FLOAT return tprint("The vertex stage has to read '%' as float or vec.", id.name);
        if (type.columns == 4) != (id.name == "instanceTransform") return tprint("The vertex stage has to read '%' as %.", id.name, ifx type.columns == 4 then "float or vec" else "mat4");
        array_add(*program.inputs, .{name = copy_string(id.name), location = take_locations(1), place = vertex.words[id.location], live = id.live});
    }
    return "";
}

align :: (value: s64, to: s64) -> s64 {
    return (value + to - 1) / to * to;
}

compile_declarations :: (text: Stage_Text, stage: compiler.Stage) -> compiler.Compilation, readable: bool {
    OLDEST_VERSION :: 330;
    compiled, error := compile_stage(text, stage, ifx version_of(text.text) < OLDEST_VERSION then .OPENGL_WITH_330 else .OPENGL);
    return compiled, !error;
}

read_declarations :: (program: *Program, words: [] u32, stage: s64) -> error: string {
    module := read_module(words);
    defer release_module(*module);
    START_VALUE :: 3;
    for variables_in(*module, .UNIFORM_CONSTANT) {
        start := ifx operand_count(*module, it) > START_VALUE then operand(*module, it, START_VALUE) else NO_START_VALUE;
        error := read_declaration(program, *module, stage, module.ids[it].name, pointed_type(*module, it), start);
        if error return error;
    }
    return "";
}

NO_START_VALUE :: 0;

read_declaration :: (program: *Program, module: *Module, stage: s64, name: string, type: u32, start: u32) -> error: string {
    parts, part_names := parts_with_names(module, name, type);
    for parts {
        error := read_declaration(program, module, stage, part_names[it_index], it, part_of(module, start, it_index));
        if error return error;
    }
    if parts.count return "";
    for * uniform: program.uniforms if uniform.name == name && uniform.offsets[stage] >= 0 {
        is_bool := operation_of(module, scalar_of(module, type)) == .TYPE_BOOL;
        if uniform.declared && is_bool != (uniform.type.base == .BOOL) return different_types(name);
        if is_bool uniform.type.base = .BOOL;
        uniform.declared = true;
        if start == NO_START_VALUE return "";
        words: [..] u32;
        words.allocator = temp;
        flatten(module, type, start, *words);
        if uniform.started && !holds(program, uniform, words) return tprint("The uniform '%' has different start values in the two stages.", name);
        write(program, program.values.data, uniform, 0, uniform.count, words.data);
        uniform.started = true;
    }
    return "";
}

holds :: (program: *Program, uniform: *Uniform, words: [] u32) -> bool {
    VERTEX :: 0;
    value := program.values.data + program.block_starts[VERTEX] + uniform.offsets[VERTEX];
    rows, columns := cast(s64) uniform.type.rows, cast(s64) uniform.type.columns;
    for word: words {
        column, row := it_index / rows, it_index % rows;
        element, column_of_element := column / columns, column % columns;
        place := element * uniform.stride + column_of_element * uniform.column_stride + row * size_of(u32);
        if !same_number(uniform.type.base, (cast(*u32) (value + place)).*, word) return false;
    }
    return true;
}

same_number :: (base: Base, a: u32, b: u32) -> bool {
    first, second := a, b;
    return a == b || (base == .FLOAT && (cast(*float32) *first).* == (cast(*float32) *second).*);
}

parts_with_names :: (module: *Module, name: string, type: u32) -> types: [] u32, names: [] string {
    types: [..] u32;
    names: [..] string;
    types.allocator, names.allocator = temp, temp;
    operation := operation_of(module, type);
    if operation == .TYPE_STRUCT for 1..operand_count(module, type) - 1 {
        array_add(*types, operand(module, type, it));
        array_add(*names, tprint("%.%", name, find_member(module, type, xx (it - 1)).name));
    }
    if operation == .TYPE_ARRAY && has_parts(module, operand(module, type, 1)) for 0..parts_in(module, type) - 1 {
        array_add(*types, operand(module, type, 1));
        array_add(*names, tprint("%[%]", name, it));
    }
    return types, names;
}

has_parts :: (module: *Module, type: u32) -> bool {
    operation := operation_of(module, type);
    return operation == .TYPE_STRUCT || operation == .TYPE_ARRAY;
}

parts_in :: (module: *Module, type: u32) -> s64 {
    if operation_of(module, type) == {
        case .TYPE_VECTOR; #through;
        case .TYPE_MATRIX; return operand(module, type, 2);
        case .TYPE_ARRAY;  return constant_value(module, operand(module, type, 2));
    }
    return 0;
}

scalar_of :: (module: *Module, type: u32) -> u32 {
    scalar := type;
    while parts_in(module, scalar) scalar = operand(module, scalar, 1);
    return scalar;
}

part_of :: (module: *Module, constant: u32, part: s64) -> u32 {
    if constant == NO_START_VALUE || operation_of(module, constant) != .CONSTANT_COMPOSITE return constant;
    return operand(module, constant, 2 + part);
}

flatten :: (module: *Module, type: u32, constant: u32, words: *[..] u32) {
    parts := parts_in(module, type);
    for 0..parts - 1 flatten(module, operand(module, type, 1), part_of(module, constant, it), words);
    if !parts array_add(words, constant_value(module, constant));
}
