DRAWING_RENDERER :: #run drawing_renderer();

drawing_renderer :: () -> renderer_api.Renderer_Backend {
    Compiler :: #import "Compiler";
    for arg: Compiler.get_build_options().compile_time_command_line {
        if arg == "mrkn_backend=d3d12" return .D3D12;
    }
    return .VULKAN;
}

expected_renderer :: () -> renderer_api.Renderer_Backend {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count == 1 || (args.count == 2 && args[1] == "vulkan") return .VULKAN;
    check(args.count == 2 && args[1] == "d3d12", "expected vulkan or d3d12");
    return .D3D12;
}

check_renderer :: (expected: renderer_api.Renderer_Backend, info: renderer_api.Renderer_Info, log := true) {
    if log {
        print("%\n", renderer_api.renderer_description(info));
        log_renderer_runtime();
    }
    check(info.active && info.backend == expected,
          tprint("expected % renderer, got %", expected, renderer_api.renderer_description(info)));
    runtime := ifx expected == .VULKAN then "vulkan-1.dll" else "d3d12.dll";
    check(Win.GetModuleHandleA(temp_c_string(runtime)) != null, tprint("missing % runtime", expected));
}

log_renderer_runtime :: () {
    print("Loaded vulkan-1.dll % d3d12.dll %\n",
          Win.GetModuleHandleA("vulkan-1.dll") != null, Win.GetModuleHandleA("d3d12.dll") != null);
}

same_renderer :: (actual: renderer_api.Renderer_Info, expected: renderer_api.Renderer_Info) -> bool {
    return actual.active == expected.active && actual.backend == expected.backend &&
           actual.format == expected.format && actual.width == expected.width && actual.height == expected.height &&
           actual.device_name == expected.device_name;
}

renderer_protocol_backend :: (backend: renderer_api.Renderer_Backend) -> string {
    return ifx backend == .VULKAN then "Vulkan" else "Direct3D 12";
}

renderer_protocol :: (info: renderer_api.Renderer_Info) -> string {
    format: string;
    if info.backend == .D3D12 && info.format == .RGBA8_UNORM format = "DXGI_FORMAT_R8G8B8A8_UNORM";
    else if info.backend == .VULKAN {
        if info.format == .BGRA8_UNORM format = "B8G8R8A8_UNORM";
        if info.format == .RGBA8_UNORM format = "R8G8B8A8_UNORM";
    }
    check(info.active && info.device_name && format && info.width != 0 && info.height != 0,
          "expected active renderer metadata");
    return tprint("% % % %x%", renderer_protocol_backend(info.backend), info.device_name, format, info.width, info.height);
}

#scope_file

renderer_api :: #import "mrknlib";
