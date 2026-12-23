#module_parameters(BUTTON_STATE: Type);

Window_State :: struct {
    handle: *SDL_Window;
    close_requested: bool;
    stop_renderer: #type () -> string;
}

window: Window_State;

Input_State :: struct {
    keys: [SDL_SCANCODE_COUNT] BUTTON_STATE;
    buttons: [SDL_BUTTON_X2 + 1] BUTTON_STATE;
    x, y: float32;
}

input: Input_State;

#scope_file

#import "Extensions/SDL3";
