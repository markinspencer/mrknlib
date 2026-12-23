Key :: enum u32 {
    A :: SDL_SCANCODE_A; B; C; D; E; F; G; H; I; J; K; L; M;
    N; O; P; Q; R; S; T; U; V; W; X; Y; Z;
    _1 :: SDL_SCANCODE_1; _2; _3; _4; _5; _6; _7; _8; _9; _0;
    ENTER :: SDL_SCANCODE_RETURN; ESCAPE; BACKSPACE; TAB; SPACE;
    F1 :: SDL_SCANCODE_F1; F2; F3; F4; F5; F6; F7; F8; F9; F10; F11; F12;
    INSERT :: SDL_SCANCODE_INSERT; HOME; PAGE_UP; DELETE; END; PAGE_DOWN;
    RIGHT :: SDL_SCANCODE_RIGHT; LEFT; DOWN; UP;
    LEFT_CTRL :: SDL_SCANCODE_LCTRL; LEFT_SHIFT; LEFT_ALT; LEFT_GUI;
    RIGHT_CTRL :: SDL_SCANCODE_RCTRL; RIGHT_SHIFT; RIGHT_ALT; RIGHT_GUI;
}

Mouse_Button :: enum u8 {
    LEFT   :: SDL_BUTTON_LEFT;
    MIDDLE :: SDL_BUTTON_MIDDLE;
    RIGHT  :: SDL_BUTTON_RIGHT;
    X1     :: SDL_BUTTON_X1;
    X2     :: SDL_BUTTON_X2;
}

Button_State :: struct {
    pressed: bool;
    held: bool;
    released: bool;
    press_count: u32;
}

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

#scope_file

#import "Extensions/SDL3";

platform :: #import "mrknlib/platform"(Button_State);
using platform;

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
