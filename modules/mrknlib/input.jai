Key :: enum u32 {
    NONE :: 0;
    A :: SDL_SCANCODE_A; B; C; D; E; F; G; H; I; J; K; L; M;
    N; O; P; Q; R; S; T; U; V; W; X; Y; Z;
    _1 :: SDL_SCANCODE_1; _2; _3; _4; _5; _6; _7; _8; _9; _0;
    ENTER :: SDL_SCANCODE_RETURN; ESCAPE; BACKSPACE; TAB; SPACE;
    F1 :: SDL_SCANCODE_F1; F2; F3; F4; F5; F6; F7; F8; F9; F10; F11; F12;
    INSERT :: SDL_SCANCODE_INSERT; HOME; PAGE_UP; DELETE; END; PAGE_DOWN;
    RIGHT :: SDL_SCANCODE_RIGHT; LEFT; DOWN; UP;
    LEFT_CTRL :: SDL_SCANCODE_LCTRL; LEFT_SHIFT; LEFT_ALT; LEFT_GUI;
    RIGHT_CTRL :: SDL_SCANCODE_RCTRL; RIGHT_SHIFT; RIGHT_ALT; RIGHT_GUI;
    MINUS :: SDL_SCANCODE_MINUS; EQUAL; LEFT_BRACKET; RIGHT_BRACKET; BACKSLASH;
    SEMICOLON :: SDL_SCANCODE_SEMICOLON; APOSTROPHE; GRAVE; COMMA; PERIOD; SLASH; CAPS_LOCK;
    PRINT_SCREEN :: SDL_SCANCODE_PRINTSCREEN; SCROLL_LOCK; PAUSE;
    NUM_LOCK :: SDL_SCANCODE_NUMLOCKCLEAR; KP_DIVIDE; KP_MULTIPLY; KP_SUBTRACT; KP_ADD; KP_ENTER;
    KP_1; KP_2; KP_3; KP_4; KP_5; KP_6; KP_7; KP_8; KP_9; KP_0; KP_DECIMAL;
    KB_MENU :: SDL_SCANCODE_APPLICATION;
    KP_EQUAL :: SDL_SCANCODE_KP_EQUALS;
    VOLUME_UP :: SDL_SCANCODE_VOLUMEUP; VOLUME_DOWN;
    BACK :: SDL_SCANCODE_AC_BACK;
}

Mouse_Button :: enum u8 {
    LEFT   :: SDL_BUTTON_LEFT;
    MIDDLE :: SDL_BUTTON_MIDDLE;
    RIGHT  :: SDL_BUTTON_RIGHT;
    X1     :: SDL_BUTTON_X1;
    X2     :: SDL_BUTTON_X2;
}

Cursor_Shape :: enum u32 {
    DEFAULT       :: SDL_SYSTEM_CURSOR_DEFAULT;
    IBEAM         :: SDL_SYSTEM_CURSOR_TEXT;
    CROSSHAIR     :: SDL_SYSTEM_CURSOR_CROSSHAIR;
    POINTING_HAND :: SDL_SYSTEM_CURSOR_POINTER;
    RESIZE_EW     :: SDL_SYSTEM_CURSOR_EW_RESIZE;
    RESIZE_NS     :: SDL_SYSTEM_CURSOR_NS_RESIZE;
    RESIZE_NWSE   :: SDL_SYSTEM_CURSOR_NWSE_RESIZE;
    RESIZE_NESW   :: SDL_SYSTEM_CURSOR_NESW_RESIZE;
    RESIZE_ALL    :: SDL_SYSTEM_CURSOR_MOVE;
    NOT_ALLOWED   :: SDL_SYSTEM_CURSOR_NOT_ALLOWED;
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

key_repeat_count :: (key: Key) -> u32 {
    code := cast(u32) key;
    if code >= input.key_repeats.count return 0;
    return input.key_repeats[code];
}

next_pressed_key :: () -> Key, bool {
    code, ok := take_code(*input.pressed_keys);
    return cast(Key) code, ok;
}

next_character :: () -> u32, bool {
    return take_code(*input.characters);
}

set_text_input :: (enabled: bool) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    changed := ifx enabled then SDL_StartTextInput(window.handle) else SDL_StopTextInput(window.handle);
    if !changed return false, sdl_failure("change text input");
    input.text_enabled = enabled;
    return true, "";
}

key_name :: (key: Key) -> string {
    if window.handle == null return "";

    push_allocator(temp);
    code := SDL_GetKeyFromScancode(cast(SDL_Scancode) key, SDL_KMOD_NONE, false);
    if is_printable(code) return character_utf32_to_utf8(code);
    return copy_string(to_string(SDL_GetKeyName(code)));
}

set_exit_key :: (key: Key) {
    if window.handle != null input.exit_key = cast(u32) key;
}

mouse_button_state :: (button: Mouse_Button) -> Button_State {
    code := cast(u8) button;
    if code >= input.buttons.count return .{};
    return input.buttons[code];
}

pointer_position :: () -> float32, float32 {
    return (input.x + input.offset_x) * input.scale_x, (input.y + input.offset_y) * input.scale_y;
}

pointer_delta :: () -> float32, float32 {
    return input.motion_x * input.scale_x, input.motion_y * input.scale_y;
}

set_pointer_transform :: (offset: Vec2 = .{}, scale: Vec2 = .{1, 1}) {
    if window.handle == null return;

    input.offset_x = offset.x;
    input.offset_y = offset.y;
    input.scale_x = scale.x;
    input.scale_y = scale.y;
}

set_pointer_position :: (x: float32, y: float32) {
    if window.handle == null || !is_finite(x) || !is_finite(y) return;

    SDL_WarpMouseInWindow(window.handle, x, y);
    input.x = x;
    input.y = y;
}

pointer_in_window :: () -> bool {
    return input.pointer_inside;
}

wheel_movement :: () -> float32, float32 {
    return input.wheel_x, input.wheel_y;
}

dominant_wheel_movement :: () -> float32 {
    return ifx abs(input.wheel_x) > abs(input.wheel_y) then input.wheel_x else input.wheel_y;
}

set_cursor_visible :: (visible: bool) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    changed := ifx visible then SDL_ShowCursor() else SDL_HideCursor();
    if !changed return false, sdl_failure("change cursor visibility");
    input.cursor_hidden = !visible;
    return true, "";
}

set_cursor_locked :: (locked: bool) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    if !SDL_SetWindowRelativeMouseMode(window.handle, locked) return false, sdl_failure("change the cursor lock");
    input.cursor_locked = locked;
    return true, "";
}

cursor_hidden :: () -> bool {
    return input.cursor_hidden || input.cursor_locked;
}

set_cursor_shape :: (shape: Cursor_Shape) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    cursor, error := system_cursor(shape);
    if error return false, error;
    if !SDL_SetCursor(cursor) return false, sdl_failure("change the cursor shape");
    return true, "";
}

dropped_files :: () -> [] string {
    return input.dropped_files;
}

clipboard_text :: () -> string, string {
    if window.handle == null return "", NO_WINDOW;

    SDL_ClearError();
    data := SDL_GetClipboardText();
    defer SDL_free(data);
    text := to_string(data);
    if !text && to_string(SDL_GetError()) return "", sdl_failure("read the clipboard");
    return copy_string(text), "";
}

set_clipboard_text :: (text: string) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    for byte: text if byte == 0 return false, "Clipboard text cannot contain a null byte.";

    c_text := to_c_string(text);
    defer free(c_text);
    if !SDL_SetClipboardText(c_text) return false, sdl_failure("write the clipboard");
    return true, "";
}

open_url :: (url: string) -> bool, string {
    if !has_web_or_mail_scheme(url) return false, "A URL must start with http://, https:// or mailto:.";
    for byte: url if byte <= #char " " || byte == #char "\"" || byte == DELETE_BYTE {
        return false, "A URL cannot contain spaces, control characters or double quotes.";
    }

    if !SDL_OpenURL(temp_c_string(url)) return false, sdl_failure("open the URL");
    return true, "";
}

poll_events :: () {
    if window.handle == null || window.reader != .LIBRARY return;

    clear_poll_state();
    event: SDL_Event;
    while SDL_PollEvent(*event) apply_event(*event);
}

sdl_events :: #import "mrknlib/sdl_events"(Button_State);

#scope_file

#import "Basic";
#import "Math";
#import "String";
#import "Unicode";
#import "Extensions/SDL3";

platform :: #import "mrknlib/platform"(Button_State);
using platform;

NO_WINDOW :: "Open a window first.";
DELETE_BYTE :: 0x7f;
LAST_CODE_POINT :: 0x10ffff;

sdl_failure :: (action: string) -> string {
    return tprint("Could not % (%).", action, to_string(SDL_GetError()));
}

is_printable :: (code: SDL_Keycode) -> bool {
    return code > #char " " && code <= LAST_CODE_POINT && code != SDLK_DELETE;
}

system_cursor :: (shape: Cursor_Shape) -> *SDL_Cursor, string {
    if shape == .DEFAULT return SDL_GetDefaultCursor(), "";

    index := cast(u32) shape;
    if index >= input.cursors.count return null, "Choose a shape listed in Cursor_Shape.";
    if !input.cursors[index] {
        input.cursors[index] = SDL_CreateSystemCursor(cast(SDL_SystemCursor) shape);
        if !input.cursors[index] return null, sdl_failure("create the cursor shape");
    }
    return input.cursors[index], "";
}

has_web_or_mail_scheme :: (url: string) -> bool {
    for scheme: string.["http://", "https://", "mailto:"] if begins_with_nocase(url, scheme) return true;
    return false;
}
