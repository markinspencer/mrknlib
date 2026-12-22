DRAWING_RENDERER :: #run drawing_renderer();

drawing_renderer :: () -> string {
    Compiler :: #import "Compiler";
    for arg: Compiler.get_build_options().compile_time_command_line {
        if arg == "mrkn_backend=d3d12" return "Direct3D 12";
    }
    return "Vulkan";
}

expected_renderer :: () -> string {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count == 1 || (args.count == 2 && args[1] == "vulkan") return "Vulkan";
    check(args.count == 2 && args[1] == "d3d12", "expected vulkan or d3d12");
    return "Direct3D 12";
}

check_renderer :: (expected: string, info: string, log := true) {
    vulkan := Win.GetModuleHandleA("vulkan-1.dll") != null;
    direct3d := Win.GetModuleHandleA("d3d12.dll") != null;
    if log print("%\nLoaded vulkan-1.dll % d3d12.dll %\n", info, vulkan, direct3d);
    check(begins_with(info, tprint("% ", expected)), tprint("expected % renderer, got %", expected, info));
    check(ifx expected == "Vulkan" then vulkan else direct3d, tprint("missing % runtime", expected));
}
