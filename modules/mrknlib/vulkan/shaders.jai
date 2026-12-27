create_shader :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                  vertex_words: [] u32, fragment_words: [] u32, facts: Shader_Facts) -> u64, string {
    error := prepare_device(window, drawable_width, drawable_height);
    if !error error = prepare_shader_layouts();
    if error return 0, error;
    shader := resource_slot(*renderer.shaders);
    shader.facts = facts;
    error = create_module(vertex_words, *shader.vertex);
    if !error error = create_module(fragment_words, *shader.fragment);
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_resource(shader);
        return 0, error;
    }
    shader.id = renderer_types.take_ids();
    return shader.id, "";
}

is_live_shader :: (id: u64) -> bool {
    return find_shader(id) != null;
}

queue_shader :: (id: u64) {
    shader := find_shader(id);
    if shader shader.queued_id = id;
}

release_shader :: (id: u64) -> bool {
    return release_resource(find_shader(id));
}

picture_size :: (picture_id: u64) -> width: float32, height: float32 {
    texture := find_texture(picture_id, queued = true);
    if !texture return 1, 1;
    return xx texture.extent.width, xx texture.extent.height;
}

#scope_module

Native_Shader :: struct {
    id, queued_id: u64;
    vertex, fragment: VkShaderModule;
    facts: Shader_Facts;
    pipelines: [..] Shader_Pipeline;
}

Shader_Resources :: struct {
    value_layout, texture_layout: VkDescriptorSetLayout;
    layout: VkPipelineLayout;
    value_pool, texture_pool: VkDescriptorPool;
    values: VkDescriptorSet;
    most_texture_sets: u32;
}

Constant_Inputs :: struct {
    zero := float32.[0, 0, 0, 0];
    nothing := float32.[0, 0, 0, 1];
    forward := float32.[0, 0, 1, 0];
    along_x := float32.[1, 0, 0, 1];
    white := float32.[1, 1, 1, 1];
    identity := ([4] float32).[.[1, 0, 0, 0], .[0, 1, 0, 0], .[0, 0, 1, 0], .[0, 0, 0, 1]];
}

SHADER_VERTEX_PLACE :: 5;
SHADER_MESH_PLACE :: 7;
SHADER_COPIES_PLACE :: SHADER_MESH_PLACE + 1 + SEPARATE_ARRAYS.count;
VALUE_ALIGNMENT :: 256;
LARGEST_VALUE_BLOCK :: 16384;

find_shader :: (id: u64, queued := false) -> *Native_Shader {
    return find_resource(renderer.shaders, id, queued);
}

destroy_resource :: (shader: *Native_Shader) {
    for shader.pipelines vkDestroyPipeline(renderer.device, it.pipeline, null);
    array_free(shader.pipelines);
    vkDestroyShaderModule(renderer.device, shader.vertex, null);
    vkDestroyShaderModule(renderer.device, shader.fragment, null);
    shader.* = .{};
}

destroy_shader_resources :: () {
    using renderer.shader_resources;
    vkDestroyDescriptorPool(renderer.device, value_pool, null);
    vkDestroyDescriptorPool(renderer.device, texture_pool, null);
    vkDestroyPipelineLayout(renderer.device, layout, null);
    vkDestroyDescriptorSetLayout(renderer.device, value_layout, null);
    vkDestroyDescriptorSetLayout(renderer.device, texture_layout, null);
    renderer.shader_resources = .{};
}

lost_shaders :: (batches: [] Batch, draws: Shader_Draws) -> error: string {
    for batches if it.shader_setup {
        if !find_shader(draws.setups[it.shader_setup - 1].shader_id, queued = true) return "Renderer reset before presentation. Load the shaders again.";
        for textures_of_setup(draws, it.shader_setup) {
            if it.picture_id && !find_texture(it.picture_id, queued = true) return "Renderer reset before presentation. Recreate the textures.";
        }
    }
    return "";
}

prepare_shader_pipeline :: (batch: Batch, draws: Shader_Draws) -> error: string {
    shader := find_shader(draws.setups[batch.shader_setup - 1].shader_id, queued = true);
    if !renderer.solid_texture.image {
        error := prepare_solid_texture();
        if error return error;
    }
    for textures_of_setup(draws, batch.shader_setup) {
        if shader.facts.cubes[it_index] && !it.picture_id && !renderer.black_cube.image {
            error := prepare_black_cube();
            if error return error;
        }
        _, sampling := shown_picture(shader, it_index, it, batch);
        error := prepare_mesh_sampler(renderer.device, *renderer.mesh_samplers, sampling, renderer.strongest_anisotropy);
        if error return error;
    }
    pipeline := shader_pipeline(shader, batch);
    return ifx pipeline.* then "" else create_shader_pipeline(pipeline, shader, batch);
}

prepare_shader_sets :: (batches: [] Batch, values_offset: VkDeviceSize) -> error: string {
    using renderer.shader_resources;
    needed: u32;
    for batches if it.shader_setup needed += 1;
    if !needed return "";
    buffer: VkDescriptorBufferInfo = .{buffer = renderer.upload.buffer, offset = values_offset, range = LARGEST_VALUE_BLOCK};
    writes: [SHADER_STAGES] VkWriteDescriptorSet;
    for * writes it.* = .{
        sType = .WRITE_DESCRIPTOR_SET, dstSet = values, dstBinding = xx it_index, descriptorCount = 1,
        descriptorType = .UNIFORM_BUFFER_DYNAMIC, pBufferInfo = *buffer
    };
    vkUpdateDescriptorSets(renderer.device, writes.count, writes.data, 0, null);
    if needed <= most_texture_sets {
        result := vkResetDescriptorPool(renderer.device, texture_pool, 0);
        return ifx result == .SUCCESS then "" else failure("shader texture pool reset", result);
    }
    vkDestroyDescriptorPool(renderer.device, texture_pool, null);
    most_texture_sets = max(needed, 2 * most_texture_sets);
    size: VkDescriptorPoolSize = .{type = .COMBINED_IMAGE_SAMPLER, descriptorCount = most_texture_sets * SHADER_TEXTURES};
    return create_pool(size, most_texture_sets, *texture_pool);
}

bind_shader :: (batch: Batch, draws: Shader_Draws, bound: *VkPipeline) -> error: string {
    using renderer.shader_resources;
    setup := draws.setups[batch.shader_setup - 1];
    shader := find_shader(setup.shader_id, queued = true);
    pipeline := shader_pipeline(shader, batch).*;
    if pipeline != bound.* {
        vkCmdBindPipeline(renderer.commands, .GRAPHICS, pipeline);
        bound.* = pipeline;
    }
    first_byte := cast(u32) setup.first_value_byte;
    starts := u32.[first_byte, first_byte + cast(u32) shader.facts.value_bytes[0]];
    vkCmdBindDescriptorSets(renderer.commands, .GRAPHICS, layout, 0, 1, *values, starts.count, starts.data);
    if !shader.facts.texture_count return "";
    set, error := texture_set(shader, batch, draws);
    if !error vkCmdBindDescriptorSets(renderer.commands, .GRAPHICS, layout, 1, 1, *set, 0, null);
    return error;
}

draw_shaded_mesh :: (batch: Batch, call: Mesh_Draw, copies: *VkDeviceSize) {
    mesh := *renderer.meshes[call.slot];
    buffers: [1 + SEPARATE_ARRAYS.count] VkBuffer;
    offsets: [1 + SEPARATE_ARRAYS.count] VkDeviceSize;
    for * buffers it.* = mesh.buffer;
    for SEPARATE_ARRAYS offsets[1 + it_index] = xx mesh.offsets[it];
    vkCmdBindVertexBuffers(renderer.commands, SHADER_MESH_PLACE, buffers.count, buffers.data, offsets.data);
    vkCmdBindIndexBuffer(renderer.commands, mesh.buffer, xx mesh.offsets[renderer_types.MeshBuffer.INDICES], .UINT32);
    if batch.instanced {
        vkCmdBindVertexBuffers(renderer.commands, SHADER_COPIES_PLACE, 1, *renderer.upload.buffer, copies);
        copies.* += cast(VkDeviceSize) batch.count * size_of(Shader_Instance);
    }
    vkCmdDrawIndexed(renderer.commands, call.index_count, batch.count, 0, 0, 0);
}

pictures_reach_vertex_stage :: () {
    barrier: VkMemoryBarrier = .{sType = .MEMORY_BARRIER, srcAccessMask = .MEMORY_WRITE_BIT, dstAccessMask = .SHADER_READ_BIT};
    vkCmdPipelineBarrier(renderer.commands, .ALL_COMMANDS_BIT, .VERTEX_SHADER_BIT, 0, 1, *barrier, 0, null, 0, null);
}

any_vertex_stage_reads_pictures :: (lists: Drawing_Lists) -> bool {
    for lists.batches if it.shader_setup {
        shader := find_shader(lists.shaders.setups[it.shader_setup - 1].shader_id, queued = true);
        if shader.facts.vertex_reads_textures return true;
    }
    return false;
}

#scope_file

#import "Basic";
#import "Vulkan";
renderer_types :: #import "mrknlib/renderer_types";
SDL :: #import "Extensions/SDL3";

CONSTANT_PLACE :: SHADER_VERTEX_PLACE + 1;

Shader_Pipeline_Key :: struct {
    blend: Blend;
    format: VkFormat;
    depth, lines, mesh, instanced: bool;
    mesh_arrays: u16;
    edges, sampled: bool;
}
#assert size_of(Shader_Pipeline_Key) == size_of(Blend) + 12;

Shader_Pipeline :: struct {
    key: Shader_Pipeline_Key;
    pipeline: VkPipeline;
}

create_module :: (words: [] u32, output: *VkShaderModule) -> error: string {
    info: VkShaderModuleCreateInfo = .{sType = .SHADER_MODULE_CREATE_INFO, codeSize = xx (words.count * size_of(u32)), pCode = words.data};
    result := vkCreateShaderModule(renderer.device, *info, null, output);
    return ifx result == .SUCCESS then "" else creation_failure("shader creation", result, output);
}

prepare_shader_layouts :: () -> error: string {
    using renderer.shader_resources;
    if values return "";
    destroy_shader_resources();
    value_bindings: [SHADER_STAGES] VkDescriptorSetLayoutBinding;
    for * value_bindings it.* = .{
        binding = xx it_index, descriptorType = .UNIFORM_BUFFER_DYNAMIC, descriptorCount = 1,
        stageFlags = ifx it_index == 0 then .VERTEX_BIT else .FRAGMENT_BIT
    };
    texture_bindings: [SHADER_TEXTURES] VkDescriptorSetLayoutBinding;
    for * texture_bindings it.* = .{
        binding = xx it_index, descriptorType = .COMBINED_IMAGE_SAMPLER, descriptorCount = 1, stageFlags = .VERTEX_BIT | .FRAGMENT_BIT
    };
    error := create_set_layout(value_bindings, *value_layout);
    if !error error = create_set_layout(texture_bindings, *texture_layout);
    if error return error;
    layouts := VkDescriptorSetLayout.[value_layout, texture_layout];
    info: VkPipelineLayoutCreateInfo = .{sType = .PIPELINE_LAYOUT_CREATE_INFO, setLayoutCount = layouts.count, pSetLayouts = layouts.data};
    result := vkCreatePipelineLayout(renderer.device, *info, null, *layout);
    if result != .SUCCESS return creation_failure("shader pipeline layout creation", result, *layout);
    error = create_pool(.{type = .UNIFORM_BUFFER_DYNAMIC, descriptorCount = SHADER_STAGES}, 1, *value_pool);
    if error return error;
    values, error = allocate_set(value_pool, value_layout);
    return error;
}

create_set_layout :: (bindings: [] VkDescriptorSetLayoutBinding, output: *VkDescriptorSetLayout) -> error: string {
    info: VkDescriptorSetLayoutCreateInfo = .{
        sType = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO, bindingCount = xx bindings.count, pBindings = bindings.data
    };
    result := vkCreateDescriptorSetLayout(renderer.device, *info, null, output);
    return ifx result == .SUCCESS then "" else creation_failure("shader descriptor layout creation", result, output);
}

create_pool :: (size: VkDescriptorPoolSize, sets: u32, output: *VkDescriptorPool) -> error: string {
    sizes := size;
    info: VkDescriptorPoolCreateInfo = .{sType = .DESCRIPTOR_POOL_CREATE_INFO, maxSets = sets, poolSizeCount = 1, pPoolSizes = *sizes};
    result := vkCreateDescriptorPool(renderer.device, *info, null, output);
    return ifx result == .SUCCESS then "" else creation_failure("shader descriptor pool creation", result, output);
}

allocate_set :: (pool: VkDescriptorPool, set_layout: VkDescriptorSetLayout) -> VkDescriptorSet, error: string {
    layouts := set_layout;
    set: VkDescriptorSet;
    info: VkDescriptorSetAllocateInfo = .{
        sType = .DESCRIPTOR_SET_ALLOCATE_INFO, descriptorPool = pool, descriptorSetCount = 1, pSetLayouts = *layouts
    };
    result := vkAllocateDescriptorSets(renderer.device, *info, *set);
    if result != .SUCCESS return null, failure("shader descriptor allocation", result);
    return set, "";
}

texture_set :: (shader: *Native_Shader, batch: Batch, draws: Shader_Draws) -> VkDescriptorSet, error: string {
    set, error := allocate_set(renderer.shader_resources.texture_pool, renderer.shader_resources.texture_layout);
    if error return null, error;
    images: [SHADER_TEXTURES] VkDescriptorImageInfo;
    writes: [SHADER_TEXTURES] VkWriteDescriptorSet;
    textures := textures_of_setup(draws, batch.shader_setup);
    for textures {
        texture, sampling := shown_picture(shader, it_index, it, batch);
        images[it_index] = .{
            sampler = renderer.mesh_samplers.samplers[mesh_sampler_index(sampling)],
            imageView = texture.view, imageLayout = .SHADER_READ_ONLY_OPTIMAL
        };
        writes[it_index] = .{
            sType = .WRITE_DESCRIPTOR_SET, dstSet = set, dstBinding = xx it_index, descriptorCount = 1,
            descriptorType = .COMBINED_IMAGE_SAMPLER, pImageInfo = *images[it_index]
        };
    }
    vkUpdateDescriptorSets(renderer.device, xx textures.count, writes.data, 0, null);
    return set, "";
}

shown_picture :: (shader: *Native_Shader, place: s64, chosen: Shader_Texture, batch: Batch) -> *Texture_Image, Sampling {
    if !chosen.picture_id && shader.facts.cubes[place] return *renderer.black_cube, .{};
    picture_id, sampling := chosen.picture_id, chosen.sampling;
    if !picture_id picture_id, sampling = batch.texture_id, batch.sampling;
    texture := ifx picture_id then find_texture(picture_id, queued = true) else *renderer.solid_texture;
    if !renderer.linear_filtering || texture.format == renderer.depth_format sampling.filter = .POINT;
    return texture, sampling;
}

shader_pipeline :: (shader: *Native_Shader, batch: Batch) -> *VkPipeline {
    output := find_texture(batch.output_id, queued = true);
    key := Shader_Pipeline_Key.{
        blend = batch.blend, format = ifx output then output.format else renderer.target.format, depth = batch.depth, lines = batch.lines,
        mesh = batch.mesh, instanced = batch.instanced, mesh_arrays = batch.mesh_arrays, edges = batch.edges, sampled = samples_of(batch) != ._1_BIT
    };
    for * shader.pipelines if !memcmp(*it.key, *key, size_of(Shader_Pipeline_Key)) return *it.pipeline;
    if !shader.pipelines.data shader.pipelines.allocator = context.default_allocator;
    added := array_add(*shader.pipelines);
    added.key = key;
    return *added.pipeline;
}

Filled_Input :: struct {
    binding: u32;
    format: VkFormat;
    offset: s64;
    locations: u32;
}

FILLED_INPUTS :: Filled_Input.[
    .{SHADER_VERTEX_PLACE, .R32G32B32_SFLOAT, offset_of(Shader_Vertex, "position"), 1},
    .{SHADER_VERTEX_PLACE, .R32G32_SFLOAT, offset_of(Shader_Vertex, "texcoord"), 1},
    .{SHADER_VERTEX_PLACE, .R32G32B32_SFLOAT, offset_of(Shader_Vertex, "normal"), 1},
    .{SHADER_VERTEX_PLACE, .R8G8B8A8_UNORM, offset_of(Shader_Vertex, "color"), 1},
    .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, offset_of(Constant_Inputs, "identity"), 4},
    .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, offset_of(Constant_Inputs, "white"), 1}
];
#assert FILLED_INPUTS.count == SHADER_INPUTS;

Array_Input :: struct {
    array: renderer_types.MeshBuffer;
    using filled: Filled_Input;
    missing: s64;
}

ARRAY_INPUTS :: Array_Input.[
    .{.POSITION,    .{SHADER_MESH_PLACE,     .R32G32B32_SFLOAT, 0, 1}, offset_of(Constant_Inputs, "nothing")},
    .{.TEXCOORD,    .{SHADER_MESH_PLACE,     .R32G32_SFLOAT, size_of([3] float32), 1}, offset_of(Constant_Inputs, "zero")},
    .{.NORMAL,      .{SHADER_MESH_PLACE + 1, .R32G32B32_SFLOAT, 0, 1}, offset_of(Constant_Inputs, "forward")},
    .{.COLOR,       .{SHADER_MESH_PLACE + 2, .R8G8B8A8_UNORM, 0, 1}, offset_of(Constant_Inputs, "white")},
    .{.TANGENT,     .{SHADER_MESH_PLACE + 3, .R32G32B32A32_SFLOAT, 0, 1}, offset_of(Constant_Inputs, "along_x")},
    .{.TEXCOORD2,   .{SHADER_MESH_PLACE + 4, .R32G32_SFLOAT, 0, 1}, offset_of(Constant_Inputs, "zero")},
    .{.BONEINDICES, .{SHADER_MESH_PLACE + 5, .R32G32B32A32_SFLOAT, 0, 1}, offset_of(Constant_Inputs, "zero")},
    .{.BONEWEIGHTS, .{SHADER_MESH_PLACE + 6, .R32G32B32A32_SFLOAT, 0, 1}, offset_of(Constant_Inputs, "zero")}
];

COPY_INPUTS :: Filled_Input.[
    .{SHADER_COPIES_PLACE, .R32G32B32A32_SFLOAT, offset_of(Shader_Instance, "transform"), 4},
    .{SHADER_COPIES_PLACE, .R8G8B8A8_UNORM, offset_of(Shader_Instance, "tint"), 1}
];
#assert ARRAY_INPUTS.count + COPY_INPUTS.count == SHADER_INPUTS;

INPUT_BINDINGS :: VkVertexInputBindingDescription.[
    .{SHADER_VERTEX_PLACE, size_of(Shader_Vertex), .VERTEX},
    .{CONSTANT_PLACE, 0, .INSTANCE},
    .{SHADER_MESH_PLACE, MESH_VERTEX_BYTES, .VERTEX},
    .{SHADER_MESH_PLACE + 1, size_of([3] float32), .VERTEX},
    .{SHADER_MESH_PLACE + 2, size_of([4] u8), .VERTEX},
    .{SHADER_MESH_PLACE + 3, size_of([4] float32), .VERTEX},
    .{SHADER_MESH_PLACE + 4, size_of([2] float32), .VERTEX},
    .{SHADER_MESH_PLACE + 5, size_of([4] float32), .VERTEX},
    .{SHADER_MESH_PLACE + 6, size_of([4] float32), .VERTEX},
    .{SHADER_COPIES_PLACE, size_of(Shader_Instance), .INSTANCE}
];

filled_input :: (input: s64, batch: Batch) -> Filled_Input {
    if !batch.mesh return FILLED_INPUTS[input];
    if input >= ARRAY_INPUTS.count return ifx batch.instanced then COPY_INPUTS[input - ARRAY_INPUTS.count] else FILLED_INPUTS[input];
    using source := ARRAY_INPUTS[input];
    return ifx batch.mesh_arrays & array_bit(array) then filled else .{CONSTANT_PLACE, .R32G32B32A32_SFLOAT, missing, 1};
}

create_shader_pipeline :: (pipeline: *VkPipeline, shader: *Native_Shader, batch: Batch) -> error: string {
    entry := temp_c_string("main");
    stages: [SHADER_STAGES] VkPipelineShaderStageCreateInfo = .[
        .{sType = .PIPELINE_SHADER_STAGE_CREATE_INFO, stage = .VERTEX_BIT, module = shader.vertex, pName = entry},
        .{sType = .PIPELINE_SHADER_STAGE_CREATE_INFO, stage = .FRAGMENT_BIT, module = shader.fragment, pName = entry}
    ];
    bindings := INPUT_BINDINGS;
    attributes: [..] VkVertexInputAttributeDescription;
    attributes.allocator = temp;
    for place: shader.facts.input_places if place >= 0 {
        filled := filled_input(it_index, batch);
        for 0..cast(s64) filled.locations - 1 {
            array_add(*attributes, .{location = xx (place + it), binding = filled.binding, format = filled.format,
                                     offset = xx (filled.offset + it * size_of([4] float32))});
        }
    }
    input: VkPipelineVertexInputStateCreateInfo = .{
        sType = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
        vertexBindingDescriptionCount = bindings.count, pVertexBindingDescriptions = bindings.data,
        vertexAttributeDescriptionCount = xx attributes.count, pVertexAttributeDescriptions = attributes.data
    };
    assembly: VkPipelineInputAssemblyStateCreateInfo = .{
        sType = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO, topology = ifx batch.lines then .LINE_LIST else .TRIANGLE_LIST
    };
    dynamic_states: [2] VkDynamicState = .[.VIEWPORT, .SCISSOR];
    dynamic: VkPipelineDynamicStateCreateInfo = .{
        sType = .PIPELINE_DYNAMIC_STATE_CREATE_INFO, dynamicStateCount = dynamic_states.count, pDynamicStates = dynamic_states.data
    };
    view: VkPipelineViewportStateCreateInfo = .{
        sType = .PIPELINE_VIEWPORT_STATE_CREATE_INFO, viewportCount = 1, scissorCount = 1
    };
    raster: VkPipelineRasterizationStateCreateInfo = .{
        sType = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO, polygonMode = ifx batch.edges then .LINE else .FILL, frontFace = .COUNTER_CLOCKWISE,
        cullMode = ifx batch.depth then .BACK_BIT else 0, lineWidth = 1
    };
    sampling := multisampling(batch);
    attachment := blend_attachment(batch.blend);
    blend: VkPipelineColorBlendStateCreateInfo = .{
        sType = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, attachmentCount = 1, pAttachments = *attachment
    };
    tests: VkPipelineDepthStencilStateCreateInfo = .{
        sType = .PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO, depthTestEnable = VK_TRUE,
        depthWriteEnable = VK_TRUE, depthCompareOp = .LESS_OR_EQUAL
    };
    passes := ifx batch.output_id then passes_of(find_texture(batch.output_id, queued = true)) else *renderer.target.passes;
    info: VkGraphicsPipelineCreateInfo = .{
        sType = .GRAPHICS_PIPELINE_CREATE_INFO, stageCount = stages.count, pStages = stages.data,
        pVertexInputState = *input, pInputAssemblyState = *assembly, pViewportState = *view,
        pRasterizationState = *raster, pMultisampleState = *sampling, pColorBlendState = *blend,
        pDepthStencilState = ifx batch.depth then *tests else null,
        pDynamicState = *dynamic, layout = renderer.shader_resources.layout,
        renderPass = ifx batch.depth then passes.clear_depth else passes.clear
    };
    result := vkCreateGraphicsPipelines(renderer.device, null, 1, *info, null, pipeline);
    return ifx result == .SUCCESS then "" else creation_failure("shader pipeline creation", result, pipeline);
}
