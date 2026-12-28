use_options :: (window: *SDL.SDL_Window, width: s32, height: s32, wanted: Window_Options) -> possible: Window_Options {
    wanted_options = wanted;
    if !wanted.four_samples return wanted;
    error := prepare_resources(window, width, height);
    if error return wanted;
    return .{unsynchronized = wanted.unsynchronized, four_samples = renderer.four_samples, transparent = wanted.transparent};
}

shown_frame_size :: () -> width: s32, height: s32, error: string {
    return xx renderer.shown_frame.width, xx renderer.shown_frame.height, "";
}

read_shown_frame :: (pixels: [] u8) -> bool, string {
    ok, error := read_picture(*renderer.shown_frame, pixels);
    if !ok return false, error;
    colors := [] [4] u8.{pixels.count / 4, xx pixels.data};
    for * color: colors color.*[3] = 255;
    return true, "";
}

#scope_module

wanted_options: Window_Options;

Composition :: struct {
    device: *Composition_Device;
    target: *Composition_Target;
    visual: *Composition_Visual;
}

native_window :: (window: *SDL.SDL_Window) -> Win.HWND, error: string {
    properties := SDL.SDL_GetWindowProperties(window);
    hwnd := SDL.SDL_GetPointerProperty(properties, SDL.SDL_PROP_WINDOW_WIN32_HWND_POINTER, null);
    if !hwnd return null, tprint("Direct3D 12 needs a Win32 window (%).", to_string(SDL.SDL_GetError()));
    return xx hwnd, "";
}

offers_tearing :: (factory: *IDXGIFactory4) -> bool {
    newer: *IDXGIFactory5;
    iid := #run guid_from_text(IDXGIFactory5_UUID);
    if Win.IUnknown_QueryInterface(xx factory, *iid, xx *newer) < 0 return false;
    defer release(newer);
    allowed: Win.BOOL;
    hr := IDXGIFactory5_CheckFeatureSupport(newer, .PRESENT_ALLOW_TEARING, *allowed, size_of(Win.BOOL));
    return hr >= 0 && cast(bool) allowed;
}

offers_four_samples :: () -> bool {
    for format: DXGI_FORMAT.[FORMAT, DEPTH_FORMAT] {
        support := D3D12_FEATURE_DATA_MULTISAMPLE_QUALITY_LEVELS.{Format = format, SampleCount = 4};
        hr := ID3D12Device_CheckFeatureSupport(renderer.device, .MULTISAMPLE_QUALITY_LEVELS, *support, size_of(type_of(support)));
        if hr < 0 || !support.NumQualityLevels return false;
    }
    return true;
}

samples_of :: (batch: Batch) -> u32 {
    return ifx batch.output_id then 1 else window_samples();
}

window_samples :: () -> u32 {
    return ifx renderer.four_samples then 4 else 1;
}

create_sampled_picture :: (view: D3D12_CPU_DESCRIPTOR_HANDLE) -> error: string {
    using renderer;
    desc: D3D12_RESOURCE_DESC = .{
        Dimension = .TEXTURE2D, Width = width, Height = height, Format = FORMAT,
        DepthOrArraySize = 1, MipLevels = 1, SampleDesc = .{Count = window_samples()}, Flags = .ALLOW_RENDER_TARGET
    };
    error: string;
    sampled_picture = .{state = .RENDER_TARGET, view = view};
    sampled_picture.image, error = create_resource(.DEFAULT, *desc, sampled_picture.state);
    if !error ID3D12Device_CreateRenderTargetView(device, sampled_picture.image, null, view);
    return error;
}

resolve_samples :: (buffer: *Back_Buffer) {
    using renderer;
    move(*sampled_picture, .RESOLVE_SOURCE);
    move(buffer, .RESOLVE_DEST);
    ID3D12GraphicsCommandList_ResolveSubresource(commands, buffer.image, 0, sampled_picture.image, 0, FORMAT);
}

prepare_frame_copy :: () -> error: string {
    using renderer;
    if shown_frame.image && shown_frame.width == width && shown_frame.height == height return "";
    destroy_texture(*shown_frame);
    shown_frame.width = width;
    shown_frame.height = height;
    return create_texture_image(*shown_frame, renderable = false);
}

copy_frame :: (buffer: *Back_Buffer) {
    using renderer;
    move(buffer, .COPY_SOURCE);
    move(*shown_frame, .COPY_DEST);
    ID3D12GraphicsCommandList_CopyResource(commands, shown_frame.image, buffer.image);
}

erase_behind_picture :: (window: *SDL.SDL_Window) {
    hwnd := native_window(window);
    Win.SendMessageW(hwnd, Win.WM_ERASEBKGND, 0, 0);
}

compose_over_window :: (hwnd: Win.HWND, chain: *IDXGISwapChain1) -> error: string {
    using renderer.composition;
    iid := #run guid_from_text("c37ea93a-e7aa-450d-b16f-9746cb0407f3");
    hr := DCompositionCreateDevice(null, *iid, xx *device);
    if hr < 0 return failure("DCompositionCreateDevice", hr);
    hr = device.methods.CreateTargetForHwnd(device, hwnd, .TRUE, *target);
    if hr < 0 return failure("CreateTargetForHwnd", hr);
    hr = device.methods.CreateVisual(device, *visual);
    if hr < 0 return failure("CreateVisual", hr);
    hr = visual.methods.SetContent(visual, xx chain);
    if hr < 0 return failure("SetContent", hr);
    hr = target.methods.SetRoot(target, visual);
    if hr < 0 return failure("SetRoot", hr);
    hr = device.methods.Commit(device);
    if hr < 0 return failure("Commit", hr);
    return "";
}

release_composition :: () {
    using renderer.composition;
    release(visual);
    release(target);
    release(device);
}

#scope_file

Composition_Device :: struct {
    methods: *struct {
        base: Win.IUnknown_VTable;
        Commit: #type (*Composition_Device) -> s32 #cpp_method;
        WaitForCommitCompletion, GetFrameStatistics: *void;
        CreateTargetForHwnd: #type (*Composition_Device, Win.HWND, topmost: Win.BOOL, **Composition_Target) -> s32 #cpp_method;
        CreateVisual: #type (*Composition_Device, **Composition_Visual) -> s32 #cpp_method;
    };
}

Composition_Target :: struct {
    methods: *struct {
        base: Win.IUnknown_VTable;
        SetRoot: #type (*Composition_Target, *Composition_Visual) -> s32 #cpp_method;
    };
}

Composition_Visual :: struct {
    methods: *struct {
        base: Win.IUnknown_VTable;
        SetOffsetX, SetOffsetY, SetTransform, SetClip: [2] *void;
        SetTransformParent, SetEffect, SetBitmapInterpolationMode, SetBorderMode: *void;
        SetContent: #type (*Composition_Visual, *Win.IUnknown) -> s32 #cpp_method;
    };
}

DCompositionCreateDevice :: (dxgi_device: *void, iid: *Win.GUID, device: **void) -> s32 #foreign dcomp;

dcomp :: #system_library "dcomp";

#import "Basic";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";
Win :: #import "Windows";
