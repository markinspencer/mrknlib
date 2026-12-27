load_image_from_screen :: () -> Image, string {
    image, error := read_window("load_image_from_screen");
    if error log_error("%", error);
    return image, error;
}

take_screenshot :: (file_name: string) -> bool, string {
    error := save_window(file_name);
    if error log_error("%", error);
    return !error, error;
}

#scope_module

remember_screenshot_folder :: () {
    push_allocator(context.default_allocator);
    screenshot_folder = get_working_directory();
}

forget_screenshot_folder :: () {
    free(screenshot_folder,, context.default_allocator);
    screenshot_folder = "";
}

#scope_file

#import "Basic";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;

NO_PICTURE :: "The window has not shown a frame yet. Read it after the first end_drawing().";
LOST_PICTURE :: "The renderer had to restart after an error, so the last picture is gone. Read it after the next end_drawing().";

screenshot_folder: string;

read_window :: ($operation: string) -> Image, error: string {
    #if D3D12 {
        return .{}, needs_vulkan(operation);
    } else {
        if window.handle == null return .{}, NO_WINDOW;
        #run { backend.keeps_shown_frames = true; }
        width, height, unreadable := backend.shown_frame_size();
        if unreadable return .{}, unreadable;
        if !width return .{}, ifx window.clock.presentation_count then LOST_PICTURE else NO_PICTURE;
        image, error := blank_image(width, height);
        if error return .{}, error;
        ok:, error = backend.read_shown_frame(image.data);
        if !ok unload_image(image);
        return image, error;
    }
}

save_window :: (file_name: string) -> error: string {
    image, error := read_window("take_screenshot");
    if error return error;
    defer unload_image(image);
    path := ifx is_path_absolute(file_name) then file_name else tprint("%/%", screenshot_folder, file_name);
    _, error = export_image(image, path);
    return error;
}
