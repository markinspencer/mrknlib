#module_parameters(BUTTON_STATE: Type);

Window_State :: struct {
    handle: *SDL_Window;
    id: SDL_WindowID;
    close_requested: bool;
    reader: Event_Reader;
    stop_renderer: #type () -> string;
    clock: timing.Frame_Clock;
}

window: Window_State;

Input_State :: struct {
    keys: [SDL_SCANCODE_COUNT] BUTTON_STATE;
    buttons: [SDL_BUTTON_X2 + 1] BUTTON_STATE;
    x, y: float32;
}

input: Input_State;

Event_Reader :: enum {
    LIBRARY;
    HOST_IDLE;
    HOST_POLL;
    HOST_READY;
}

clear_input_edges :: () {
    clear_edges(input.keys);
    clear_edges(input.buttons);
}

apply_event :: (event: *SDL_Event) {
    if event.type == SDL_EVENT_QUIT ||
        (event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED && event.window.windowID == window.id) {
        window.close_requested = true;
    } else {
        record_input_event(event, window.id);
    }
}

#scope_file

#import "Extensions/SDL3";
timing :: #import "mrknlib/timing";

clear_edges :: (states: [] BUTTON_STATE) {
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

set_held :: (state: *BUTTON_STATE, down: bool) {
    if state.held == down return;
    state.held = down;
    if down {
        state.pressed = true;
        state.press_count += 1;
    } else {
        state.released = true;
    }
}
