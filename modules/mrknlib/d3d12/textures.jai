create_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                   width: s32, height: s32, pixels: [] u8, supplied_levels: s32 = 1,
                   format := PixelFormat.UNCOMPRESSED_R8G8B8A8) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Texture dimensions must be positive.";
    if !pixels.data || pixels.count < level_bytes(format, width, height) return 0, "Texture data must contain every row of pixels.";
    id, error := allocate_texture(window, drawable_width, drawable_height, width, height, pixels, supplied_levels, format);
    return id, error;
}

can_show_blocks :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                    format: PixelFormat, width: s32, height: s32) -> bool, error: string {
    error := prepare_resources(window, drawable_width, drawable_height);
    if error || native_format(format) == .UNKNOWN return false, error;
    edge := renderer_types.block_of(format).edge;
    if width % edge == 0 && height % edge == 0 return true, "";
    options: D3D12_FEATURE_DATA_D3D12_OPTIONS8;
    hr := ID3D12Device_CheckFeatureSupport(renderer.device, .D3D12_OPTIONS8, *options, size_of(type_of(options)));
    return hr >= 0 && options.UnalignedBlockTexturesSupported != 0, "";
}

fill_reserved_texture :: (id: u64, window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                          width: s32, height: s32, pixels: [] u8, only_alpha: bool) -> error: string {
    _, error := allocate_texture(window, drawable_width, drawable_height, width, height, pixels,
                                 format = ifx only_alpha then .UNCOMPRESSED_GRAYSCALE else .UNCOMPRESSED_R8G8B8A8, reserved_id = id);
    return error;
}

create_cubemap :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                   size: s32, sides: [] u8, supplied_levels: s32) -> u64, string {
    id, error := allocate_texture(window, drawable_width, drawable_height, size, size, sides, supplied_levels, layers = CUBE_LAYERS);
    return id, error;
}

create_render_target :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                         width: s32, height: s32, float := false) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Render target dimensions must be positive.";
    format := ifx float then PixelFormat.UNCOMPRESSED_R16G16B16A16 else .UNCOMPRESSED_R8G8B8A8;
    id, error := allocate_texture(window, drawable_width, drawable_height, width, height, .{}, format = format);
    return id, error;
}

prepare_depth :: (render_target_id: u64) -> error: string {
    if find_texture(render_target_id).has_depth return "";
    error := wait_for_frame();
    if error return shutdown_after_error(error);
    error = create_target_depth(render_target_id);
    if error && renderer.retiring return shutdown_after_error(error);
    return error;
}

texture_size :: inline (id: u64) -> s32, s32, bool, Sampling, opaque: bool {
    texture := find_texture(id);
    if !texture || texture.layers == CUBE_LAYERS return 0, 0, false, .{}, false;
    return xx texture.width, xx texture.height, texture.initialized || texture.queued_id != 0, texture.sampling, texture.opaque;
}

check_mesh_filter :: (id: u64) -> string {
    if find_texture(id).format == SHOWN_DEPTH return "A mesh can show the depth of a render texture with .POINT only.";
    return "";
}

can_draw_edges :: () -> bool {
    return true;
}

is_cubemap :: (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.layers == CUBE_LAYERS;
}

is_render_target :: inline (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && is_drawable(texture);
}

texture_format :: (id: u64) -> PixelFormat {
    texture := find_texture(id);
    return ifx texture then texture.pixel_format else .UNCOMPRESSED_R8G8B8A8;
}

has_only_alpha :: (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.format == ALPHA_FORMAT;
}

texture_sampling :: (id: u64, queued := false) -> Sampling {
    texture := find_texture(id, queued);
    return ifx texture then texture.sampling else .{};
}

set_texture_filter :: (id: u64, filter: TextureFilter) -> has_smaller_levels: bool {
    texture := find_texture(id);
    texture.sampling.filter = filter;
    texture.sampling.smaller_levels = texture.levels > 1;
    return texture.sampling.smaller_levels;
}

set_texture_wrap :: (id: u64, wrap: TextureWrap) {
    find_texture(id).sampling.wrap = wrap;
}

set_texture_sampling :: (id: u64, sampling: Sampling) {
    find_texture(id).sampling = sampling;
}

queue_texture :: inline (id: u64) -> picture_id: u64 {
    texture := find_texture(id);
    if !texture return 0;
    texture.queued_id = texture.picture_id;
    if texture.has_depth queue_depth(renderer_types.depth_id(id));
    return texture.picture_id;
}

queue_depth :: no_inline (id: u64) {
    queue_texture(id);
}

release_finished_textures :: (waiting: [] Batch, shaders: Shader_Draws, output_id: u64) {
    for *texture: renderer.images.textures {
        if !texture.queued_id continue;
        needed := belongs_to(texture, output_id);
        for waiting if !needed needed = it.texture_id == texture.queued_id || belongs_to(texture, it.output_id) || is_read_by_shader(texture, it, shaders);
        if !needed unqueue_texture(texture);
    }

    belongs_to :: (texture: *Texture_Image, output_id: u64) -> bool {
        return output_id && (texture.queued_id == output_id || texture.queued_id == renderer_types.depth_id(output_id));
    }
}

discard_draws :: () {
    discard_meshes();
    discard_shaders();
    for *texture: renderer.images.textures if texture.queued_id unqueue_texture(texture);
}

release_texture :: (id: u64) -> bool {
    texture := find_texture(id);
    if !texture return false;
    if texture.has_depth release_picture(find_texture(renderer_types.depth_id(id)));
    release_picture(texture);
    return true;
}

read_texture :: (id: u64, pixels: [] u8) -> bool, string {
    texture := find_texture(id);
    if !texture return false, "Invalid or released texture.";
    if !texture.initialized return false, "The render target has no submitted contents.";
    if !pixels.data || pixels.count < level_bytes(texture.pixel_format, texture.width, texture.height) {
        return false, "Texture readback buffer is too short.";
    }
    return read_picture(texture, pixels);
}

Pixel_Area :: struct {
    x, y, width, height: s32;
}

update_texture :: (id: u64, area: Pixel_Area, pixels: [] u8) -> bool, string {
    texture := find_texture(id);
    if !texture return false, "Invalid or released texture.";
    error := wait_for_frame();
    if error return false, shutdown_after_error(error);
    keeps_queued_picture := texture.queued_id && !is_drawable(texture);
    error = ifx keeps_queued_picture then change_a_copy(texture, area, pixels) else change_in_place(texture, area, pixels);
    if error && renderer.retiring error = shutdown_after_error(error);
    return !error, error;
}

generate_mipmaps :: (id: u64) -> levels: s32, error: string {
    texture := find_texture(id);
    if !texture return 0, "Invalid or released texture.";
    error := wait_for_frame();
    if error return 0, shutdown_after_error(error);
    count := mip_level_count(texture.width, texture.height);
    error = build_levels(texture, count);
    if error && renderer.retiring error = shutdown_after_error(error);
    return ifx error then 0 else xx count, error;
}

#scope_module

FLOAT_FORMAT :: DXGI_FORMAT.R16G16B16A16_FLOAT;
ALPHA_FORMAT :: DXGI_FORMAT.R8_UNORM;
SHOWN_DEPTH :: DXGI_FORMAT.R32_FLOAT;
WHITE_WITH_ALPHA :: #run component_mapping(.[ONE, ONE, ONE, 0]);
WITHOUT_ALPHA :: #run component_mapping(.[0, 1, 2, ONE]);
CUBE_LAYERS :: 6;
MOST_PICTURES :: D3D12_REQ_MIP_LEVELS * CUBE_LAYERS;

Texture_Image :: struct {
    id, picture_id, queued_id: u64;
    width, height: u32;
    levels, layers: u32 = 1;
    format: DXGI_FORMAT = FORMAT;
    pixel_format: PixelFormat = .UNCOMPRESSED_R8G8B8A8;
    initialized, opaque, has_depth: bool;
    sampling: Sampling;
    image: *ID3D12Resource;
    state: D3D12_RESOURCE_STATES;
    output_heap: *ID3D12DescriptorHeap;
    view: D3D12_CPU_DESCRIPTOR_HANDLE;
    binding: D3D12_GPU_DESCRIPTOR_HANDLE;
}

Images :: struct {
    textures: [..] Texture_Image;
    heap: *ID3D12DescriptorHeap;
    capacity: u32;
    staging: *ID3D12Resource;
    solid_texture, black_cube: Texture_Image;
}

find_texture :: inline (id: u64, queued := false) -> *Texture_Image {
    if !id || renderer.retiring return null;
    for *texture: renderer.images.textures {
        key := ifx queued then texture.queued_id else texture.id;
        if key == id return texture;
    }
    return null;
}

lost_textures :: (batches: [] Batch) -> error: string {
    for batch: batches {
        if batch.output_id && !find_texture(batch.output_id, queued = true) {
            return "Renderer reset before presentation. Recreate the render targets.";
        }
        if batch.texture_id && !find_texture(batch.texture_id, queued = true) {
            return "Renderer reset before presentation. Recreate the textures.";
        }
    }
    return "";
}

batch_texture :: (batch: Batch) -> *Texture_Image {
    if batch.mesh && !batch.texture_id return *renderer.images.solid_texture;
    return find_texture(batch.texture_id, queued = true);
}

draws_into_floats :: (batch: Batch) -> bool {
    return batch.output_id && find_texture(batch.output_id, queued = true).format == FLOAT_FORMAT;
}

Picture_Binding :: struct {
    texture, sampler: D3D12_GPU_DESCRIPTOR_HANDLE;
    sampling: [4] u32;
}
#assert size_of(Picture_Binding) == 32;

use_picture :: (bound: *Picture_Binding, texture: *Texture_Image, batch: Batch) {
    wanted := Picture_Binding.{texture = texture.binding, sampling = sampling_values(texture, batch)};
    if batch.smooth wanted.sampler = mesh_sampler(batch.sampling);
    if memcmp(bound, *wanted, size_of(Picture_Binding)) == 0 return;
    commands := renderer.commands;
    ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, SAMPLING, wanted.sampling.count, wanted.sampling.data, 0);
    ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, TEXTURE, wanted.texture);
    if batch.smooth ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, MESH_SAMPLER, wanted.sampler);
    bound.* = wanted;
}

sampling_values :: (texture: *Texture_Image, batch: Batch) -> [4] u32 {
    Stored_Alpha :: enum u32 { STRAIGHT; PREMULTIPLIED; PREMULTIPLIED_FLOAT; MASK; }
    stored := ifx texture.format == ALPHA_FORMAT then Stored_Alpha.MASK else .STRAIGHT;
    if is_drawable(texture) stored = ifx texture.format == FLOAT_FORMAT then .PREMULTIPLIED_FLOAT else .PREMULTIPLIED;
    using batch.sampling;
    return .[xx stored, xx filter, ifx outside then cast(u32) wrap + 1 else 0, xx smaller_levels];
}

move :: (picture: *$T, wanted: D3D12_RESOURCE_STATES) {
    if picture.state == wanted return;
    transition(picture.image, picture.state, wanted);
    picture.state = wanted;
}

read_picture :: (texture: *Texture_Image, pixels: [] u8) -> bool, string {
    error := wait_for_frame();
    if error return false, shutdown_after_error(error);
    level := packed_levels(texture, 1, pixels.data)[0];
    error = transfer_texture(texture, .READBACK, .{1, *level});
    if error && renderer.retiring error = shutdown_after_error(error);
    return !error, error;
}

collect_images :: () {
    using renderer.images;
    release(staging);
    staging = null;
    for *texture: textures if texture.image && !texture.id && !texture.queued_id destroy_texture(texture);
}

destroy_images :: () {
    using renderer.images;
    release(staging);
    release(heap);
    destroy_texture(*solid_texture);
    destroy_texture(*black_cube);
    for *texture: textures destroy_texture(texture);
    array_free(textures);
}

prepare_bindings :: () -> string {
    using renderer.images;
    count := cast(u32) (solid_texture.image != null) + cast(u32) (black_cube.image != null);
    for *texture: textures if texture.queued_id count += 1;
    if !count return "";
    if count > capacity {
        desc: D3D12_DESCRIPTOR_HEAP_DESC = .{Type = .CBV_SRV_UAV, NumDescriptors = count, Flags = .SHADER_VISIBLE};
        iid := #run guid_from_text(ID3D12DescriptorHeap_UUID);
        replacement: *ID3D12DescriptorHeap;
        hr := ID3D12Device_CreateDescriptorHeap(renderer.device, *desc, *iid, xx *replacement);
        if hr < 0 return failure("CreateDescriptorHeap for texture bindings", hr);
        release(heap);
        heap = replacement;
        capacity = count;
    }
    cpu: D3D12_CPU_DESCRIPTOR_HANDLE;
    gpu: D3D12_GPU_DESCRIPTOR_HANDLE;
    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(heap, *cpu);
    ID3D12DescriptorHeap_GetGPUDescriptorHandleForHeapStart(heap, *gpu);
    stride := ID3D12Device_GetDescriptorHandleIncrementSize(renderer.device, .CBV_SRV_UAV);
    if solid_texture.image bind_texture(*solid_texture, *cpu, *gpu, stride);
    if black_cube.image bind_texture(*black_cube, *cpu, *gpu, stride);
    for *texture: textures if texture.queued_id bind_texture(texture, *cpu, *gpu, stride);
    return "";
}

prepare_solid_texture :: () -> string {
    return prepare_single_color(*renderer.images.solid_texture, .[255, 255, 255, 255]);
}

prepare_black_cube :: () -> string {
    renderer.images.black_cube.layers = CUBE_LAYERS;
    return prepare_single_color(*renderer.images.black_cube, .[0, 0, 0, 255]);
}

prepare_single_color :: (texture: *Texture_Image, color: [4] u8) -> string {
    texture.width = 1;
    texture.height = 1;
    error := create_texture_image(texture, .SHOWN);
    pixel := color;
    sides: [CUBE_LAYERS] Mip_Level;
    for * sides it.* = .{pixel.data, 1, 1, pixel.count};
    if !error error = transfer_texture(texture, .UPLOAD, .{texture.layers, sides.data});
    if !error error = wait_for_frame();
    return error;
}

destroy_texture :: (texture: *Texture_Image) {
    release(texture.output_heap);
    release(texture.image);
    texture.* = .{};
}

Picture_Use :: enum { SHOWN; DRAWN_INTO; DEPTH; }

create_texture_image :: (texture: *Texture_Image, use: Picture_Use) -> string {
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .TEXTURE2D, Width = texture.width, Height = texture.height,
        DepthOrArraySize = xx texture.layers, MipLevels = xx texture.levels, Format = texture.format, SampleDesc = .{Count = 1}
    };
    farthest := farthest_depth();
    clear_value: *D3D12_CLEAR_VALUE;
    if #complete use == {
        case .SHOWN;
            texture.state = .COPY_DEST;
        case .DRAWN_INTO;
            texture.state = .PIXEL_SHADER_RESOURCE;
            desc.Flags = .ALLOW_RENDER_TARGET;
        case .DEPTH;
            texture.state = .DEPTH_WRITE;
            desc.Flags = .ALLOW_DEPTH_STENCIL;
            desc.Format = .R32_TYPELESS;
            clear_value = *farthest;
    }
    error: string;
    texture.image, error = create_resource(.DEFAULT, *desc, texture.state, clear_value);
    if error || use == .SHOWN return error;

    texture.output_heap, texture.view, error = create_output_heap(ifx use == .DEPTH then .DSV else .RTV);
    if error return error;
    depth_view := D3D12_DEPTH_STENCIL_VIEW_DESC.{Format = DEPTH_FORMAT, ViewDimension = .TEXTURE2D};
    if use == .DEPTH ID3D12Device_CreateDepthStencilView(renderer.device, texture.image, *depth_view, texture.view);
    else             ID3D12Device_CreateRenderTargetView(renderer.device, texture.image, null, texture.view);
    return "";
}

#scope_file

ONE :: cast(u32) D3D12_SHADER_COMPONENT_MAPPING.FORCE_VALUE_1;

component_mapping :: (sources: [4] u32) -> u32 {
    mapping: u32 = D3D12_SHADER_COMPONENT_MAPPING_ALWAYS_SET_BIT_AVOIDING_ZEROMEM_MISTAKES;
    for sources mapping |= it << cast(u32) (it_index * D3D12_SHADER_COMPONENT_MAPPING_SHIFT);
    return mapping;
}

is_drawable :: (texture: *Texture_Image) -> bool {
    return texture.view.ptr != 0 && texture.format != SHOWN_DEPTH;
}

pixel_bytes :: (texture: *Texture_Image) -> s64 {
    return renderer_types.block_of(texture.pixel_format).bytes;
}

level_bytes :: (format: PixelFormat, width: s64, height: s64) -> s64, row: s64 {
    block := renderer_types.block_of(format);
    row := renderer_types.blocks_across(block, width) * block.bytes;
    return row * renderer_types.blocks_across(block, height), row;
}

native_format :: (format: PixelFormat) -> DXGI_FORMAT {
    if format == {
        case .UNCOMPRESSED_R8G8B8A8;     return FORMAT;
        case .UNCOMPRESSED_GRAYSCALE;    return ALPHA_FORMAT;
        case .UNCOMPRESSED_R16G16B16A16; return FLOAT_FORMAT;
        case .COMPRESSED_DXT1_RGB;       #through;
        case .COMPRESSED_DXT1_RGBA;      return .BC1_UNORM;
        case .COMPRESSED_DXT3_RGBA;      return .BC2_UNORM;
        case .COMPRESSED_DXT5_RGBA;      return .BC3_UNORM;
    }
    return .UNKNOWN;
}

packed_levels :: (texture: *Texture_Image, count: u32, pixels: *u8) -> [MOST_PICTURES] Mip_Level, bytes: s64 {
    pictures: [MOST_PICTURES] Mip_Level;
    width, height: s64 = texture.width, texture.height;
    bytes: s64;
    for level: 0..count - 1 {
        for layer: 0..texture.layers - 1 {
            picture := *pictures[layer * count + level];
            size, row := level_bytes(texture.pixel_format, width, height);
            picture.* = .{pixels + bytes, width, height, row};
            bytes += size;
        }
        width = max(1, width >> 1);
        height = max(1, height >> 1);
    }
    return pictures, bytes;
}

unqueue_texture :: (texture: *Texture_Image) {
    texture.queued_id = 0;
    if !texture.id && renderer.work == .IDLE destroy_texture(texture);
}

release_picture :: (texture: *Texture_Image) {
    texture.id = 0;
    if !texture.queued_id && renderer.work == .IDLE destroy_texture(texture);
}

create_target_depth :: (render_target_id: u64) -> error: string {
    depth := texture_slot();
    target := find_texture(render_target_id);
    depth.format = SHOWN_DEPTH;
    depth.width = target.width;
    depth.height = target.height;
    error := create_texture_image(depth, .DEPTH);
    if !error error = fill_depth(depth);
    if error {
        if !renderer.retiring destroy_texture(depth);
        return error;
    }
    depth.id = renderer_types.depth_id(render_target_id);
    depth.picture_id = depth.id;
    if target.queued_id depth.queued_id = depth.id;
    depth.initialized = true;
    target.has_depth = true;
    return "";
}

fill_depth :: (depth: *Texture_Image) -> error: string {
    error := reset_commands();
    if error return error;
    ID3D12GraphicsCommandList_ClearDepthStencilView(renderer.commands, depth.view, .DEPTH, 1, 0, 0, null);
    move(depth, .PIXEL_SHADER_RESOURCE);
    error = submit_commands();
    if !error error = signal_frame();
    if error renderer.retiring = true;
    return error;
}

texture_slot :: () -> *Texture_Image {
    using renderer.images;
    for *texture: textures if !texture.image return texture;
    if !textures.data textures.allocator = context.default_allocator;
    return array_add(*textures);
}

bind_texture :: (texture: *Texture_Image, cpu: *D3D12_CPU_DESCRIPTOR_HANDLE, gpu: *D3D12_GPU_DESCRIPTOR_HANDLE, stride: u32) {
    desc: D3D12_SHADER_RESOURCE_VIEW_DESC = .{
        Format = texture.format, ViewDimension = .TEXTURE2D, Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING
    };
    if texture.format == ALPHA_FORMAT desc.Shader4ComponentMapping = WHITE_WITH_ALPHA;
    if texture.pixel_format == .COMPRESSED_DXT1_RGB desc.Shader4ComponentMapping = WITHOUT_ALPHA;
    if texture.layers == CUBE_LAYERS {
        desc.ViewDimension = .TEXTURECUBE;
        desc.TextureCube.MipLevels = texture.levels;
    } else {
        desc.Texture2D.MipLevels = texture.levels;
    }
    ID3D12Device_CreateShaderResourceView(renderer.device, texture.image, *desc, cpu.*);
    texture.binding = gpu.*;
    cpu.ptr += stride;
    gpu.ptr += stride;
}

allocate_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32, width: s32, height: s32,
                     pixels: [] u8, supplied_levels: s32 = 1, format := PixelFormat.UNCOMPRESSED_R8G8B8A8, layers: u32 = 1, reserved_id: u64 = 0) -> u64, string {
    if width > D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION || height > D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION {
        return 0, "The texture dimensions exceed Direct3D 12 device limits.";
    }
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return 0, error;

    texture := texture_slot();
    texture.width = xx width;
    texture.height = xx height;
    texture.pixel_format = format;
    texture.format = native_format(format);
    texture.layers = layers;
    texture.levels = xx supplied_levels;
    error = create_texture_image(texture, ifx pixels.count then .SHOWN else .DRAWN_INTO);
    if !error && pixels.count {
        pictures := packed_levels(texture, texture.levels, pixels.data);
        error = transfer_texture(texture, .UPLOAD, .{texture.levels * layers, pictures.data});
    }
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_texture(texture);
        return 0, error;
    }
    TEXTURE_AND_DEPTH :: 2;
    texture.id = ifx reserved_id then reserved_id else renderer_types.take_ids(ifx pixels.count then 1 else TEXTURE_AND_DEPTH);
    texture.picture_id = texture.id;
    texture.opaque = pixels.count && all_opaque(pixels, format);
    texture.initialized = pixels.count != 0;
    return texture.id, "";
}

change_in_place :: (texture: *Texture_Image, area: Pixel_Area, pixels: [] u8) -> string {
    changed := Mip_Level.{pixels.data, area.width, area.height, area.width * pixel_bytes(texture)};
    error := transfer_texture(texture, .UPLOAD, .{1, *changed}, xx area.x, xx area.y);
    if error return error;
    texture.initialized = true;
    texture.opaque &= all_opaque(pixels, texture.pixel_format);
    return "";
}

change_a_copy :: (texture: *Texture_Image, area: Pixel_Area, pixels: [] u8) -> string {
    levels, data := allocate_levels(texture, texture.levels);
    if !data return NO_MEMORY;
    defer free(data);
    error := transfer_texture(texture, .READBACK, .{texture.levels, levels.data});
    if error return error;
    pixel := pixel_bytes(texture);
    row := area.width * pixel;
    for y: 0..cast(s64) area.height - 1 {
        memcpy(data + (area.y + y) * levels[0].stride + area.x * pixel, pixels.data + y * row, row);
    }
    return replace_picture(texture, array_view(levels, 0, texture.levels));
}

build_levels :: (texture: *Texture_Image, count: u32) -> string {
    levels, data := allocate_levels(texture, count);
    if !data return NO_MEMORY;
    defer free(data);
    error := transfer_texture(texture, .READBACK, .{1, levels.data});
    if error return error;
    for 1..cast(s64) count - 1 {
        if texture.format == FLOAT_FORMAT build_float_mip_level(levels[it - 1], levels[it]);
        else build_mip_level(levels[it - 1], levels[it], pixel_bytes(texture));
    }
    return replace_picture(texture, .{count, levels.data});
}

NO_MEMORY :: "Could not allocate memory for the texture pixels.";

allocate_levels :: (texture: *Texture_Image, count: u32) -> [MOST_PICTURES] Mip_Level, *u8 {
    levels, bytes := packed_levels(texture, count, null);
    data := cast(*u8) alloc(bytes);
    if data for * array_view(levels, 0, count * texture.layers) it.pixels = data + cast(s64) it.pixels;
    return levels, data;
}

replace_picture :: (texture: *Texture_Image, levels: [] Mip_Level) -> string {
    previous := texture.*;
    renderable := is_drawable(texture);
    replacement := texture_slot();
    replacement.format = previous.format;
    replacement.pixel_format = previous.pixel_format;
    replacement.sampling = previous.sampling;
    replacement.width = previous.width;
    replacement.height = previous.height;
    replacement.levels = xx levels.count;
    replacement.has_depth = previous.has_depth;
    error := create_texture_image(replacement, ifx renderable then .DRAWN_INTO else .SHOWN);
    if !error error = transfer_texture(replacement, .UPLOAD, levels);
    if error {
        if !renderer.retiring destroy_texture(replacement);
        return error;
    }
    if renderable {
        replacement.picture_id = previous.id;
        replacement.queued_id = previous.queued_id;
        find_texture(previous.id).queued_id = 0;
    } else {
        replacement.picture_id = renderer_types.take_ids();
    }
    release_picture(find_texture(previous.id));
    replacement.id = previous.id;
    replacement.initialized = true;
    replacement.opaque = !renderable && all_opaque(levels, previous.pixel_format);
    return "";
}

all_opaque :: (levels: [] Mip_Level, format: PixelFormat) -> bool {
    for levels if !all_opaque(.{it.stride * it.height, it.pixels}, format) return false;
    return true;
}

transfer_texture :: (texture: *Texture_Image, heap: D3D12_HEAP_TYPE, levels: [] Mip_Level,
                     x: u32 = 0, y: u32 = 0) -> string {
    desc: D3D12_RESOURCE_DESC;
    ID3D12Resource_GetDesc(texture.image, *desc);
    desc.Width = xx levels[0].width;
    desc.Height = xx levels[0].height;
    desc.MipLevels = xx (levels.count / texture.layers);
    layouts: [MOST_PICTURES] D3D12_PLACED_SUBRESOURCE_FOOTPRINT;
    rows: [MOST_PICTURES] u32;
    size: u64;
    ID3D12Device_GetCopyableFootprints(renderer.device, *desc, 0, xx levels.count, 0, layouts.data, rows.data, null, *size);
    if size == 0xffffffffffffffff return "Invalid Direct3D 12 texture layout.";
    buffer, error := create_buffer(size, heap);
    if error return error;
    defer {
        if renderer.work == .IDLE release(buffer);
        else renderer.images.staging = buffer;
    }
    mapped: *u8;
    empty: D3D12_RANGE;
    if heap == .UPLOAD {
        hr := ID3D12Resource_Map(buffer, 0, *empty, xx *mapped);
        if hr < 0 return failure("Map texture upload", hr);
        for level, index: levels {
            layout := *layouts[index];
            target := mapped + cast(s64) layout.Offset;
            for row: 0..cast(s64) rows[index] - 1 memcpy(target + row * layout.Footprint.RowPitch, level.pixels + row * level.stride, level.stride);
        }
        ID3D12Resource_Unmap(buffer, 0, null);
    }
    error = reset_commands();
    if !error {
        image: D3D12_TEXTURE_COPY_LOCATION = .{pResource = texture.image, Type = .SUBRESOURCE_INDEX};
        copy: D3D12_TEXTURE_COPY_LOCATION = .{pResource = buffer, Type = .PLACED_FOOTPRINT};
        move(texture, ifx heap == .UPLOAD then .COPY_DEST else .COPY_SOURCE);
        for 0..levels.count - 1 {
            image.SubresourceIndex = xx it;
            copy.PlacedFootprint = layouts[it];
            if heap == .UPLOAD ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *image, x, y, 0, *copy, null);
            else               ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *copy, 0, 0, 0, *image, null);
        }
        move(texture, .PIXEL_SHADER_RESOURCE);
        error = submit_commands();
    }
    if !error error = signal_frame();
    if !error && heap == .READBACK error = wait_for_frame();
    if error {
        renderer.retiring = true;
        return error;
    }
    if heap == .READBACK {
        hr := ID3D12Resource_Map(buffer, 0, null, xx *mapped);
        if hr < 0 return failure("Map texture readback", hr);
        for level, index: levels {
            layout := *layouts[index];
            source := mapped + cast(s64) layout.Offset;
            for row: 0..cast(s64) rows[index] - 1 memcpy(level.pixels + row * level.stride, source + row * layout.Footprint.RowPitch, level.stride);
        }
        ID3D12Resource_Unmap(buffer, 0, *empty);
    }
    return "";
}

#import "Basic";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";
renderer_types :: #import "mrknlib/renderer_types";
PixelFormat :: renderer_types.PixelFormat;
