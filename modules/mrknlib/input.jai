KeyboardKey :: platform.KeyboardKey;
MouseButton :: platform.MouseButton;

MouseCursor :: enum u8 {
    DEFAULT;
    ARROW;
    IBEAM;
    CROSSHAIR;
    POINTING_HAND;
    RESIZE_EW;
    RESIZE_NS;
    RESIZE_NWSE;
    RESIZE_NESW;
    RESIZE_ALL;
    NOT_ALLOWED;
}

key_state :: (key: KeyboardKey) -> KeyState {
    code := cast(u32) key;
    if code >= input.keys.count return .{};
    return input.keys[code];
}

is_key_pressed :: (key: KeyboardKey) -> bool {
    return key_state(key).pressed;
}

is_key_pressed_repeat :: (key: KeyboardKey) -> bool {
    code := cast(u32) key;
    return code < input.key_repeats.count && input.key_repeats[code] > 0;
}

is_key_down :: (key: KeyboardKey) -> bool {
    return key_state(key).held;
}

is_key_released :: (key: KeyboardKey) -> bool {
    return key_state(key).released;
}

is_key_up :: (key: KeyboardKey) -> bool {
    return !key_state(key).held;
}

get_key_pressed :: () -> KeyboardKey {
    return cast(KeyboardKey) take_code(*input.pressed_keys);
}

get_char_pressed :: () -> u32 {
    return take_code(*input.characters);
}

set_text_input :: (enabled: bool) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    changed := ifx enabled then SDL_StartTextInput(window.handle) else SDL_StopTextInput(window.handle);
    if !changed return false, sdl_failure("change text input");
    input.text_enabled = enabled;
    return true, "";
}

get_key_name :: (key: KeyboardKey) -> string {
    if window.handle == null return "";

    push_allocator(temp);
    code := SDL_GetKeyFromScancode(scancode_from_key(key), SDL_KMOD_NONE, false);
    if is_printable(code) return character_utf32_to_utf8(code);
    return copy_string(to_string(SDL_GetKeyName(code)));
}

set_exit_key :: (key: KeyboardKey) {
    if window.handle != null input.exit_key = key;
}

mouse_button_state :: (button: MouseButton) -> KeyState {
    code := cast(u8) button;
    if code >= input.buttons.count return .{};
    return input.buttons[code];
}

is_mouse_button_pressed :: (button: MouseButton) -> bool {
    return mouse_button_state(button).pressed;
}

is_mouse_button_down :: (button: MouseButton) -> bool {
    return mouse_button_state(button).held;
}

is_mouse_button_released :: (button: MouseButton) -> bool {
    return mouse_button_state(button).released;
}

is_mouse_button_up :: (button: MouseButton) -> bool {
    return !mouse_button_state(button).held;
}

get_mouse_x :: () -> s32 {
    return cast(s32) get_mouse_position().x;
}

get_mouse_y :: () -> s32 {
    return cast(s32) get_mouse_position().y;
}

get_mouse_position :: () -> Vector2 {
    return .{(input.x + input.offset_x) * input.scale_x, (input.y + input.offset_y) * input.scale_y};
}

get_mouse_delta :: () -> Vector2 {
    return .{input.motion_x, input.motion_y};
}

set_mouse_position :: (x: int, y: int) {
    if window.handle == null return;

    input.x = xx x;
    input.y = xx y;
    SDL_WarpMouseInWindow(window.handle, input.x, input.y);
}

set_mouse_offset :: (offset_x: int, offset_y: int) {
    if window.handle == null return;

    input.offset_x = xx offset_x;
    input.offset_y = xx offset_y;
}

set_mouse_scale :: (scale_x: float32, scale_y: float32) {
    if window.handle == null return;

    input.scale_x = scale_x;
    input.scale_y = scale_y;
}

get_mouse_wheel_move :: () -> float32 {
    return ifx Math.abs(input.wheel_x) > Math.abs(input.wheel_y) then input.wheel_x else input.wheel_y;
}

get_mouse_wheel_move_v :: () -> Vector2 {
    return .{input.wheel_x, input.wheel_y};
}

show_cursor :: () -> bool, string {
    return change_cursor_visibility(hidden = false);
}

hide_cursor :: () -> bool, string {
    return change_cursor_visibility(hidden = true);
}

is_cursor_hidden :: () -> bool {
    return input.cursor_hidden || input.cursor_locked;
}

enable_cursor :: () -> bool, string {
    locked_ok, locked_error := change_cursor_lock(locked = false);
    if !locked_ok return false, locked_error;
    return change_cursor_visibility(hidden = false);
}

disable_cursor :: () -> bool, string {
    return change_cursor_lock(locked = true);
}

is_cursor_on_screen :: () -> bool {
    return input.pointer_inside;
}

set_mouse_cursor :: (cursor: MouseCursor) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    shape, error := system_cursor(cursor);
    if error return false, error;
    if !SDL_SetCursor(shape) return false, sdl_failure("change the mouse cursor");
    return true, "";
}

is_file_dropped :: () -> bool {
    return input.dropped_files.count > 0;
}

load_dropped_files :: () -> [] string {
    return input.dropped_files;
}

unload_dropped_files :: (files: [] string) {
    if files release_dropped_files();
}

get_clipboard_text :: () -> string, string {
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
    if !SDL_SetClipboardText(c_text) {
        if begins_with(to_string(SDL_GetError()), "Couldn't open clipboard") return false, CLIPBOARD_TAKEN;
        return false, sdl_failure("write the clipboard");
    }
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

poll_input_events :: () {
    if window.handle != null && window.reader == .LIBRARY read_events(rest_while_minimized = CUSTOM_FRAME_CONTROL);
}

enable_event_waiting :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if window.reader != .LIBRARY return false, "This program reads the events itself, so it waits for them itself.";
    if window.event_waiting == .OFF window.event_waiting = .AFTER_NEXT_POLL;
    return true, "";
}

disable_event_waiting :: () {
    window.event_waiting = .OFF;
}

#scope_file

#import "Basic";
#import "String";
#import "Unicode";
#import "Extensions/SDL3";

Math :: #import "Math";
platform :: #import "mrknlib/platform";
using platform;

CLIPBOARD_TAKEN :: "Another program is using the clipboard. Try again in a moment.";
DELETE_BYTE :: 0x7f;
LAST_CODE_POINT :: 0x10ffff;

is_printable :: (code: SDL_Keycode) -> bool {
    return code > #char " " && code <= LAST_CODE_POINT && code != SDLK_DELETE;
}

change_cursor_visibility :: (hidden: bool) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    changed := ifx hidden then SDL_HideCursor() else SDL_ShowCursor();
    if !changed return false, sdl_failure("change cursor visibility");
    input.cursor_hidden = hidden;
    return true, "";
}

change_cursor_lock :: (locked: bool) -> bool, string {
    if window.handle == null return false, NO_WINDOW;

    width, height := window_size();
    set_mouse_position(width / 2, height / 2);
    if !SDL_SetWindowRelativeMouseMode(window.handle, locked) return false, sdl_failure("change the cursor lock");
    input.cursor_locked = locked;
    return true, "";
}

SYSTEM_CURSORS :: SDL_SystemCursor.[
    .DEFAULT, .DEFAULT, .TEXT, .CROSSHAIR, .POINTER,
    .EW_RESIZE, .NS_RESIZE, .NWSE_RESIZE, .NESW_RESIZE, .MOVE, .NOT_ALLOWED
];

system_cursor :: (cursor: MouseCursor) -> *SDL_Cursor, string {
    if cast(s64) cursor >= SYSTEM_CURSORS.count return null, "Choose a cursor listed in MouseCursor.";

    shape := SYSTEM_CURSORS[cast(s64) cursor];
    if shape == .DEFAULT return SDL_GetDefaultCursor(), "";
    created := *input.cursors[cast(s64) shape];
    if !created.* created.* = SDL_CreateSystemCursor(shape);
    if !created.* return null, sdl_failure("create the mouse cursor");
    return created.*, "";
}

has_web_or_mail_scheme :: (url: string) -> bool {
    for scheme: string.["http://", "https://", "mailto:"] if begins_with_nocase(url, scheme) return true;
    return false;
}
