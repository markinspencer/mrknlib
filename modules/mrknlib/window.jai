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
    if down state.pressed = true;
    else state.released = true;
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

present_clear :: (color: Color) -> bool, string {
    if window.handle == null return false, "Open a window before drawing.";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "";
    window.stop_renderer = backend.shutdown;
    return backend.present(window.handle, width, height, .[color.red, color.green, color.blue, color.alpha]);
}

renderer_info :: () -> string {
    return backend.description();
}

close_window :: () {
    if window.handle == null return;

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

backend :: #import "mrknlib/vulkan";

Window_State :: struct {
    handle: *SDL_Window;
    close_requested: bool;
    stop_renderer: #type () -> string;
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
