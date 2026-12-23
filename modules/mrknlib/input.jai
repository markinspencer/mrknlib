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
    if window.handle == null || window.reader != .LIBRARY return;

    clear_input_edges();
    event: SDL_Event;
    while SDL_PollEvent(*event) apply_event(*event);
}

sdl_events :: #import "mrknlib/sdl_events"(Button_State);

#scope_file

#import "Extensions/SDL3";

platform :: #import "mrknlib/platform"(Button_State);
using platform;
