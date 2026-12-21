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

#load "input.jai";

key_state :: (key: Key) -> Button_State {
    code := cast(u32) key;
    if code >= input.keys.count return .{};
    return input.keys[code];
}

mouse_button_state :: (button: Mouse_Button) -> Button_State {
    code := cast(u8) button;
    if code >= input.buttons.count return .{};
    return input.buttons[code];
}

pointer_position :: () -> float32, float32 {
    return input.x, input.y;
}

#scope_file

Input_State :: struct {
    keys: [SDL_SCANCODE_COUNT] Button_State;
    buttons: [SDL_BUTTON_X2 + 1] Button_State;
    x, y: float32;
}

input: Input_State;

clear_edges :: (states: [] Button_State) {
    for *state: states {
        state.pressed = false;
        state.released = false;
        state.press_count = 0;
    }
}

record_input_event :: (event: *SDL_Event, id: SDL_WindowID) {
    if event.type == SDL_EVENT_KEY_DOWN || event.type == SDL_EVENT_KEY_UP {
        if event.key.windowID != id || event.key.repeat return;
        code := cast(u32) event.key.scancode;
        if code < input.keys.count set_held(*input.keys[code], event.type == SDL_EVENT_KEY_DOWN);
    } else if event.type == SDL_EVENT_MOUSE_BUTTON_DOWN || event.type == SDL_EVENT_MOUSE_BUTTON_UP {
        if event.button.windowID != id return;
        code := event.button.button;
        if code < input.buttons.count set_held(*input.buttons[code], event.type == SDL_EVENT_MOUSE_BUTTON_DOWN);
        input.x = event.button.x;
        input.y = event.button.y;
    } else if event.type == SDL_EVENT_MOUSE_MOTION && event.motion.windowID == id {
        input.x = event.motion.x;
        input.y = event.motion.y;
    } else if event.type == SDL_EVENT_WINDOW_FOCUS_LOST && event.window.windowID == id {
        for *state: input.keys set_held(state, false);
        for *state: input.buttons set_held(state, false);
    }
}

set_held :: (state: *Button_State, down: bool) {
    if state.held == down return;
    state.held = down;
    if down {
        state.pressed = true;
        state.press_count += 1;
    } else {
        state.released = true;
    }
}

#scope_export

poll_events :: () {
    if window.handle == null return;

    clear_edges(input.keys);
    clear_edges(input.buttons);
    id := SDL_GetWindowID(window.handle);
    event: SDL_Event;
    while SDL_PollEvent(*event) {
        if event.type == SDL_EVENT_QUIT ||
            (event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED && event.window.windowID == id) {
            window.close_requested = true;
        } else {
            record_input_event(*event, id);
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

Frame_Stats :: struct {
    rectangle_calls: s64;
    native_draws: s64;
}

frame_stats :: () -> Frame_Stats {
    return frame.last_stats;
}

begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> bool, string {
    if window.handle == null return false, "Open a window before drawing.";
    if frame.active return false, "Call end_frame() before starting another frame.";
    if rectangle_batch_limit < 0 return false, "Rectangle batch limit must be zero or positive.";
    pixels_x, pixels_y := drawable_size();
    if pixels_x <= 0 || pixels_y <= 0 return false, "";
    width, height := window_size();
    if width <= 0 || height <= 0 return false, "";

    frame.active = true;
    frame.background = background;
    frame.width = cast(float32) width;
    frame.height = cast(float32) height;
    frame.batch_limit = cast(u32) rectangle_batch_limit;
    frame.rectangle_calls = 0;
    frame.rectangles.count = 0;
    if !frame.rectangles.data frame.rectangles.allocator = context.default_allocator;
    return true, "";
}

draw_rectangle :: (x: float32, y: float32, width: float32, height: float32, color: Color) {
    if !frame.active return;
    frame.rectangle_calls += 1;
    if width <= 0 || height <= 0 return;
    if !Math.is_finite(x) || !Math.is_finite(y) || !Math.is_finite(width) || !Math.is_finite(height) return;

    left := max(x, 0.0);
    top := max(y, 0.0);
    right := min(x + width, frame.width);
    bottom := min(y + height, frame.height);
    if right <= left || bottom <= top return;

    left = 2 * left / frame.width - 1;
    right = 2 * right / frame.width - 1;
    top = 2 * top / frame.height - 1;
    bottom = 2 * bottom / frame.height - 1;
    rgba := color_bytes(color);
    top_left: backend.Vertex = .{.[left, top], rgba};
    top_right: backend.Vertex = .{.[right, top], rgba};
    bottom_right: backend.Vertex = .{.[right, bottom], rgba};
    bottom_left: backend.Vertex = .{.[left, bottom], rgba};
    rectangle: backend.Rectangle = .[top_left, top_right, bottom_right, top_left, bottom_right, bottom_left];
    array_add(*frame.rectangles, rectangle);
}

end_frame :: () -> bool, string {
    if !frame.active return false, "Call begin_frame() before end_frame().";
    frame.active = false;
    frame.last_stats = .{rectangle_calls = frame.rectangle_calls};
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "";

    window.stop_renderer = backend.shutdown;
    presented, error, draws := backend.present(window.handle, width, height, color_bytes(frame.background),
                                              frame.rectangles, frame.batch_limit);
    frame.last_stats.native_draws = draws;
    return presented, error;
}

present_clear :: (color: Color) -> bool, string {
    ok, error := begin_frame(color);
    if !ok return false, error;
    return end_frame();
}

renderer_info :: () -> string {
    return backend.description();
}

close_window :: () {
    if window.handle == null return;

    array_free(frame.rectangles);
    frame = .{};
    if window.stop_renderer != null {
        error := window.stop_renderer();
        if error {
            log_error("%", error);
            return;
        }
    }
    SDL_DestroyWindow(window.handle);
    window = .{};
    input = .{};
    quit_video();
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

Math :: #import "Math";
backend :: #import "mrknlib/vulkan";

Window_State :: struct {
    handle: *SDL_Window;
    close_requested: bool;
    stop_renderer: #type () -> string;
}

window: Window_State;

Frame :: struct {
    active: bool;
    background: Color;
    width, height: float32;
    rectangles: [..] backend.Rectangle;
    batch_limit: u32;
    rectangle_calls: s64;
    last_stats: Frame_Stats;
}

frame: Frame;

color_bytes :: (color: Color) -> [4] u8 {
    return .[color.red, color.green, color.blue, color.alpha];
}

startup_error :: (operation: string) -> bool, string {
    message := tprint("% (%).", operation, to_string(SDL_GetError()));
    quit_video();
    return false, message;
}

quit_video :: () {
    if SDL_WasInit(.VIDEO) SDL_QuitSubSystem(.VIDEO);
    if !SDL_WasInit(0) SDL_Quit();
}
