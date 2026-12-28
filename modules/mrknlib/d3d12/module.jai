#load "../draw_data.jai";
#load "pipelines.jai";

present :: (window: *SDL.SDL_Window, width: s32, height: s32, rgba: [4] u8,
            rectangles: [] Rectangle = .{}, batches: [] Batch = .{}, triangles: [] Triangle = .{},
            meshes: [] Mesh_Draw = .{}, instances: [] Mesh_Data = .{},
            lit_instances: [] Lit_Mesh_Data = .{}, shaders: Shader_Draws = .{}, squares: [] Square = .{}) -> bool, string, s64 {
    if renderer.retiring {
        error := shutdown();
        if error return false, error, 0;
    }
    lost := lost_meshes(meshes);
    if !lost lost = lost_textures(batches);
    if lost return false, lost, 0;
    if width <= 0 || height <= 0 return false, "", 0;
    error := prepare_frame(window, xx width, xx height);
    needs_depth := triangles.count != 0 || meshes.count != 0;
    if !error && needs_depth && !renderer.depth.image error = create_depth_buffer();
    if error return false, shutdown_after_error(error), 0;
    lists := Drawing_Lists.{rectangles, triangles, meshes, instances, lit_instances, squares, batches};
    views, reason, harmless := prepare_drawings(lists);
    if reason return false, ifx harmless then reason else shutdown_after_error(reason), 0;
    native_draws: s64;
    presented: bool;
    presented, error = draw(rgba, lists, *views, *native_draws);
    if error error = shutdown_after_error(error);
    return presented, error, native_draws;
}

draw_targets :: (rectangles: [] Rectangle, batches: [] Batch, triangles: [] Triangle, meshes: [] Mesh_Draw,
                 instances: [] Mesh_Data, lit_instances: [] Lit_Mesh_Data, shaders: Shader_Draws, squares: [] Square) -> error: string, native_draws: s64 {
    lost := lost_textures(batches);
    if lost return lost, 0;
    error := wait_for_frame();
    if error return shutdown_after_error(error), 0;
    lists := Drawing_Lists.{rectangles, triangles, meshes, instances, lit_instances, squares, batches};
    views, reason, harmless := prepare_drawings(lists);
    if reason return ifx harmless then reason else shutdown_after_error(reason), 0;
    native_draws: s64;
    error = reset_commands();
    if !error {
        open: Open_Output;
        record_batches(lists, *views, *open, *native_draws);
        close_output(*open);
        error = submit_commands();
    }
    if !error error = signal_frame();
    if error error = shutdown_after_error(error);
    return error, native_draws;
}

renderer_info :: () -> renderer_types.RendererInfo {
    using renderer;
    if !swapchain || retiring return .{backend = .D3D12};
    return .{backend = .D3D12, active = true, device_name = to_string(adapter_name),
             format = swapchain_format, width = width, height = height};
}

shutdown :: () -> string {
    using renderer;
    error := wait_for_frame();
    if error {
        if ID3D12Device_GetDeviceRemovedReason(device) >= 0 {
            retiring = true;
            return tprint("% Direct3D 12 shutdown deferred. Retry drawing or close_window().", error);
        }
        logging.report_error("%", error);
    }
    release(commands);
    release(allocator);
    release_buffers();
    destroy_images();
    destroy_meshes();
    release(vertices);
    destroy_pipelines();
    release(heap);
    release(swapchain);
    completed := ifx fence then ID3D12Fence_GetCompletedValue(fence) else 0;
    release(fence);
    release(queue);
    report_messages();
    release(messages);
    if device {
        references := Win.IUnknown_Release(xx device);
        if diagnostics print("Direct3D 12 shutdown fence %/%, device references %\n", completed, submitted, references);
    }
    renderer = .{};
    return "";
}

create_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                   width: s32, height: s32, pixels: [] u8, supplied_levels: s32 = 1) -> u64, string {
    if width <= 0 || height <= 0 return 0, "Texture dimensions must be positive.";
    row := cast(s64) width * 4;
    if !pixels.data || pixels.count < row * height return 0, "Texture data must contain every row of RGBA8 pixels.";
    return allocate_texture(window, drawable_width, drawable_height, width, height, pixels, row, supplied_levels);
}

create_render_target :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                         width: s32, height: s32, float := false) -> u64, string {
    if float return 0, "A render texture with UNCOMPRESSED_R16G16B16A16 needs the Vulkan renderer. Direct3D 12 does not support it yet.";
    if width <= 0 || height <= 0 return 0, "Render target dimensions must be positive.";
    id, error := allocate_texture(window, drawable_width, drawable_height, width, height, .{}, 0);
    return id, error;
}

texture_size :: (id: u64) -> s32, s32, bool {
    texture := find_texture(id);
    if !texture return 0, 0, false;
    return xx texture.width, xx texture.height, texture.initialized || texture.queued_id != 0;
}

check_mesh_filter :: (id: u64) -> string {
    return "";
}

has_mip_levels :: (id: u64) -> bool {
    return find_texture(id).mipmapped;
}

is_opaque_texture :: (id: u64) -> bool {
    return find_texture(id).opaque || is_render_target(id);
}

is_render_target :: (id: u64) -> bool {
    texture := find_texture(id);
    return texture != null && texture.view.ptr != 0;
}

is_float_texture :: (id: u64) -> bool {
    return false;
}

texture_sampling :: (id: u64, queued := false) -> Sampling {
    texture := find_texture(id, queued);
    return ifx texture then texture.sampling else .{};
}

set_texture_filter :: (id: u64, filter: TextureFilter) -> has_smaller_levels: bool {
    texture := find_texture(id);
    texture.sampling.filter = filter;
    texture.sampling.smaller_levels = filter == .TRILINEAR && texture.levels > 1;
    return texture.levels > 1;
}

set_texture_wrap :: (id: u64, wrap: TextureWrap) {
    find_texture(id).sampling.wrap = wrap;
}

queue_texture :: (id: u64) -> picture_id: u64 {
    texture := find_texture(id);
    if !texture return 0;
    texture.queued_id = id;
    return id;
}

release_finished_textures :: (waiting: [] Batch, shaders: Shader_Draws, output_id: u64) {
    for *texture: renderer.images.textures {
        if !texture.queued_id || texture.queued_id == output_id continue;
        needed := false;
        for waiting if !needed needed = it.texture_id == texture.queued_id || it.output_id == texture.queued_id;
        if !needed unqueue_texture(texture);
    }
}

discard_draws :: () {
    discard_meshes();
    for *texture: renderer.images.textures if texture.queued_id unqueue_texture(texture);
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

create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                arrays: Mesh_Arrays, facts: Mesh_Facts) -> u64, string {
    mesh, mapped, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    interleave_vertices(mapped, arrays, facts.vertex_count);
    return finish_mesh(mesh, mapped, arrays[renderer_types.MeshBuffer.INDICES]), "";
}

create_lit_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                    vertices: [] [8] float32, indices: [] u32, facts: Mesh_Facts) -> u64, string {
    mesh, mapped, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    copy_lit_vertices(mapped, vertices);
    return finish_mesh(mesh, mapped, .{indices.count * size_of(u32), xx indices.data}), "";
}

mesh_facts :: (id: u64) -> *Mesh_Facts {
    mesh := find_mesh(id);
    return ifx mesh then *mesh.facts else null;
}

queue_mesh :: (id: u64) -> slot: s64 {
    mesh, slot := find_mesh(id);
    if mesh mesh.queued_id = id;
    return slot;
}

release_mesh :: (id: u64, lit := false) -> bool {
    mesh := find_mesh(id);
    if !mesh || mesh.facts.lit != lit return false;
    table_remove(*renderer.mesh_slots, id);
    mesh.id = 0;
    if !mesh.queued_id && renderer.work == .IDLE destroy_mesh(mesh);
    return true;
}

#scope_file

#import "Basic";
#import "Hash_Table";
renderer_types :: #import "mrknlib/renderer_types";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";
Win :: #import "Windows";
shader_files :: #import "mrknlib/shader_files";
logging :: #import "mrknlib/logging";

#scope_module

BUFFER_COUNT :: 2;
FORMAT :: DXGI_FORMAT.R8G8B8A8_UNORM;
DEPTH_FORMAT :: DXGI_FORMAT.D32_FLOAT;
DXGI_STATUS_OCCLUDED :: 0x087a0001;
DXGI_ERROR_SDK_COMPONENT_MISSING :: cast,trunc(s32) 0x887a002d;

guid_from_text :: (text: string) -> Win.GUID {
    hex :: (text: string, start: s64, count: s64) -> u32 {
        value: u32;
        for i: start..start + count - 1 {
            digit := text[i];
            if digit >= #char "A" && digit <= #char "F" digit += #char "a" - #char "A";
            value = value * 16 + ifx digit <= #char "9" then digit - #char "0" else digit - #char "a" + 10;
        }
        return value;
    }
    result: Win.GUID;
    result.Data1 = hex(text, 0, 8);
    result.Data2 = xx hex(text, 9, 4);
    result.Data3 = xx hex(text, 14, 4);
    for i: 0..7 result.Data4[i] = xx hex(text, (ifx i < 2 then 19 else 20) + i * 2, 2);
    return result;
}

Debug :: struct {
    methods: *struct {
        base: Win.IUnknown_VTable;
        EnableDebugLayer: #type (*Debug) #cpp_method;
    };
}

Message :: struct {
    category: u32;
    severity: enum u32 { CORRUPTION; ERROR; WARNING; INFO; MESSAGE; }
    id: u32;
    text: *u8;
    bytes: u64;
}

Info_Queue :: struct {
    methods: *struct {
        base: Win.IUnknown_VTable;
        SetMessageCountLimit: *void;
        ClearStoredMessages: #type (*Info_Queue) #cpp_method;
        GetMessage: #type (*Info_Queue, u64, *Message, *u64) -> s32 #cpp_method;
        GetNumMessagesAllowedByStorageFilter: *void;
        GetNumMessagesDeniedByStorageFilter: *void;
        GetNumStoredMessages: *void;
        GetNumStoredMessagesAllowedByRetrievalFilter: #type (*Info_Queue) -> u64 #cpp_method;
    };
}

Back_Buffer :: struct {
    image: *ID3D12Resource;
    view: D3D12_CPU_DESCRIPTOR_HANDLE;
}

Renderer :: struct {
    device: *ID3D12Device;
    adapter_name: [512] u8;
    queue: *ID3D12CommandQueue;
    allocator: *ID3D12CommandAllocator;
    commands: *ID3D12GraphicsCommandList;
    fence: *ID3D12Fence;
    submitted: u64;
    work: enum { IDLE; EXECUTED; SIGNALED; }
    retiring: bool;
    swapchain: *IDXGISwapChain3;
    width, height: u32;
    swapchain_format: renderer_types.SwapchainFormat;
    heap: *ID3D12DescriptorHeap;
    buffers: [BUFFER_COUNT] Back_Buffer;
    depth: struct {
        image: *ID3D12Resource;
        heap: *ID3D12DescriptorHeap;
        view: D3D12_CPU_DESCRIPTOR_HANDLE;
    };
    diagnostics: bool;
    messages: *Info_Queue;
    images: Images;
    meshes: [..] Mesh_Buffer;
    mesh_slots: Table(u64, s64);
    root: *ID3D12RootSignature;
    pipelines: [..] Pipeline;
    last_pipeline: s64;
    vertices: *ID3D12Resource;
    vertex_capacity: s64;
}

renderer: Renderer;
debug_enabled: bool;

release :: (object: *void) {
    if object Win.IUnknown_Release(xx object);
}

failure :: (operation: string, hr: s32) -> string {
    reason := ifx renderer.device then ID3D12Device_GetDeviceRemovedReason(renderer.device) else 0;
    if reason < 0 {
        renderer.retiring = true;
        return tprint("Direct3D 12 % failed (HRESULT 0x%, device removed 0x%).", operation,
            formatInt(cast,trunc(u32) hr, base = 16), formatInt(cast,trunc(u32) reason, base = 16));
    }
    return tprint("Direct3D 12 % failed (HRESULT 0x%).", operation, formatInt(cast,trunc(u32) hr, base = 16));
}

enable_debug :: () -> string {
    renderer.diagnostics = to_string(SDL.SDL_getenv("MRKN_D3D12_DEBUG")) == "1";
    if !renderer.diagnostics || debug_enabled return "";
    debug: *Debug;
    iid := #run guid_from_text("344488b7-6846-474b-b989-f027448245e0");
    hr := D3D12GetDebugInterface(iid, xx *debug);
    if hr == DXGI_ERROR_SDK_COMPONENT_MISSING {
        print("Direct3D 12 debug layer unavailable (DXGI_ERROR_SDK_COMPONENT_MISSING 0x887A002D).\n");
        return "";
    }
    if hr < 0 return failure("D3D12GetDebugInterface", hr);
    debug.methods.EnableDebugLayer(debug);
    release(debug);
    debug_enabled = true;
    print("Direct3D 12 debug layer enabled.\n");
    return "";
}

report_messages :: () {
    messages := renderer.messages;
    if !messages return;
    count := messages.methods.GetNumStoredMessagesAllowedByRetrievalFilter(messages);
    for index: 0..cast(s64) count - 1 {
        length: u64;
        hr := messages.methods.GetMessage(messages, xx index, null, *length);
        if hr >= 0 {
            message := cast(*Message) talloc(xx length);
            hr = messages.methods.GetMessage(messages, xx index, message, *length);
            if hr >= 0 print("Direct3D 12 % % %\n", message.severity, message.id, to_string(message.text));
        }
        if hr < 0 logging.report_error("%", failure("GetMessage", hr));
    }
    messages.methods.ClearStoredMessages(messages);
}

create_device :: (factory: *IDXGIFactory4) -> string {
    using renderer;
    iid := #run guid_from_text(ID3D12Device_UUID);
    hr := D3D12CreateDevice(null, D3D_FEATURE_LEVEL._11_0, iid, xx *device);
    if hr < 0 return failure("D3D12CreateDevice", hr);
    if debug_enabled {
        iid = #run guid_from_text("0742a90b-c387-483f-b946-30a7e4e61458");
        hr = Win.IUnknown_QueryInterface(xx device, *iid, xx *messages);
        if hr < 0 return failure("ID3D12InfoQueue", hr);
    }
    luid: Win.LUID;
    ID3D12Device_GetAdapterLuid(device, *luid);
    adapter: *IDXGIAdapter1;
    iid = #run guid_from_text(IDXGIAdapter1_UUID);
    hr = IDXGIFactory4_EnumAdapterByLuid(factory, luid, *iid, xx *adapter);
    if hr < 0 return failure("EnumAdapterByLuid", hr);
    defer release(adapter);
    info: DXGI_ADAPTER_DESC1;
    hr = IDXGIAdapter1_GetDesc1(adapter, *info);
    if hr < 0 return failure("GetDesc1", hr);
    if !Win.WideCharToMultiByte(Win.CP_UTF8, 0, xx info.Description.data, -1, adapter_name.data, adapter_name.count, null, null) {
        return "Direct3D 12 adapter name conversion failed.";
    }

    queue_desc: D3D12_COMMAND_QUEUE_DESC = .{Type = .DIRECT};
    iid = #run guid_from_text(ID3D12CommandQueue_UUID);
    hr = ID3D12Device_CreateCommandQueue(device, *queue_desc, *iid, xx *queue);
    if hr < 0 return failure("CreateCommandQueue", hr);
    iid = #run guid_from_text(ID3D12CommandAllocator_UUID);
    hr = ID3D12Device_CreateCommandAllocator(device, .DIRECT, *iid, xx *allocator);
    if hr < 0 return failure("CreateCommandAllocator", hr);
    iid = #run guid_from_text(ID3D12GraphicsCommandList_UUID);
    hr = ID3D12Device_CreateCommandList(device, 0, .DIRECT, allocator, null, *iid, xx *commands);
    if hr < 0 return failure("CreateCommandList", hr);
    hr = ID3D12GraphicsCommandList_Close(commands);
    if hr < 0 return failure("Close initial command list", hr);
    iid = #run guid_from_text(ID3D12Fence_UUID);
    hr = ID3D12Device_CreateFence(device, 0, .NONE, *iid, xx *fence);
    if hr < 0 return failure("CreateFence", hr);
    heap_desc: D3D12_DESCRIPTOR_HEAP_DESC = .{Type = .RTV, NumDescriptors = BUFFER_COUNT};
    iid = #run guid_from_text(ID3D12DescriptorHeap_UUID);
    hr = ID3D12Device_CreateDescriptorHeap(device, *heap_desc, *iid, xx *heap);
    if hr < 0 return failure("CreateDescriptorHeap", hr);
    return "";
}

initialize :: (window: *SDL.SDL_Window, width: u32, height: u32) -> string {
    error := enable_debug();
    if error return error;
    factory: *IDXGIFactory4;
    iid := #run guid_from_text(IDXGIFactory4_UUID);
    hr := CreateDXGIFactory2(0, iid, xx *factory);
    if hr < 0 return failure("CreateDXGIFactory2", hr);
    defer release(factory);
    error = create_device(factory);
    if error return error;

    properties := SDL.SDL_GetWindowProperties(window);
    hwnd := SDL.SDL_GetPointerProperty(properties, SDL.SDL_PROP_WINDOW_WIN32_HWND_POINTER, null);
    if !hwnd return tprint("Direct3D 12 needs a Win32 window (%).", to_string(SDL.SDL_GetError()));
    desc: DXGI_SWAP_CHAIN_DESC1 = .{
        Width = width, Height = height, Format = FORMAT, SampleDesc = .{Count = 1},
        BufferUsage = .RENDER_TARGET_OUTPUT, BufferCount = BUFFER_COUNT,
        SwapEffect = .FLIP_DISCARD, AlphaMode = .IGNORE
    };
    chain: *IDXGISwapChain1;
    hr = IDXGIFactory2_CreateSwapChainForHwnd(factory, xx renderer.queue, xx hwnd, *desc, null, null, *chain);
    if hr < 0 return failure("CreateSwapChainForHwnd", hr);
    defer release(chain);
    hr = IDXGIFactory_MakeWindowAssociation(factory, xx hwnd, DXGI_MWA_NO_ALT_ENTER);
    if hr < 0 return failure("MakeWindowAssociation", hr);
    iid = #run guid_from_text(IDXGISwapChain3_UUID);
    hr = Win.IUnknown_QueryInterface(xx chain, *iid, xx *renderer.swapchain);
    if hr < 0 return failure("IDXGISwapChain3", hr);
    return "";
}

release_buffers :: () {
    release(renderer.depth.heap);
    release(renderer.depth.image);
    renderer.depth = .{};
    for *buffer: renderer.buffers {
        release(buffer.image);
        buffer.* = .{};
    }
}

create_depth_buffer :: () -> string {
    using renderer;
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .TEXTURE2D, Width = width, Height = height, Format = DEPTH_FORMAT,
        DepthOrArraySize = 1, MipLevels = 1, SampleDesc = .{Count = 1}, Flags = .ALLOW_DEPTH_STENCIL
    };
    clear_value: D3D12_CLEAR_VALUE;
    clear_value.Format = DEPTH_FORMAT;
    clear_value.DepthStencil.Depth = 1;
    error: string;
    depth.image, error = create_resource(.DEFAULT, *desc, .DEPTH_WRITE, *clear_value);
    if error return error;
    heap_desc: D3D12_DESCRIPTOR_HEAP_DESC = .{Type = .DSV, NumDescriptors = 1};
    iid := #run guid_from_text(ID3D12DescriptorHeap_UUID);
    hr := ID3D12Device_CreateDescriptorHeap(device, *heap_desc, *iid, xx *depth.heap);
    if hr < 0 return failure("CreateDescriptorHeap for depth buffer", hr);
    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(depth.heap, *depth.view);
    ID3D12Device_CreateDepthStencilView(device, depth.image, null, depth.view);
    return "";
}

prepare_frame :: (window: *SDL.SDL_Window, width: u32, height: u32) -> string {
    error := wait_for_frame();
    if error return error;
    if !renderer.swapchain {
        error = initialize(window, width, height);
        if error return error;
    } else {
        if renderer.width == width && renderer.height == height return "";
        release_buffers();
        hr := IDXGISwapChain_ResizeBuffers(renderer.swapchain, BUFFER_COUNT, width, height, FORMAT, 0);
        if hr < 0 return failure("ResizeBuffers", hr);
    }

    handle: D3D12_CPU_DESCRIPTOR_HANDLE;
    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(renderer.heap, *handle);
    stride := ID3D12Device_GetDescriptorHandleIncrementSize(renderer.device, .RTV);
    iid := #run guid_from_text(ID3D12Resource_UUID);
    for *buffer, index: renderer.buffers {
        hr := IDXGISwapChain_GetBuffer(renderer.swapchain, xx index, *iid, xx *buffer.image);
        if hr < 0 return failure("GetBuffer", hr);
        buffer.view = handle;
        ID3D12Device_CreateRenderTargetView(renderer.device, buffer.image, null, handle);
        handle.ptr += stride;
    }
    desc: D3D12_RESOURCE_DESC;
    ID3D12Resource_GetDesc(renderer.buffers[0].image, *desc);
    renderer.width = xx desc.Width;
    renderer.height = desc.Height;
    if desc.Format != .R8G8B8A8_UNORM return tprint("Unexpected Direct3D 12 swapchain format %.", desc.Format);
    renderer.swapchain_format = .RGBA8_UNORM;
    if renderer.diagnostics {
        print("% buffers %, RTV stride %, completed fence %\n", renderer_types.renderer_description(renderer_info()),
              BUFFER_COUNT, stride, renderer.submitted);
    }
    return "";
}

signal_frame :: () -> string {
    using renderer;
    hr := ID3D12CommandQueue_Signal(queue, fence, submitted + 1);
    if hr < 0 return failure("Signal", hr);
    submitted += 1;
    work = .SIGNALED;
    return "";
}

wait_for_frame :: () -> string {
    using renderer;
    if work == .IDLE return "";
    if work == .EXECUTED {
        error := signal_frame();
        if error return error;
    }
    completed := ID3D12Fence_GetCompletedValue(fence);
    if completed < submitted {
        hr := ID3D12Fence_SetEventOnCompletion(fence, submitted, null);
        if hr < 0 return failure("SetEventOnCompletion", hr);
        completed = ID3D12Fence_GetCompletedValue(fence);
    }
    if completed == 0xffffffffffffffff return failure("fence wait", ID3D12Device_GetDeviceRemovedReason(device));
    if completed < submitted return "Direct3D 12 fence wait returned before completion.";
    work = .IDLE;
    collect_images();
    collect_meshes();
    report_messages();
    return "";
}

shutdown_after_error :: (error: string) -> string {
    cleanup := shutdown();
    if cleanup return tprint("% %", error, cleanup);
    return error;
}

reset_commands :: () -> string {
    using renderer;
    hr := ID3D12CommandAllocator_Reset(allocator);
    if hr < 0 return failure("Reset command allocator", hr);
    hr = ID3D12GraphicsCommandList_Reset(commands, allocator, null);
    if hr < 0 return failure("Reset command list", hr);
    return "";
}

submit_commands :: () -> string {
    using renderer;
    hr := ID3D12GraphicsCommandList_Close(commands);
    if hr < 0 return failure("Close command list", hr);
    list: *ID3D12CommandList = commands;
    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);
    work = .EXECUTED;
    return "";
}

transition :: (image: *ID3D12Resource, before: D3D12_RESOURCE_STATES, after: D3D12_RESOURCE_STATES) {
    barrier: D3D12_RESOURCE_BARRIER;
    barrier.Type = .TRANSITION;
    barrier.Transition = .{image, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, before, after};
    ID3D12GraphicsCommandList_ResourceBarrier(renderer.commands, 1, *barrier);
}

Vertex_Views :: struct {
    rectangles, triangles, instances, lit_instances, squares: D3D12_VERTEX_BUFFER_VIEW;
}

prepare_vertices :: (views: *Vertex_Views, rectangles: [] Rectangle, triangles: [] Triangle,
                     instances: [] Mesh_Data, lit_instances: [] Lit_Mesh_Data, squares: [] Square) -> string {
    using renderer;
    rectangle_bytes := rectangles.count * size_of(Rectangle);
    triangle_bytes := triangles.count * size_of(Triangle);
    instance_bytes := instances.count * size_of(Mesh_Data);
    lit_offset := rectangle_bytes + triangle_bytes + instance_bytes;
    lit_bytes := lit_instances.count * size_of(Lit_Mesh_Data);
    square_offset := lit_offset + lit_bytes;
    square_bytes := squares.count * size_of(Square);
    bytes := square_offset + square_bytes;
    if !bytes return "";
    if bytes > 0xffffffff return "Too many vertices for one Direct3D 12 frame.";
    if bytes > vertex_capacity {
        vertex_capacity = min(0xffffffff, max(bytes, 2 * vertex_capacity));
        release(vertices);
        error: string;
        vertices, error = create_buffer(xx vertex_capacity, .UPLOAD);
        if error return error;
    }
    mapped: *void;
    empty: D3D12_RANGE;
    hr := ID3D12Resource_Map(vertices, 0, *empty, *mapped);
    if hr < 0 return failure("Map vertex upload", hr);
    base := cast(*u8) mapped;
    if rectangle_bytes memcpy(base, rectangles.data, rectangle_bytes);
    if triangle_bytes memcpy(base + rectangle_bytes, triangles.data, triangle_bytes);
    if instance_bytes memcpy(base + rectangle_bytes + triangle_bytes, instances.data, instance_bytes);
    if lit_bytes memcpy(base + lit_offset, lit_instances.data, lit_bytes);
    if square_bytes memcpy(base + square_offset, squares.data, square_bytes);
    written: D3D12_RANGE = .{End = xx bytes};
    ID3D12Resource_Unmap(vertices, 0, *written);
    address := ID3D12Resource_GetGPUVirtualAddress(vertices);
    views.rectangles = .{address, xx rectangle_bytes, size_of(Vertex)};
    address += xx rectangle_bytes;
    views.triangles = .{address, xx triangle_bytes, size_of(Vertex_3D)};
    address += xx triangle_bytes;
    views.instances = .{address, xx instance_bytes, size_of(Mesh_Data)};
    address += xx instance_bytes;
    views.lit_instances = .{address, xx lit_bytes, size_of(Lit_Mesh_Data)};
    address += xx lit_bytes;
    views.squares = .{address, xx square_bytes, MESH_VERTEX_BYTES};
    return "";
}

Drawing_Lists :: struct {
    rectangles: [] Rectangle;
    triangles: [] Triangle;
    mesh_draws: [] Mesh_Draw;
    instances: [] Mesh_Data;
    lit_instances: [] Lit_Mesh_Data;
    squares: [] Square;
    batches: [] Batch;
}

prepare_drawings :: (lists: Drawing_Lists) -> Vertex_Views, error: string, harmless: bool {
    using lists;
    views: Vertex_Views;
    if !rectangles.count && !triangles.count && !mesh_draws.count return views, "", false;
    error: string;
    if !renderer.root error = create_root_signature();
    if error return views, error, false;
    harmless: bool;
    error, harmless = prepare_pipelines(batches);
    if error return views, error, harmless;
    error = prepare_bindings();
    if !error error = prepare_vertices(*views, rectangles, triangles, instances, lit_instances, squares);
    return views, error, false;
}

Open_Output :: struct {
    output_id: u64;
    target: *Texture_Image;
    view: D3D12_CPU_DESCRIPTOR_HANDLE;
    width, height: u32;
    with_depth: bool;
    clip: Clip;
}

open_output :: (open: *Open_Output, opened: Open_Output) {
    close_output(open);
    open.* = opened;
    commands := renderer.commands;
    if open.target transition(open.target.image, .PIXEL_SHADER_RESOURCE, .RENDER_TARGET);
    ID3D12GraphicsCommandList_OMSetRenderTargets(commands, 1, *open.view, 0, ifx open.with_depth then *renderer.depth.view else null);
    viewport: D3D12_VIEWPORT = .{Width = xx open.width, Height = xx open.height, MaxDepth = 1};
    ID3D12GraphicsCommandList_RSSetViewports(commands, 1, *viewport);
    set_scissor(open);
}

close_output :: (open: *Open_Output) {
    if open.target transition(open.target.image, .RENDER_TARGET, .PIXEL_SHADER_RESOURCE);
    open.* = .{};
}

window_output :: (with_depth := false) -> Open_Output {
    using renderer;
    buffer := *buffers[IDXGISwapChain3_GetCurrentBackBufferIndex(swapchain)];
    return .{view = buffer.view, width = width, height = height, with_depth = with_depth};
}

open_output_for :: (batch: Batch, open: *Open_Output) {
    if open.output_id == batch.output_id && open.with_depth == batch.depth return;
    if !batch.output_id {
        open_output(open, window_output(batch.depth));
        return;
    }
    target := find_texture(batch.output_id, queued = true);
    target.initialized = true;
    open_output(open, .{output_id = batch.output_id, target = target, view = target.view, width = target.width, height = target.height});
}

clip_area :: (clip: Clip, width: u32, height: u32) -> D3D12_RECT {
    if !clip.active return .{0, 0, xx width, xx height};
    pixel :: (edge: float32, size: u32) -> s32 #expand { return cast(s32) (edge * cast(float32) size + 0.5); }
    return .{pixel(clip.left, width), pixel(clip.top, height), pixel(clip.right, width), pixel(clip.bottom, height)};
}

is_empty :: (area: D3D12_RECT) -> bool {
    return area.right <= area.left || area.bottom <= area.top;
}

set_scissor :: (open: *Open_Output) {
    using open;
    area := clip_area(clip, width, height);
    if is_empty(area) area = .{xx width, xx height, xx width + 1, xx height + 1};
    ID3D12GraphicsCommandList_RSSetScissorRects(renderer.commands, 1, *area);
}

set_clip :: (open: *Open_Output, clip: Clip) {
    if same_clip(open.clip, clip) return;
    open.clip = clip;
    set_scissor(open);
}

clear :: (view: D3D12_CPU_DESCRIPTOR_HANDLE, rgba: [4] u8, premultiplied: bool, area: *D3D12_RECT = null) {
    color: [4] float32;
    for channel, index: rgba color[index] = cast(float32) channel / 255.0;
    if premultiplied for index: 0..2 color[index] *= color[3];
    ID3D12GraphicsCommandList_ClearRenderTargetView(renderer.commands, view, *color, ifx area then 1 else 0, area);
}

clear_output :: (batch: Batch, open: *Open_Output) {
    area := clip_area(batch.clip, open.width, open.height);
    if is_empty(area) return;
    if batch.output_id clear(open.view, batch.clear, premultiplied = true, area = ifx batch.clip.active then *area);
    else ID3D12GraphicsCommandList_ClearDepthStencilView(renderer.commands, renderer.depth.view, .DEPTH, 1, 0, 1, *area);
}

draw :: (rgba: [4] u8, lists: Drawing_Lists, views: *Vertex_Views, native_draws: *s64) -> bool, string {
    using renderer;
    error := reset_commands();
    if error return false, error;
    buffer := buffers[IDXGISwapChain3_GetCurrentBackBufferIndex(swapchain)];
    transition(buffer.image, .PRESENT, .RENDER_TARGET);
    open: Open_Output;
    open_output(*open, window_output());
    clear(buffer.view, rgba, premultiplied = false);
    record_batches(lists, views, *open, native_draws);
    close_output(*open);
    transition(buffer.image, .RENDER_TARGET, .PRESENT);
    error = submit_commands();
    if error return false, error;
    hr := IDXGISwapChain_Present(swapchain, 1, 0);
    error = signal_frame();
    if hr < 0 return false, failure("Present", hr);
    if error return false, error;
    return hr != DXGI_STATUS_OCCLUDED, "";
}

record_batches :: (lists: Drawing_Lists, views: *Vertex_Views, open: *Open_Output, native_draws: *s64) {
    using renderer;
    using lists;
    if root {
        ID3D12GraphicsCommandList_IASetPrimitiveTopology(commands, .TRIANGLELIST);
        ID3D12GraphicsCommandList_SetGraphicsRootSignature(commands, root);
        if images.heap ID3D12GraphicsCommandList_SetDescriptorHeaps(commands, 1, *images.heap);
    }

    first, first_3d: u32;
    next_mesh: s64;
    bound: *ID3D12PipelineState;
    for batch: batches {
        open_output_for(batch, open);
        if !batch.count {
            clear_output(batch, open);
            continue;
        }
        if batch.clear_depth ID3D12GraphicsCommandList_ClearDepthStencilView(commands, depth.view, .DEPTH, 1, 0, 0, null);
        set_clip(open, batch.clip);

        pipeline := pipeline_slot(batch).*;
        if bound != pipeline {
            ID3D12GraphicsCommandList_SetPipelineState(commands, pipeline);
            bound = pipeline;
        }
        texture := batch_texture(batch);
        if texture {
            binding := ifx batch.smooth && batch.sampling.smaller_levels then texture.mip_binding else texture.binding;
            ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(commands, TEXTURE, binding);
            ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstant(commands, PREMULTIPLIED, xx (texture.view.ptr != 0), 0);
        } else if !batch.depth {
            extent: [2] u32;
            if !open.target extent = .[width, height];
            ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, VERTEX_DATA, 2, extent.data, 0);
        }
        if batch.effect.active {
            ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, EFFECT, 4, batch.effect.parameters.data, 0);
        }
        if batch.mesh {
            instance_view := ifx batch.lit then *views.lit_instances else *views.instances;
            draw_mesh(*mesh_draws[next_mesh], batch, instance_view, *views.squares, native_draws);
            next_mesh += 1;
            continue;
        }
        if batch.depth {
            ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *views.triangles);
            ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count * VERTICES_PER_TRIANGLE, 1, first_3d, 0);
            first_3d += batch.count * VERTICES_PER_TRIANGLE;
        } else {
            ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *views.rectangles);
            ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count * VERTICES_PER_RECTANGLE, 1, first, 0);
            first += batch.count * VERTICES_PER_RECTANGLE;
        }
        native_draws.* += 1;
    }
}

Texture_Image :: struct {
    id, queued_id: u64;
    width, height: u32;
    levels: u32 = 1;
    initialized, mipmapped, opaque: bool;
    sampling: Sampling;
    image: *ID3D12Resource;
    rtv: *ID3D12DescriptorHeap;
    view: D3D12_CPU_DESCRIPTOR_HANDLE;
    binding, mip_binding: D3D12_GPU_DESCRIPTOR_HANDLE;
}

Images :: struct {
    textures: [..] Texture_Image;
    heap: *ID3D12DescriptorHeap;
    capacity: u32;
    staging: *ID3D12Resource;
    solid_texture: Texture_Image;
}

find_texture :: (id: u64, queued := false) -> *Texture_Image {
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

unqueue_texture :: (texture: *Texture_Image) {
    texture.queued_id = 0;
    if !texture.id && renderer.work == .IDLE destroy_texture(texture);
}

batch_texture :: (batch: Batch) -> *Texture_Image {
    if batch.mesh && !batch.texture_id return *renderer.images.solid_texture;
    return find_texture(batch.texture_id, queued = true);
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
    for *texture: textures destroy_texture(texture);
    array_free(textures);
}

prepare_bindings :: () -> string {
    using renderer.images;
    count := cast(u32) (solid_texture.image != null);
    for *texture: textures if texture.queued_id count += ifx texture.mipmapped then 2 else 1;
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
    for *texture: textures if texture.queued_id bind_texture(texture, *cpu, *gpu, stride);
    return "";
}

bind_texture :: (texture: *Texture_Image, cpu: *D3D12_CPU_DESCRIPTOR_HANDLE, gpu: *D3D12_GPU_DESCRIPTOR_HANDLE, stride: u32) {
    texture.binding = bind_levels(texture.image, 1, cpu, gpu, stride);
    if texture.mipmapped texture.mip_binding = bind_levels(texture.image, texture.levels, cpu, gpu, stride);
}

bind_levels :: (image: *ID3D12Resource, levels: u32, cpu: *D3D12_CPU_DESCRIPTOR_HANDLE, gpu: *D3D12_GPU_DESCRIPTOR_HANDLE,
                stride: u32) -> D3D12_GPU_DESCRIPTOR_HANDLE {
    desc: D3D12_SHADER_RESOURCE_VIEW_DESC = .{
        Format = FORMAT, ViewDimension = .TEXTURE2D, Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING
    };
    desc.Texture2D.MipLevels = levels;
    ID3D12Device_CreateShaderResourceView(renderer.device, image, *desc, cpu.*);
    binding := gpu.*;
    cpu.ptr += stride;
    gpu.ptr += stride;
    return binding;
}

create_buffer :: (size: u64, heap: D3D12_HEAP_TYPE) -> *ID3D12Resource, string {
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .BUFFER, Width = size, Height = 1, DepthOrArraySize = 1, MipLevels = 1,
        SampleDesc = .{Count = 1}, Layout = .ROW_MAJOR
    };
    state: D3D12_RESOURCE_STATES = ifx heap == .UPLOAD then .GENERIC_READ else .COPY_DEST;
    return create_resource(heap, *desc, state);
}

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

prepare_solid_texture :: () -> string {
    texture := *renderer.images.solid_texture;
    texture.width = 1;
    texture.height = 1;
    error := create_texture_image(texture, renderable = false);
    if error return error;
    white := u8.[255, 255, 255, 255];
    error = transfer_texture(texture, .UPLOAD, white, white.count);
    if error return error;
    return wait_for_frame();
}

prepare_resources :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32) -> string {
    if renderer.retiring {
        reason := shutdown();
        if reason return reason;
    }
    error: string;
    if !renderer.device {
        error = prepare_frame(window, xx max(1, drawable_width), xx max(1, drawable_height));
    } else {
        error = wait_for_frame();
    }
    if error return shutdown_after_error(error);
    return "";
}

allocate_texture :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                     width: s32, height: s32, pixels: [] u8, pitch: s64, supplied_levels: s32 = 1) -> u64, string {
    if width > D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION || height > D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION {
        return 0, "RGBA8 texture exceeds Direct3D 12 device limits.";
    }
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return 0, error;

    texture := texture_slot();
    texture.width = xx width;
    texture.height = xx height;
    texture.mipmapped = supplied_levels > 1 || (pixels.count && width == 1 && height == 1);
    texture.levels = xx supplied_levels;
    error = create_texture_image(texture, renderable = !pixels.count);
    if !error && pixels.count error = transfer_texture(texture, .UPLOAD, pixels, pitch);
    if error {
        if renderer.retiring return 0, shutdown_after_error(error);
        destroy_texture(texture);
        return 0, error;
    }
    TEXTURE_AND_DEPTH :: 2;
    texture.id = renderer_types.take_ids(ifx pixels.count then 1 else TEXTURE_AND_DEPTH);
    texture.opaque = pixels.count && all_opaque(pixels);
    texture.initialized = pixels.count != 0;
    return texture.id, "";
}

create_resource :: (heap: D3D12_HEAP_TYPE, desc: *D3D12_RESOURCE_DESC, state: D3D12_RESOURCE_STATES,
                    clear_value: *D3D12_CLEAR_VALUE = null) -> *ID3D12Resource, string {
    properties: D3D12_HEAP_PROPERTIES = .{Type = heap, CreationNodeMask = 1, VisibleNodeMask = 1};
    iid := #run guid_from_text(ID3D12Resource_UUID);
    resource: *ID3D12Resource;
    hr := ID3D12Device_CreateCommittedResource(renderer.device, *properties, .NONE, desc, state, clear_value, *iid, xx *resource);
    if hr < 0 return null, failure("CreateCommittedResource", hr);
    return resource, "";
}

create_texture_image :: (texture: *Texture_Image, renderable: bool) -> string {
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .TEXTURE2D, Width = texture.width, Height = texture.height,
        DepthOrArraySize = 1, MipLevels = xx texture.levels, Format = FORMAT, SampleDesc = .{Count = 1}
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
    layouts: [D3D12_REQ_MIP_LEVELS] D3D12_PLACED_SUBRESOURCE_FOOTPRINT;
    levels: u32 = ifx heap == .UPLOAD then texture.levels else 1;
    size: u64;
    ID3D12Device_GetCopyableFootprints(renderer.device, *desc, 0, levels, 0, layouts.data, null, null, *size);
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
        write_levels(mapped, .{levels, layouts.data}, pixels, stride);
        ID3D12Resource_Unmap(buffer, 0, null);
    }
    error = reset_commands();
    if !error {
        image: D3D12_TEXTURE_COPY_LOCATION = .{pResource = texture.image, Type = .SUBRESOURCE_INDEX};
        copy: D3D12_TEXTURE_COPY_LOCATION = .{pResource = buffer, Type = .PLACED_FOOTPRINT, PlacedFootprint = layouts[0]};
        if heap == .UPLOAD {
            for level: 0..levels - 1 {
                image.SubresourceIndex = level;
                copy.PlacedFootprint = layouts[level];
                ID3D12GraphicsCommandList_CopyTextureRegion(renderer.commands, *image, 0, 0, 0, *copy, null);
            }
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
        row := cast(s64) texture.width * 4;
        pitch := cast(s64) layouts[0].Footprint.RowPitch;
        for y: 0..cast(s64) texture.height - 1 memcpy(pixels.data + y * stride, mapped + y * pitch, row);
        ID3D12Resource_Unmap(buffer, 0, *empty);
    }
    return "";
}

write_levels :: (mapped: *u8, layouts: [] D3D12_PLACED_SUBRESOURCE_FOOTPRINT, pixels: [] u8, stride: s64) {
    source := pixels.data;
    source_pitch := stride;
    for layout: layouts {
        row_size := cast(s64) layout.Footprint.Width * 4;
        if it_index source_pitch = row_size;
        target := mapped + cast(s64) layout.Offset;
        for y: 0..cast(s64) layout.Footprint.Height - 1 {
            memcpy(target + y * layout.Footprint.RowPitch, source + y * source_pitch, row_size);
        }
        source += layout.Footprint.Height * source_pitch;
    }
}

Mesh_Buffer :: struct {
    id, queued_id: u64;
    storage: *ID3D12Resource;
    vertices: D3D12_VERTEX_BUFFER_VIEW;
    indices: D3D12_INDEX_BUFFER_VIEW;
    facts: Mesh_Facts;
}

prepare_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32, facts: Mesh_Facts)
                -> *Mesh_Buffer, mapped: *void, error: string {
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return null, null, error;

    stride := ifx facts.lit then LIT_MESH_VERTEX_BYTES else MESH_VERTEX_BYTES;
    vertex_bytes := facts.vertex_count * stride;
    index_bytes := facts.index_count * size_of(u32);
    storage: *ID3D12Resource;
    storage, error = create_buffer(xx (vertex_bytes + index_bytes), .UPLOAD);
    mapped: *void;
    if !error {
        empty: D3D12_RANGE;
        hr := ID3D12Resource_Map(storage, 0, *empty, *mapped);
        if hr < 0 error = failure("Map mesh upload", hr);
    }
    if error {
        release(storage);
        return null, null, ifx renderer.retiring then shutdown_after_error(error) else error;
    }

    mesh := mesh_slot();
    address := ID3D12Resource_GetGPUVirtualAddress(storage);
    mesh.storage = storage;
    mesh.facts = facts;
    mesh.vertices = .{BufferLocation = address, SizeInBytes = xx vertex_bytes, StrideInBytes = xx stride};
    mesh.indices = .{BufferLocation = address + cast(u64) vertex_bytes, SizeInBytes = xx index_bytes, Format = .R32_UINT};
    return mesh, mapped, "";
}

finish_mesh :: (mesh: *Mesh_Buffer, mapped: *void, indices: [] u8) -> id: u64 {
    memcpy(cast(*u8) mapped + mesh.vertices.SizeInBytes, indices.data, indices.count);
    ID3D12Resource_Unmap(mesh.storage, 0, null);
    mesh.id = renderer_types.take_ids();
    if !renderer.mesh_slots.allocator.proc renderer.mesh_slots.allocator = context.default_allocator;
    table_set(*renderer.mesh_slots, mesh.id, mesh - renderer.meshes.data);
    return mesh.id;
}

mesh_slot :: () -> *Mesh_Buffer {
    using renderer;
    for *mesh: meshes if !mesh.storage return mesh;
    if !meshes.data meshes.allocator = context.default_allocator;
    return array_add(*meshes);
}

find_mesh :: (id: u64) -> *Mesh_Buffer, slot: s64 {
    if renderer.retiring return null, 0;
    slot := table_find_pointer(*renderer.mesh_slots, id);
    if !slot return null, 0;
    return *renderer.meshes[slot.*], slot.*;
}

destroy_mesh :: (mesh: *Mesh_Buffer) {
    release(mesh.storage);
    mesh.* = .{};
}

discard_meshes :: () {
    for *mesh: renderer.meshes {
        if !mesh.queued_id continue;
        mesh.queued_id = 0;
        if !mesh.id && renderer.work == .IDLE destroy_mesh(mesh);
    }
}

collect_meshes :: () {
    for *mesh: renderer.meshes if mesh.storage && !mesh.id && !mesh.queued_id destroy_mesh(mesh);
}

destroy_meshes :: () {
    for *mesh: renderer.meshes destroy_mesh(mesh);
    array_free(renderer.meshes);
    deinit(*renderer.mesh_slots);
}

lost_meshes :: (draws: [] Mesh_Draw) -> error: string {
    for draws {
        kept := it.slot < renderer.meshes.count && renderer.meshes[it.slot].queued_id == it.mesh_id;
        if !kept return "Renderer reset before presentation. Recreate the meshes.";
    }
    return "";
}

draw_mesh :: (call: *Mesh_Draw, batch: Batch, instance_view: *D3D12_VERTEX_BUFFER_VIEW, square_view: *D3D12_VERTEX_BUFFER_VIEW, native_draws: *s64) {
    INSTANCES_PER_DRAW :: 1024;
    commands := renderer.commands;
    mesh := *renderer.meshes[call.slot];
    if batch.square {
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, square_view);
        square_view.BufferLocation += size_of(Square);
        square_view.SizeInBytes -= size_of(Square);
    } else {
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *mesh.vertices);
    }
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);
    if !batch.instanced {
        ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, VERTEX_DATA, size_of(Mesh_Data) / 4, *call.data, 0);
        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, 1, 0, 0, 0);
        native_draws.* += 1;
        return;
    }

    remaining := batch.count;
    while remaining {
        count := min(remaining, INSTANCES_PER_DRAW);
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 1, 1, instance_view);
        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, count, 0, 0, 0);
        native_draws.* += 1;
        bytes := count * instance_view.StrideInBytes;
        instance_view.BufferLocation += bytes;
        instance_view.SizeInBytes -= bytes;
        remaining -= count;
    }
}
