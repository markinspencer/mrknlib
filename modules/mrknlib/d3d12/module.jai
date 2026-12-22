#load "../draw_data.jai";
#load "../unsupported.jai";

present :: (window: *SDL.SDL_Window, width: s32, height: s32, rgba: [4] u8,
            rectangles: [] Rectangle = .{}, batches: [] Batch = .{}, triangles: [] Triangle = .{},
            meshes: [] Mesh_Draw = .{}, instances: [] Mesh_Data = .{}) -> bool, string, s64 {
    if renderer.retiring {
        error := shutdown();
        if error return false, error, 0;
    }
    if rectangles.count || batches.count || triangles.count || meshes.count || instances.count {
        return false, UNSUPPORTED, 0;
    }
    if width <= 0 || height <= 0 return false, "", 0;
    if window && SDL.SDL_GetWindowFlags(window) & (.MINIMIZED | .OCCLUDED | .HIDDEN) return false, "", 0;
    error := prepare_frame(window, xx width, xx height);
    presented: bool;
    if !error presented, error = clear_and_present(rgba);
    if error {
        cleanup := shutdown();
        if cleanup error = tprint("% %", error, cleanup);
    }
    return presented, error, 0;
}

description :: () -> string {
    using renderer;
    if !swapchain return "";
    return tprint("Direct3D 12 % DXGI_FORMAT_R8G8B8A8_UNORM %x%", to_string(adapter_name), width, height);
}

shutdown :: () -> string {
    using renderer;
    error := wait_for_frame();
    if error {
        if ID3D12Device_GetDeviceRemovedReason(device) >= 0 {
            retiring = true;
            return tprint("% Direct3D 12 shutdown deferred. Retry drawing or close_window().", error);
        }
        log_error("%", error);
    }
    release(commands);
    release(allocator);
    release_buffers();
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

#scope_file

#import "Basic";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";
Win :: #import "Windows";

BUFFER_COUNT :: 2;
FORMAT :: DXGI_FORMAT.R8G8B8A8_UNORM;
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
    heap: *ID3D12DescriptorHeap;
    buffers: [BUFFER_COUNT] Back_Buffer;
    diagnostics: bool;
    messages: *Info_Queue;
}

renderer: Renderer;
debug_enabled: bool;

release :: (object: *void) {
    if object Win.IUnknown_Release(xx object);
}

failure :: (operation: string, hr: s32) -> string {
    reason := ifx renderer.device then ID3D12Device_GetDeviceRemovedReason(renderer.device) else 0;
    if reason < 0 {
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
        if hr < 0 log_error("%", failure("GetMessage", hr));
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
    for *buffer: renderer.buffers {
        release(buffer.image);
        buffer.* = .{};
    }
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
    renderer.width = width;
    renderer.height = height;
    if renderer.diagnostics {
        print("% buffers %, RTV stride %, completed fence %\n", description(), BUFFER_COUNT, stride, renderer.submitted);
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
    report_messages();
    return "";
}

clear_and_present :: (rgba: [4] u8) -> bool, string {
    using renderer;
    hr := ID3D12CommandAllocator_Reset(allocator);
    if hr < 0 return false, failure("Reset command allocator", hr);
    hr = ID3D12GraphicsCommandList_Reset(commands, allocator, null);
    if hr < 0 return false, failure("Reset command list", hr);

    buffer := buffers[IDXGISwapChain3_GetCurrentBackBufferIndex(swapchain)];
    barrier: D3D12_RESOURCE_BARRIER;
    barrier.Type = .TRANSITION;
    barrier.Transition = .{buffer.image, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, .PRESENT, .RENDER_TARGET};
    ID3D12GraphicsCommandList_ResourceBarrier(commands, 1, *barrier);
    color: [4] float32;
    for channel, index: rgba color[index] = cast(float32) channel / 255.0;
    ID3D12GraphicsCommandList_ClearRenderTargetView(commands, buffer.view, *color, 0, null);
    barrier.Transition.StateBefore = .RENDER_TARGET;
    barrier.Transition.StateAfter = .PRESENT;
    ID3D12GraphicsCommandList_ResourceBarrier(commands, 1, *barrier);
    hr = ID3D12GraphicsCommandList_Close(commands);
    if hr < 0 return false, failure("Close command list", hr);

    list: *ID3D12CommandList = commands;
    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);
    work = .EXECUTED;
    hr = IDXGISwapChain_Present(swapchain, 1, 0);
    error := signal_frame();
    if hr < 0 return false, failure("Present", hr);
    if error return false, error;
    return hr != DXGI_STATUS_OCCLUDED, "";
}
