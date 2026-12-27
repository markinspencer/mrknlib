#import "Basic";
#import "String";
backend :: #import "mrknlib/vulkan";
mrknlib :: #import "mrknlib";
#load "present_clear.jai";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

main :: () {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    opened, reason := mrknlib.init_window(400, 240, "mrknlib surface recovery");
    check(opened, reason);
    ok, error := backend.present(null, 200, 120, .[17, 83, 211, 255]);
    check(!ok && contains(error, "surface") && !mrknlib.renderer_info().active, tprint("expected surface failure, got %", error));
    print("expected failure %\n", error);

    mrknlib.poll_input_events();
    ok, error = present_clear(.{17, 83, 211, 255});
    check(ok && !error && mrknlib.renderer_info().active, tprint("retry failed %", error));
    print("recovered %\n", mrknlib.renderer_description(mrknlib.renderer_info()));
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active, "renderer still active after closing window");
    print("PASS Vulkan surface recovery\n");
}
