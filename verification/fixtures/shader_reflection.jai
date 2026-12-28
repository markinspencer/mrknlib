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
#import "Hash_Table";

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

check_offsets :: (program: *programs.Program, reflection: *ID3D12ShaderReflection, stage: s64) {
    block := ID3D12ShaderReflection_GetConstantBufferByName(reflection, VALUE_BLOCK);
    desc: D3D12_SHADER_BUFFER_DESC;
    if ID3D12ShaderReflectionConstantBuffer_GetDesc(block, *desc) < 0 return;
    offsets: Table(string, s64);
    offsets.allocator = temp;
    for 0..cast(s64) desc.Variables - 1 {
        variable := ID3D12ShaderReflectionConstantBuffer_GetVariableByIndex(block, xx it);
        variable_desc: D3D12_SHADER_VARIABLE_DESC;
        ID3D12ShaderReflectionVariable_GetDesc(variable, *variable_desc);
        name := to_string(variable_desc.Name);
        end_of_number := find_index_from_left(name, "_", 1) + 1;
        add_offsets(*offsets, ID3D12ShaderReflectionVariable_GetType(variable), slice(name, end_of_number, name.count - end_of_number), xx variable_desc.StartOffset);
    }
    for program.uniforms if it.offsets[stage] >= 0 {
        name := replace(it.name, "[0]", "");
        if contains(name, "[") continue;
        found, offset := table_find(*offsets, name);
        require(found, "the compiled shader has no '%'", name);
        require(offset == it.offsets[stage], "'%' is at byte % of the compiled shader and at byte % of the library", name, offset, it.offsets[stage]);
        compared.offsets += 1;
    }
}

add_offsets :: (offsets: *Table(string, s64), type: *ID3D12ShaderReflectionType, name: string, start: s64) {
    desc: D3D12_SHADER_TYPE_DESC;
    ID3D12ShaderReflectionType_GetDesc(type, *desc);
    if desc.Class != .D3D_SVC_STRUCT {
        table_set(offsets, name, start);
        return;
    }
    for 0..cast(s64) desc.Members - 1 {
        member := ID3D12ShaderReflectionType_GetMemberTypeByIndex(type, xx it);
        member_desc: D3D12_SHADER_TYPE_DESC;
        ID3D12ShaderReflectionType_GetDesc(member, *member_desc);
        member_name := trim_left(to_string(ID3D12ShaderReflectionType_GetMemberTypeName(type, xx it)), "_");
        add_offsets(offsets, member, tprint("%.%", name, member_name), start + member_desc.Offset);
    }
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
