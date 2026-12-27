ConfigFlags :: platform.ConfigFlags;

set_config_flags :: (flags: ConfigFlags) {
    requested_flags |= flags;
}

init_window :: (width: s32, height: s32, title: string) -> bool, string {
    ok, error := create_window(width, height, title, .LIBRARY);
    if !ok log_error("%", error);
    return ok, error;
}

init_window_for_host_events :: (width: s32, height: s32, title: string) -> bool, string {
    ok, error := create_window(width, height, title, .HOST_IDLE);
    if !ok log_error("%", error);
    return ok, error;
}

window_should_close :: () -> bool {
    return window.handle == null || window.close_requested;
}

get_screen_width :: () -> s32 {
    width := window_size();
    return width;
}

get_screen_height :: () -> s32 {
    _, height := window_size();
    return height;
}

get_render_width :: () -> s32 {
    width := render_size();
    return width;
}

get_render_height :: () -> s32 {
    _, height := render_size();
    return height;
}

RendererBackend :: renderer_types.RendererBackend;
SwapchainFormat :: renderer_types.SwapchainFormat;
RendererInfo :: renderer_types.RendererInfo;
renderer_description :: renderer_types.renderer_description;

renderer_info :: () -> RendererInfo {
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

get_frame_time :: () -> float32 {
    return cast(float32) timing.seconds(window.clock.delta_ns);
}

get_time :: seconds_since_init;

get_fps :: () -> s32 {
    return timing.presentation_rate(*window.clock);
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

renderer_types :: #import "mrknlib/renderer_types";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
timing :: #import "mrknlib/timing";

requested_flags: ConfigFlags;

SUPPORTED_FLAGS :: ConfigFlags.WINDOW_RESIZABLE | .VSYNC_HINT | .WINDOW_ALWAYS_RUN | .WINDOW_HIGHDPI;

render_size :: () -> s32, s32 {
    if frame.output_id return cast(s32) frame.width, cast(s32) frame.height;
    width, height := drawable_size();
    return width, height;
}

create_window :: (width: s32, height: s32, title: string, reader: Event_Reader) -> bool, string {
    if window.handle != null return false, "Close the current window before opening another.";
    unsupported := requested_flags & ~SUPPORTED_FLAGS;
    if unsupported {
        requested_flags &= SUPPORTED_FLAGS;
        return false, tprint("These window flags are not supported yet: %.", unsupported);
    }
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

    flags := SDL_WindowFlags.HIGH_PIXEL_DENSITY;
    if requested_flags & .WINDOW_RESIZABLE flags |= .RESIZABLE;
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
    window.flags = requested_flags;
    window.clock.ready_ns = timing.now_ns();
    input.text_enabled = SDL_StartTextInput(handle);
    get_time();
    start_gamepads();
    return true, "";
}

quit_sdl_if_idle :: (reader: Event_Reader) {
    if reader == .LIBRARY && !SDL_WasInit(0) SDL_Quit();
}
