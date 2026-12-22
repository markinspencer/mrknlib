create_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                   width: s32, height: s32, pixels: [] u8, stride: s64) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Texture dimensions must be positive.";
    row := cast(s64) width * 4;
    pitch := ifx stride == 0 then row else stride;
    if pitch < row return 0, "Texture stride must be zero or at least four bytes per pixel.";
    if !pixels.data || pixels.count < row || (pixels.count - row) / pitch < height - 1 {
        return 0, "Texture data must contain every row of RGBA8 pixels.";
    }
    return allocate_texture(window, drawable_width, drawable_height, width, height, pixels, pitch);
}

create_render_target :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                         width: s32, height: s32) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Render target dimensions must be positive.";
    return allocate_texture(window, drawable_width, drawable_height, width, height, .{}, 0);
}

texture_size :: (id: u64) -> s32, s32, bool {
    texture := find_texture(id);
    if !texture return 0, 0, false;
    return xx texture.width, xx texture.height, texture.initialized || texture.queued_id != 0;
}

is_render_target :: (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.view.ptr != 0;
}

queue_texture :: (id: u64) {
    texture := find_texture(id);
    if texture texture.queued_id = id;
}

discard_draws :: () {
    for *texture: renderer.images.textures {
        if !texture.queued_id continue;
        texture.queued_id = 0;
        if !texture.id && renderer.work == .IDLE destroy_texture(texture);
    }
}

release_texture :: (id: u64) -> bool {
    texture := find_texture(id);
    if !texture return false;
    texture.id = 0;
    if !texture.queued_id && renderer.work == .IDLE destroy_texture(texture);
    return true;
}

read_texture :: (id: u64, pixels: [] u8) -> bool, string {
    texture := find_texture(id);
    if !texture return false, "Invalid or released texture.";
    if !texture.initialized return false, "The render target has no submitted contents.";
    row := cast(s64) texture.width * 4;
    if !pixels.data || pixels.count < row * texture.height return false, "Texture readback buffer is too short.";
    error := wait_for_frame();
    if error return false, shutdown_after_error(error);
    error = transfer_texture(texture, .READBACK, pixels, row);
    if error && renderer.retiring return false, shutdown_after_error(error);
    return !error, error;
}

#scope_module

Texture_Image :: struct {
    id, queued_id: u64;
    width, height: u32;
    initialized: bool;
    image: *ID3D12Resource;
    rtv: *ID3D12DescriptorHeap;
    view: D3D12_CPU_DESCRIPTOR_HANDLE;
    binding: D3D12_GPU_DESCRIPTOR_HANDLE;
}

Images :: struct {
    textures: [..] Texture_Image;
    heap: *ID3D12DescriptorHeap;
    capacity: u32;
    staging: *ID3D12Resource;
}

find_texture :: (id: u64, queued := false) -> *Texture_Image {
    if !id || renderer.retiring return null;
    for *texture: renderer.images.textures {
        key := ifx queued then texture.queued_id else texture.id;
        if key == id return texture;
    }
    return null;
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
    for *texture: textures destroy_texture(texture);
    array_free(textures);
}

prepare_bindings :: () -> string {
    using renderer.images;
    count: u32;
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
    for *texture: textures {
        if !texture.queued_id continue;
        ID3D12Device_CreateShaderResourceView(renderer.device, texture.image, null, cpu);
        texture.binding = gpu;
        cpu.ptr += stride;
        gpu.ptr += stride;
    }
    return "";
}

create_buffer :: (size: u64, heap: D3D12_HEAP_TYPE) -> *ID3D12Resource, string {
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .BUFFER, Width = size, Height = 1, DepthOrArraySize = 1, MipLevels = 1,
        SampleDesc = .{Count = 1}, Layout = .ROW_MAJOR
    };
    state: D3D12_RESOURCE_STATES = ifx heap == .UPLOAD then .GENERIC_READ else .COPY_DEST;
    return create_resource(heap, *desc, state);
}

last_texture_id: u64;

destroy_texture :: (texture: *Texture_Image) {
    release(texture.rtv);
    release(texture.image);
    texture.* = .{};
}

texture_slot :: () -> *Texture_Image {
    using renderer.images;
    for *texture: textures if !texture.image return texture;
    if !textures.data textures.allocator = context.default_allocator;
    return array_add(*textures);
}

allocate_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                     width: s32, height: s32, pixels: [] u8, pitch: s64) -> u64, string {
    if last_texture_id == 0xffffffffffffffff return 0, "No more texture IDs are available.";
    if width > D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION || height > D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION {
        return 0, "RGBA8 texture exceeds Direct3D 12 device limits.";
    }
    if renderer.retiring {
        reason := shutdown();
        if reason return 0, reason;
    }
    error: string;
    if !renderer.device {
        error = prepare_frame(window, xx max(1, drawable_width), xx max(1, drawable_height));
    } else {
        error = wait_for_frame();
    }
    if error return 0, shutdown_after_error(error);

    texture := texture_slot();
    texture.width = xx width;
    texture.height = xx height;
    error = create_texture_image(texture, renderable = !pixels.count);
    if !error && pixels.count error = transfer_texture(texture, .UPLOAD, pixels, pitch);
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_texture(texture);
        return 0, error;
    }
    last_texture_id += 1;
    texture.id = last_texture_id;
    texture.initialized = pixels.count != 0;
    return texture.id, "";
}

create_resource :: (heap: D3D12_HEAP_TYPE, desc: *D3D12_RESOURCE_DESC,
                    state: D3D12_RESOURCE_STATES) -> *ID3D12Resource, string {
    properties: D3D12_HEAP_PROPERTIES = .{Type = heap, CreationNodeMask = 1, VisibleNodeMask = 1};
    iid := #run guid_from_text(ID3D12Resource_UUID);
    resource: *ID3D12Resource;
    hr := ID3D12Device_CreateCommittedResource(renderer.device, *properties, .NONE, desc, state, null, *iid, xx *resource);
    if hr < 0 return null, failure("CreateCommittedResource", hr);
    return resource, "";
}

create_texture_image :: (texture: *Texture_Image, renderable: bool) -> string {
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .TEXTURE2D, Width = texture.width, Height = texture.height,
        DepthOrArraySize = 1, MipLevels = 1, Format = FORMAT, SampleDesc = .{Count = 1}
    };
    state: D3D12_RESOURCE_STATES = .COPY_DEST;
    if renderable {
        desc.Flags = .ALLOW_RENDER_TARGET;
        state = .PIXEL_SHADER_RESOURCE;
    }
    error: string;
    texture.image, error = create_resource(.DEFAULT, *desc, state);
    if error || !renderable return error;

    view_desc: D3D12_DESCRIPTOR_HEAP_DESC = .{Type = .RTV, NumDescriptors = 1};
    iid := #run guid_from_text(ID3D12DescriptorHeap_UUID);
    hr := ID3D12Device_CreateDescriptorHeap(renderer.device, *view_desc, *iid, xx *texture.rtv);
    if hr < 0 return failure("CreateDescriptorHeap for render target", hr);
    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(texture.rtv, *texture.view);
    ID3D12Device_CreateRenderTargetView(renderer.device, texture.image, null, texture.view);
    return "";
}

transfer_texture :: (texture: *Texture_Image, heap: D3D12_HEAP_TYPE, pixels: [] u8, stride: s64) -> string {
    desc: D3D12_RESOURCE_DESC;
    ID3D12Resource_GetDesc(texture.image, *desc);
    copy: D3D12_TEXTURE_COPY_LOCATION = .{Type = .PLACED_FOOTPRINT};
    size: u64;
    ID3D12Device_GetCopyableFootprints(renderer.device, *desc, 0, 1, 0, *copy.PlacedFootprint, null, null, *size);
    if size == 0xffffffffffffffff return "Invalid Direct3D 12 texture layout.";
    buffer, error := create_buffer(size, heap);
    if error return error;
    defer {
        if renderer.work == .IDLE release(buffer);
        else renderer.images.staging = buffer;
    }
    copy.pResource = buffer;
    row := cast(s64) texture.width * 4;
    pitch := cast(s64) copy.PlacedFootprint.Footprint.RowPitch;
    mapped: *u8;
    empty: D3D12_RANGE;
    if heap == .UPLOAD {
        hr := ID3D12Resource_Map(buffer, 0, *empty, xx *mapped);
        if hr < 0 return failure("Map texture upload", hr);
        for y: 0..cast(s64) texture.height - 1 memcpy(mapped + y * pitch, pixels.data + y * stride, row);
        ID3D12Resource_Unmap(buffer, 0, null);
    }
    error = reset_commands();
    if !error {
        image: D3D12_TEXTURE_COPY_LOCATION = .{pResource = texture.image, Type = .SUBRESOURCE_INDEX};
        if heap == .UPLOAD {
            ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *image, 0, 0, 0, *copy, null);
            transition(texture.image, .COPY_DEST, .PIXEL_SHADER_RESOURCE);
        } else {
            transition(texture.image, .PIXEL_SHADER_RESOURCE, .COPY_SOURCE);
            ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *copy, 0, 0, 0, *image, null);
            transition(texture.image, .COPY_SOURCE, .PIXEL_SHADER_RESOURCE);
        }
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
        for y: 0..cast(s64) texture.height - 1 memcpy(pixels.data + y * stride, mapped + y * pitch, row);
        ID3D12Resource_Unmap(buffer, 0, *empty);
    }
    return "";
}
