#import "Basic";
#import "String";
backend :: #import "mrknlib/vulkan";
mrknlib :: #import "mrknlib";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

main :: () {
    opened, reason := mrknlib.open_window("mrknlib surface recovery", 400, 240);
    check(opened, reason);
    ok, error := backend.present(null, 200, 120, .[17, 83, 211, 255]);
    check(!ok && contains(error, "surface") && !mrknlib.renderer_info().active, tprint("expected surface failure, got %", error));
    print("expected failure %\n", error);

    mrknlib.poll_events();
    ok, error = mrknlib.present_clear(.{17, 83, 211, 255});
    check(ok && !error && mrknlib.renderer_info().active, tprint("retry failed %", error));
    print("recovered %\n", mrknlib.renderer_description(mrknlib.renderer_info()));
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active, "renderer still active after closing window");
    print("PASS Vulkan surface recovery\n");
}
