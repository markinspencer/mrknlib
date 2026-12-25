open_window :: (title: string, width: s32, height: s32) -> bool, string {
    return create_window(title, width, height, .LIBRARY);
}

open_window_for_host_events :: (title: string, width: s32, height: s32) -> bool, string {
    return create_window(title, width, height, .HOST_IDLE);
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

Renderer_Backend :: renderer_types.Renderer_Backend;
Swapchain_Format :: renderer_types.Swapchain_Format;
Renderer_Info :: renderer_types.Renderer_Info;
renderer_description :: renderer_types.renderer_description;

renderer_info :: () -> Renderer_Info {
    return backend.renderer_info();
}

close_window :: () {
    if window.handle == null return;

    release_frame_storage();
    if window.stop_renderer != null {
        error := window.stop_renderer();
        if error {
            log_error("%", error);
            return;
        }
    }
    reader := window.reader;
    release_input();
    SDL_DestroyWindow(window.handle);
    window = .{};
    SDL_QuitSubSystem(.VIDEO);
    quit_sdl_if_idle(reader);
}

set_target_fps :: (fps: s32) {
    if window.handle != null timing.limit(*window.clock, fps);
}

frame_time :: () -> float64 {
    return timing.seconds(window.clock.delta_ns);
}

elapsed_time :: () -> float64 {
    if window.handle == null return 0;
    return timing.seconds(timing.now_ns() - window.clock.opened_ns);
}

fps :: () -> s32 {
    return timing.presentation_rate(*window.clock);
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

renderer_types :: #import "mrknlib/renderer_types";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;
platform :: #import "mrknlib/platform"(Button_State);
using platform;
timing :: #import "mrknlib/timing";

create_window :: (title: string, width: s32, height: s32, reader: Event_Reader) -> bool, string {
    if window.handle != null return false, "Close the current window before opening another.";
    if width <= 0 || height <= 0 return false, "Window width and height must be positive.";
    for byte: title if byte == 0 return false, "Window title cannot contain a null byte.";

    SDL_SetMainReady();
    if reader == .LIBRARY && SDL_WasInit(.VIDEO) {
        return false, "Close the existing SDL video session before opening a window.";
    }
    video_initialized := SDL_InitSubSystem(.VIDEO);
    defer if window.handle == null {
        if video_initialized SDL_QuitSubSystem(.VIDEO);
        quit_sdl_if_idle(reader);
    }
    if !video_initialized {
        return false, tprint("Could not initialize SDL video (%).", to_string(SDL_GetError()));
    }

    flags: SDL_WindowFlags = .RESIZABLE | .HIGH_PIXEL_DENSITY;
    #if !D3D12 flags |= .VULKAN;
    handle := SDL_CreateWindow(temp_c_string(title), width, height, flags);
    if handle == null {
        #if D3D12 operation :: "Could not create a Direct3D 12 window";
        else operation :: "Could not create a Vulkan window";

        return false, tprint("% (%).", operation, to_string(SDL_GetError()));
    }

    window.handle = handle;
    window.id = SDL_GetWindowID(handle);
    window.reader = reader;
    window.clock.opened_ns = timing.now_ns();
    start_gamepads();
    return true, "";
}

quit_sdl_if_idle :: (reader: Event_Reader) {
    if reader == .LIBRARY && !SDL_WasInit(0) SDL_Quit();
}
