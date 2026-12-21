open_window :: (title: string, width: s32, height: s32) -> bool, string {
    if window.handle != null return false, "Close the current window before opening another.";
    if width <= 0 || height <= 0 return false, "Window width and height must be positive.";
    for byte: title if byte == 0 return false, "Window title cannot contain a null byte.";

    SDL_SetMainReady();
    if SDL_WasInit(.VIDEO) return false, "Close the existing SDL video session before opening a window.";
    if !SDL_Init(.VIDEO) return startup_error("Could not initialize SDL video");

    flags: SDL_WindowFlags = .RESIZABLE | .HIGH_PIXEL_DENSITY | .VULKAN;
    window.handle = SDL_CreateWindow(temp_c_string(title), width, height, flags);
    if window.handle == null return startup_error("Could not create a Vulkan window");

    return true, "";
}

poll_events :: () {
    if window.handle == null return;

    event: SDL_Event;
    while SDL_PollEvent(*event) {
        if event.type == SDL_EVENT_QUIT window.close_requested = true;
        if event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED && event.window.windowID == SDL_GetWindowID(window.handle) {
            window.close_requested = true;
        }
    }
}

window_should_close :: () -> bool {
    return window.handle == null || window.close_requested;
}

window_size :: () -> s32, s32 {
    width, height: s32;
    if window.handle == null || !SDL_GetWindowSize(window.handle, *width, *height) return 0, 0;
    return width, height;
}

drawable_size :: () -> s32, s32 {
    if window.handle == null || SDL_GetWindowFlags(window.handle) & .MINIMIZED return 0, 0;

    width, height: s32;
    if !SDL_GetWindowSizeInPixels(window.handle, *width, *height) return 0, 0;
    return width, height;
}

present_clear :: (color: Color) -> bool, string {
    if window.handle == null return false, "Open a window before drawing.";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "The window has no drawable pixels.";
    window.stop_renderer = backend.shutdown;
    return backend.present(window.handle, width, height, .[color.red, color.green, color.blue, color.alpha]);
}

renderer_info :: () -> string {
    return backend.description();
}

close_window :: () {
    if window.handle == null return;

    if window.stop_renderer != null window.stop_renderer();
    SDL_DestroyWindow(window.handle);
    window = .{};
    quit_video();
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

backend :: #import "mrknlib/vulkan";

Window_State :: struct {
    handle: *SDL_Window;
    close_requested: bool;
    stop_renderer: #type ();
}

window: Window_State;

startup_error :: (operation: string) -> bool, string {
    message := tprint("% (%).", operation, to_string(SDL_GetError()));
    quit_video();
    return false, message;
}

quit_video :: () {
    if SDL_WasInit(.VIDEO) SDL_QuitSubSystem(.VIDEO);
    if !SDL_WasInit(0) SDL_Quit();
}
