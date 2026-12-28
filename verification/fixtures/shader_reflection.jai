compared: struct { offsets, registers, inputs: s64; }

check_layout :: (using translated: Translated) {
    for bytes, stage: code.stages {
        reflection: *ID3D12ShaderReflection;
        iid := #run guid_from_text(ID3D12ShaderReflection_UUID);
        require(D3DReflect(bytes.data, xx bytes.count, *iid, xx *reflection) >= 0, "the compiled shader cannot be read");
        desc: D3D12_SHADER_DESC;
        ID3D12ShaderReflection_GetDesc(reflection, *desc);
        for 0..cast(s64) desc.BoundResources - 1 {
            resource: D3D12_SHADER_INPUT_BIND_DESC;
            ID3D12ShaderReflection_GetResourceBindingDesc(reflection, xx it, *resource);
            check_register(translated, resource, stage);
        }
        check_offsets(program, reflection, stage);
        if stage == 0 check_inputs(program, reflection, desc);
        Win.IUnknown_Release(xx reflection);
    }
}

#scope_file

#import "d3d12";
#import "d3d_compiler";

DRAW_START_BLOCK :: "SPIRV_Cross_VertexInfo";
VALUE_BLOCK :: "g_gl_DefaultUniformBlock";

check_register :: (using translated: Translated, resource: D3D12_SHADER_INPUT_BIND_DESC, stage: s64) {
    name := to_string(resource.Name);
    expected, space := -1, 0;
    if name == {
        case DRAW_START_BLOCK;
            require(code.reads_draw_start, "the renderer does not hear that a shader reads the start of the draw");
            expected = translator.DRAW_START_REGISTER;
        case VALUE_BLOCK;
            expected = translator.VALUE_REGISTERS[stage];
        case;
            space = translator.TEXTURE_SPACE;
            for program.samplers {
                compiled_name := ifx it.name == "sampler" then "mrkn_sampler" else it.name;
                if name == tprint("g_%", compiled_name) || name == tprint("_g_%_sampler", compiled_name) expected = it_index;
            }
    }
    require(resource.BindPoint == expected && resource.Space == space, "'%' is at register % in space %", name, resource.BindPoint, resource.Space);
    compared.registers += 1;
}

Placed_Value :: struct {
    name: string;
    offset: s64;
}

check_offsets :: (program: *programs.Program, reflection: *ID3D12ShaderReflection, stage: s64) {
    block := ID3D12ShaderReflection_GetConstantBufferByName(reflection, VALUE_BLOCK);
    desc: D3D12_SHADER_BUFFER_DESC;
    if ID3D12ShaderReflectionConstantBuffer_GetDesc(block, *desc) < 0 return;
    compiled: [..] Placed_Value;
    compiled.allocator = temp;
    for 0..cast(s64) desc.Variables - 1 {
        variable := ID3D12ShaderReflectionConstantBuffer_GetVariableByIndex(block, xx it);
        variable_desc: D3D12_SHADER_VARIABLE_DESC;
        ID3D12ShaderReflectionVariable_GetDesc(variable, *variable_desc);
        type := ID3D12ShaderReflectionVariable_GetType(variable);
        name := to_string(variable_desc.Name);
        require(bytes_of(type) == variable_desc.Size, "'%' has % bytes, the compiler says %", name, bytes_of(type), variable_desc.Size);
        add_values(*compiled, type, name_after_number(name), xx variable_desc.StartOffset);
    }
    for uniform: program.uniforms if uniform.offsets[stage] >= 0 for element: 0..uniform.count - 1 {
        name := ifx uniform.stride then tprint("%[%]", uniform.name, element) else uniform.name;
        offset := uniform.offsets[stage] + element * uniform.stride;
        found := false;
        for compiled if it.offset == offset && without_underscores(it.name) == without_underscores(name) found = true;
        require(found, "the compiled shader has no '%' at byte %", name, offset);
        compared.offsets += 1;
    }
}

name_after_number :: (compiled_name: string) -> string {
    MARK :: "_g_";
    number := find_index_from_left(compiled_name, MARK) + MARK.count;
    first := find_index_from_left(compiled_name, "_", number) + 1;
    return slice(compiled_name, first, compiled_name.count - first);
}

without_underscores :: (name: string) -> string {
    return replace(name, "_", "",, temp);
}

add_values :: (values: *[..] Placed_Value, type: *ID3D12ShaderReflectionType, name: string, start: s64) {
    desc := desc_of(type);
    stride := next_register(bytes_of_element(type));
    for element: 0..max(cast(s64) desc.Elements, 1) - 1 {
        element_name := ifx desc.Elements then tprint("%[%]", name, element) else name;
        offset := start + element * stride;
        if desc.Class != .D3D_SVC_STRUCT {
            array_add(values, .{element_name, offset});
            continue;
        }
        for 0..cast(s64) desc.Members - 1 {
            member := ID3D12ShaderReflectionType_GetMemberTypeByIndex(type, xx it);
            member_name := to_string(ID3D12ShaderReflectionType_GetMemberTypeName(type, xx it));
            add_values(values, member, tprint("%.%", element_name, member_name), offset + desc_of(member).Offset);
        }
    }
}

bytes_of :: (type: *ID3D12ShaderReflectionType) -> s64 {
    element := bytes_of_element(type);
    return max(cast(s64) desc_of(type).Elements - 1, 0) * next_register(element) + element;
}

bytes_of_element :: (type: *ID3D12ShaderReflectionType) -> s64 {
    NUMBER_BYTES :: 4;
    desc := desc_of(type);
    rows, columns := cast(s64) desc.Rows, cast(s64) desc.Columns;
    if desc.Class == {
        case .D3D_SVC_STRUCT;
            last := ID3D12ShaderReflectionType_GetMemberTypeByIndex(type, desc.Members - 1);
            return desc_of(last).Offset + bytes_of(last);
        case .D3D_SVC_MATRIX_ROWS;
            return (rows - 1) * REGISTER_BYTES + columns * NUMBER_BYTES;
    }
    require(desc.Class == .D3D_SVC_SCALAR || desc.Class == .D3D_SVC_VECTOR, "a value has the unexpected class %", desc.Class);
    return columns * NUMBER_BYTES;
}

next_register :: (bytes: s64) -> s64 {
    return (bytes + REGISTER_BYTES - 1) / REGISTER_BYTES * REGISTER_BYTES;
}

REGISTER_BYTES :: 16;

desc_of :: (type: *ID3D12ShaderReflectionType) -> D3D12_SHADER_TYPE_DESC {
    desc: D3D12_SHADER_TYPE_DESC;
    ID3D12ShaderReflectionType_GetDesc(type, *desc);
    return desc;
}

check_inputs :: (program: *programs.Program, reflection: *ID3D12ShaderReflection, desc: D3D12_SHADER_DESC) {
    for 0..cast(s64) desc.InputParameters - 1 {
        parameter: D3D12_SIGNATURE_PARAMETER_DESC;
        ID3D12ShaderReflection_GetInputParameterDesc(reflection, xx it, *parameter);
        if parameter.SystemValueType != .D3D_NAME_UNDEFINED continue;
        is_known := false;
        for program.inputs {
            rows := ifx it.name == "instanceTransform" then 4 else 1;
            if parameter.SemanticIndex >= it.place && parameter.SemanticIndex < it.place + rows is_known = true;
        }
        require(is_known && to_string(parameter.SemanticName) == translator.INPUT_SEMANTIC, "no input of the program is at %", parameter.SemanticIndex);
        compared.inputs += 1;
    }
}
