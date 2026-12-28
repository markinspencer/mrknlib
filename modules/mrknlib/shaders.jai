ShaderLocationIndex :: enum s32 {
    VERTEX_POSITION;
    VERTEX_TEXCOORD01;
    VERTEX_TEXCOORD02;
    VERTEX_NORMAL;
    VERTEX_TANGENT;
    VERTEX_COLOR;
    MATRIX_MVP;
    MATRIX_VIEW;
    MATRIX_PROJECTION;
    MATRIX_MODEL;
    MATRIX_NORMAL;
    VECTOR_VIEW;
    COLOR_DIFFUSE;
    COLOR_SPECULAR;
    COLOR_AMBIENT;
    MAP_ALBEDO;
    MAP_METALNESS;
    MAP_NORMAL;
    MAP_ROUGHNESS;
    MAP_OCCLUSION;
    MAP_EMISSION;
    MAP_HEIGHT;
    MAP_CUBEMAP;
    MAP_IRRADIANCE;
    MAP_PREFILTER;
    MAP_BRDF;
    VERTEX_BONEIDS;
    VERTEX_BONEWEIGHTS;
    MATRIX_BONETRANSFORMS;
    VERTEX_INSTANCETRANSFORM;

    MAP_DIFFUSE  :: MAP_ALBEDO;
    MAP_SPECULAR :: MAP_METALNESS;
}

ShaderUniformDataType :: enum s32 {
    FLOAT;
    VEC2;
    VEC3;
    VEC4;
    INT;
    IVEC2;
    IVEC3;
    IVEC4;
    UINT;
    UIVEC2;
    UIVEC3;
    UIVEC4;
    SAMPLER2D;
}

ShaderAttributeDataType :: enum s32 {
    FLOAT;
    VEC2;
    VEC3;
    VEC4;
}

begin_shader_mode :: (shader: Shader) -> bool, string {
    #if D3D12 {
        return false, refused_without_vulkan("begin_shader_mode");
    } else {
        if !frame_accepts_draws() return false, "Call begin_drawing() before begin_shader_mode().";
        if frame.effect.active return false, "Call end_effect() before begin_shader_mode().";
        frame.shader = .{};
        if !is_shader_valid(shader) return false, NO_SHADER;
        width, height: float64 = frame.width, frame.height;
        if !frame.output_id width, height = pixels_of_window();
        automatic := automatic_locations(shader);
        automatic.specular_color = programs.NO_LOCATION;
        frame.shader = .{shader.id, automatic, width, height, programs.find(shader.id).moves_vertices};
        return true, "";
    }
}

end_shader_mode :: () -> bool, string {
    if D3D12 return false, needs_vulkan("end_shader_mode");
    if !frame.shader.id return false, "Call begin_shader_mode() before end_shader_mode().";
    frame.shader = .{};
    return true, "";
}

load_shader :: (vs_file_name: string, fs_file_name: string) -> Shader, string {
    #if D3D12 {
        return failed_shader(), refused_without_vulkan("load_shader");
    } else {
        stages := programs.Stage_Text.[.{programs.DEFAULT_VERTEX_STAGE, "vertex stage"}, .{programs.DEFAULT_FRAGMENT_STAGE, "fragment stage"}];
        texts: [2] string;
        defer for texts free(it);
        for name: string.[vs_file_name, fs_file_name] {
            if !name continue;
            error: string;
            texts[it_index], error = load_file_text(name);
            if error return failed_shader(), error;
            stages[it_index] = .{texts[it_index], name};
        }
        shader, error := build_shader(stages);
        return shader, reported(error);
    }
}

load_shader_from_memory :: (vs_code: string, fs_code: string) -> Shader, string {
    #if D3D12 {
        return failed_shader(), refused_without_vulkan("load_shader_from_memory");
    } else {
        shader, error := build_shader(.[
            .{ifx vs_code then vs_code else programs.DEFAULT_VERTEX_STAGE, "vs_code"},
            .{ifx fs_code then fs_code else programs.DEFAULT_FRAGMENT_STAGE, "fs_code"}
        ]);
        return shader, reported(error);
    }
}

is_shader_valid :: (shader: Shader) -> bool {
    #if D3D12 return false;
    else      return shader.id && programs.find(shader.id) && backend.is_live_shader(shader.id);
}

get_shader_location :: (shader: Shader, uniform_name: string) -> s32, string {
    #if D3D12 {
        return -1, needs_vulkan("get_shader_location");
    } else {
        program := programs.find(shader.id);
        if !program return programs.NO_LOCATION, NO_SHADER;
        location := programs.find_location(program, uniform_name);
        if location < 0 return location, tprint("This shader does not use a uniform called '%'.", uniform_name);
        return location, "";
    }
}

get_shader_location_attrib :: (shader: Shader, attrib_name: string) -> s32, string {
    #if D3D12 {
        return -1, needs_vulkan("get_shader_location_attrib");
    } else {
        program := programs.find(shader.id);
        if !program return programs.NO_LOCATION, NO_SHADER;
        input := programs.find_input(program, attrib_name);
        if !input || !input.live return programs.NO_LOCATION, tprint("The vertex stage of this shader does not read '%'.", attrib_name);
        return input.location, "";
    }
}

set_shader_value :: (shader: Shader, loc_index: int, value: *void, uniform_type: ShaderUniformDataType) -> bool, string {
    ok, error := set_values(shader, loc_index, value, 1, uniform_type);
    return ok, error;
}

set_shader_value :: (shader: Shader, loc_index: int, values: [] $T, uniform_type: ShaderUniformDataType) -> bool, string
#modify { return is_uniform(T); } {
    if D3D12 return false, needs_vulkan("set_shader_value");
    if uniform_type >= .FLOAT && uniform_type < .SAMPLER2D && numbers_of(uniform_type) != numbers_of(#run uniform_type_of(T)) {
        return false, "The list has other numbers than this uniform type. FLOAT and VEC need float32, INT and IVEC s32, UINT and UIVEC u32.";
    }
    SIZE_OF_VECTOR :: #run rows_of(uniform_type_of(T));
    if SIZE_OF_VECTOR > 1 && uniform_type < .SAMPLER2D && SIZE_OF_VECTOR != rows_of(uniform_type) {
        return false, "The vectors in the list have another size than this uniform type. VEC3 needs Vector3 or plain float32, for example.";
    }
    bytes := values.count * size_of(T);
    element := cast(s64) rows_of(uniform_type) * size_of(u32);
    if bytes % element return false, "The values do not fill whole elements of this uniform type.";
    ok, error := set_values(shader, loc_index, values.data, bytes / element, uniform_type);
    return ok, error;
}

set_shader_value :: (shader: Shader, loc_index: int, values: [] $T) -> bool, string
#modify { return is_uniform(T); } {
    ok, error := set_values(shader, loc_index, values.data, values.count, #run uniform_type_of(T));
    return ok, error;
}

set_shader_value :: (shader: Shader, loc_index: int, value: $T) -> bool, string
#modify { if T == s64 T = s32; return is_uniform(T); } {
    copy := value;
    ok, error := set_values(shader, loc_index, *copy, 1, #run uniform_type_of(T));
    return ok, error;
}

set_shader_value_matrix :: (shader: Shader, loc_index: int, mat: Matrix) -> bool, string {
    #if D3D12 {
        return false, needs_vulkan("set_shader_value_matrix");
    } else {
        program, uniform, element, error := find_uniform(shader, loc_index);
        if error return false, error;
        if uniform.type.columns != 4 || uniform.type.rows != 4 return false, "This uniform is not a mat4. Use set_shader_value().";
        if programs.write(program, program.values.data, uniform, element, 1, transpose(mat).floats.data) program.version += 1;
        return true, "";
    }
}

set_shader_value_texture :: (shader: Shader, loc_index: int, texture: Texture2D) -> bool, string {
    #if D3D12 {
        return false, needs_vulkan("set_shader_value_texture");
    } else {
        program := programs.find(shader.id);
        if !program return false, NO_SHADER;
        sampler := programs.find_sampler(program, loc_index);
        if !sampler {
            _, _, _, error := find_uniform(shader, loc_index);
            return false, ifx error then error else "This location names a value. Use set_shader_value().";
        }
        if !is_texture_valid(texture) {
            return false, "Load the texture before set_shader_value_texture(). This one is empty or already unloaded.";
        }
        wrong_kind := ifx sampler.cube then not_a_cubemap(texture.id) else not_a_flat_texture(texture.id, "");
        if wrong_kind return false, wrong_kind;
        if sampler.texture_id != texture.id {
            sampler.texture_id = texture.id;
            program.version += 1;
        }
        return true, "";
    }
}

unload_shader :: (shader: Shader) -> bool, string {
    #if D3D12 {
        return false, needs_vulkan("unload_shader");
    } else {
        if !programs.find(shader.id) return false, "Provide a loaded shader to unload_shader(). This one is empty or already unloaded.";
        programs.release(shader.id);
        backend.release_shader(shader.id);
        ownership.release(shader.id, .SHADER);
        return true, "";
    }
}

#scope_module

release_shaders :: () {
    #if !D3D12 programs.release_all();
}

#if !D3D12 {
    surface_shader :: (material: Material) -> Surface_Shader {
        shader := material.shader;
        surface := Surface_Shader.{shader = .{shader.id, automatic_locations(shader), frame.view.width, frame.view.height, true},
                                   diffuse = color_of(material, .DIFFUSE), specular = color_of(material, .SPECULAR)};
        for * surface.maps {
            it.location = location_in(shader, cast(ShaderLocationIndex) (cast(s64) ShaderLocationIndex.MAP_DIFFUSE + it_index));
            if it_index < material.maps.count it.texture_id = material.maps[it_index].texture.id;
        }
        return surface;
    }

    set_bone_matrices :: (shader: Shader, matrices: [] Matrix) {
        program := programs.find(shader.id);
        if write_bone_matrices(shader, matrices, program.values.data) program.version += 1;
    }

    set_bone_matrices_of_last_draw :: (shader: Shader, matrices: [] Matrix) {
        using frame.shaders;
        write_bone_matrices(shader, matrices, values.data + setups[setups.count - 1].first_value_byte);
    }

    reads_input :: (shader: Shader, name: string) -> bool {
        input := programs.find_input(programs.find(shader.id), name);
        return input && input.live;
    }
}

#scope_file

#import "Basic";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";

NO_SHADER :: "Provide a loaded shader. This one is empty or already unloaded.";

is_uniform :: (T: Type) -> bool, string {
    for UNIFORM_TYPES if it.type == T return true, "";
    return false, "A shader takes float32, s32, u32, vectors of them and slices of these.";
}

uniform_type_of :: (T: Type) -> ShaderUniformDataType {
    for UNIFORM_TYPES if it.type == T return it.uniform_type;
    return .FLOAT;
}

Known_Type :: struct {
    type: Type;
    uniform_type: ShaderUniformDataType;
}

UNIFORM_TYPES :: Known_Type.[
    .{float32, .FLOAT}, .{Vector2, .VEC2}, .{Vector3, .VEC3}, .{Vector4, .VEC4},
    .{[2] float32, .VEC2}, .{[3] float32, .VEC3}, .{[4] float32, .VEC4},
    .{s32, .INT}, .{[2] s32, .IVEC2}, .{[3] s32, .IVEC3}, .{[4] s32, .IVEC4},
    .{u32, .UINT}, .{[2] u32, .UIVEC2}, .{[3] u32, .UIVEC3}, .{[4] u32, .UIVEC4}
];

Numbers :: enum { FLOATS; SIGNED; UNSIGNED; }

numbers_of :: (uniform_type: ShaderUniformDataType) -> Numbers {
    return cast(Numbers) (cast(s32) uniform_type / 4);
}

rows_of :: (uniform_type: ShaderUniformDataType) -> u8 {
    if uniform_type < .FLOAT || uniform_type >= .SAMPLER2D return 1;
    return cast(u8) (cast(s32) uniform_type % 4 + 1);
}

set_values :: (shader: Shader, loc_index: int, value: *void, count: s64, uniform_type: ShaderUniformDataType) -> bool, string {
    #if D3D12 {
        return false, needs_vulkan("set_shader_value");
    } else {
        if uniform_type == .SAMPLER2D return false, USE_TEXTURE_CALL;
        if uniform_type < .FLOAT || uniform_type > .SAMPLER2D return false, "Use the values of ShaderUniformDataType.";
        program, uniform, element, error := find_uniform(shader, loc_index);
        if error return false, error;
        fits := uniform.type.columns == 1 && uniform.type.rows == rows_of(uniform_type) && takes(uniform.type.base, numbers_of(uniform_type));
        if !fits return false, expected_type(uniform.type);
        if count > 1 && !uniform.stride return false, "This uniform is a single value and not a list.";
        if !count return true, "";
        if !value return false, "Provide a value for set_shader_value().";
        changed := programs.write(program, program.values.data, uniform, element, min(count, uniform.count - element), value);
        if changed program.version += 1;
        return true, "";
    }
}

failed_shader :: () -> Shader {
    return .{locs = owned_locations(renderer_types.take_ids())};
}

owned_locations :: (id: u64) -> [] s32 {
    locations := NewArray(LOCATIONS, s32, allocator = context.default_allocator);
    for * locations it.* = -1;
    ownership.own(id, .SHADER);
    ownership.keep(id, locations.data);
    return locations;
}

LOCATIONS :: 32;
USE_TEXTURE_CALL :: "Use set_shader_value_texture() for a sampler2D or samplerCube.";

#if !D3D12 {
    programs :: #import "mrknlib/shader_programs";

    location_in :: (shader: Shader, index: ShaderLocationIndex) -> s64 {
        return ifx cast(s64) index < shader.locs.count then shader.locs[index] else programs.NO_LOCATION;
    }

    automatic_locations :: (shader: Shader) -> Automatic_Locations {
        return .{location_in(shader, .MATRIX_MVP), location_in(shader, .MATRIX_VIEW), location_in(shader, .MATRIX_PROJECTION),
                 location_in(shader, .MATRIX_MODEL), location_in(shader, .MATRIX_NORMAL),
                 location_in(shader, .COLOR_DIFFUSE), location_in(shader, .COLOR_SPECULAR)};
    }

    color_of :: (material: Material, map: MaterialMapIndex) -> [4] float32 {
        color := ifx cast(s64) map < material.maps.count then material.maps[map].color else WHITE;
        return .[color.r / 255.0, color.g / 255.0, color.b / 255.0, color.a / 255.0];
    }

    build_shader :: (stages: [2] programs.Stage_Text) -> Shader, error: string {
        if window.handle == null return failed_shader(), "Open a window before loading a shader.";
        program, error := programs.build(stages);
        if error return failed_shader(), error;
        width, height := drawable_size();
        window.stop_renderer = backend.shutdown;
        facts := backend.Shader_Facts.{
            value_bytes = program.block_bytes, texture_count = program.samplers.count,
            vertex_reads_textures = program.reads_textures[0]
        };
        for program.samplers facts.cubes[it_index] = it.cube;
        for * facts.input_places {
            input := programs.find_input(program, programs.INPUT_NAMES[it_index]);
            it.* = ifx input then input.place else -1;
        }
        id:, error = backend.create_shader(window.handle, width, height, .[
            .{program.modules[0], stages[0].name}, .{program.modules[1], stages[1].name}
        ], facts);
        programs.free_modules(program);
        if error {
            programs.free_program(program);
            return failed_shader(), error;
        }
        programs.keep(program, id);
        for program.lost_start_values if it {
            logging.warn("load_shader() could not read the start values in %. Set them with set_shader_value().", stages[it_index].name);
        }
        return .{id = id, locs = known_locations(program, id)}, "";
    }

    known_locations :: (program: *programs.Program, id: u64) -> [] s32 {
        locations := owned_locations(id);
        using ShaderLocationIndex;
        inputs := ShaderLocationIndex.[VERTEX_POSITION, VERTEX_TEXCOORD01, VERTEX_NORMAL, VERTEX_COLOR, VERTEX_TANGENT, VERTEX_TEXCOORD02,
                                       VERTEX_BONEIDS, VERTEX_BONEWEIGHTS, VERTEX_INSTANCETRANSFORM];
        for inputs {
            input := programs.find_input(program, programs.INPUT_NAMES[it_index]);
            if input && input.live locations[it] = input.location;
        }
        Named :: struct { index: ShaderLocationIndex; name: string; }
        for Named.[
            .{MATRIX_MVP, "mvp"}, .{MATRIX_VIEW, "matView"}, .{MATRIX_PROJECTION, "matProjection"}, .{MATRIX_MODEL, "matModel"},
            .{MATRIX_NORMAL, "matNormal"}, .{MATRIX_BONETRANSFORMS, "boneMatrices"}, .{COLOR_DIFFUSE, "colDiffuse"},
            .{MAP_DIFFUSE, "texture0"}, .{MAP_SPECULAR, "texture1"}, .{MAP_NORMAL, "texture2"}
        ] locations[it.index] = programs.find_location(program, it.name);
        return locations;
    }

    write_bone_matrices :: (shader: Shader, matrices: [] Matrix, values: *u8) -> changed: bool {
        program := programs.find(shader.id);
        uniform, first := programs.find_uniform(program, location_in(shader, .MATRIX_BONETRANSFORMS));
        if !uniform || uniform.type.columns != 4 || uniform.type.rows != 4 return false;
        changed := false;
        for 0..min(matrices.count, uniform.count - first) - 1 {
            columns := transpose(matrices[it]);
            if programs.write(program, values, uniform, first + it, 1, columns.floats.data) changed = true;
        }
        return changed;
    }

    find_uniform :: (shader: Shader, location: s64) -> *programs.Program, *programs.Uniform, element: s64, error: string {
        program := programs.find(shader.id);
        if !program return null, null, 0, NO_SHADER;
        if location < 0 return program, null, 0, "The location is -1. The shader has no such uniform or does not use it.";
        uniform, element := programs.find_uniform(program, location);
        if uniform return program, uniform, element, "";
        if programs.find_sampler(program, location) return program, null, 0, USE_TEXTURE_CALL;
        return program, null, 0, "This location belongs to another shader. Call get_shader_location() with this one.";
    }

    takes :: (base: programs.Base, numbers: Numbers) -> bool {
        if base == {
            case .FLOAT; return numbers == .FLOATS;
            case .INT;   return numbers == .SIGNED;
            case .UINT;  return numbers == .UNSIGNED;
        }
        return numbers != .FLOATS;
    }

    EXPECTED_TYPES :: string.[
        "This uniform is a float. Pass one float32.", "This uniform is a vec2. Pass a Vector2.",
        "This uniform is a vec3. Pass a Vector3.", "This uniform is a vec4. Pass a Vector4.",
        "This uniform is an int. Pass one s32.", "This uniform is an ivec2. Pass two s32 or .IVEC2.",
        "This uniform is an ivec3. Pass three s32 or .IVEC3.", "This uniform is an ivec4. Pass four s32 or .IVEC4.",
        "This uniform is a uint. Pass one u32.", "This uniform is a uvec2. Pass two u32 or .UIVEC2.",
        "This uniform is a uvec3. Pass three u32 or .UIVEC3.", "This uniform is a uvec4. Pass four u32 or .UIVEC4.",
        "This uniform is a bool. Pass one s32, 1 or 0.", "This uniform is a bvec2. Pass two s32, each 1 or 0.",
        "This uniform is a bvec3. Pass three s32, each 1 or 0.", "This uniform is a bvec4. Pass four s32, each 1 or 0."
    ];

    expected_type :: (type: programs.Value_Type) -> string {
        if type.columns > 1 return "This uniform is a matrix. Use set_shader_value_matrix() for a mat4.";
        return EXPECTED_TYPES[4 * cast(s64) type.base + type.rows - 1];
    }
}
