MAX_GAMEPADS :: platform.MAX_GAMEPADS;
KeyState :: platform.KeyState;
GamepadButton :: platform.GamepadButton;
GamepadAxis :: platform.GamepadAxis;

is_gamepad_available :: (gamepad: s64) -> bool {
    return is_slot(gamepad) && platform.gamepad_is_connected(platform.input.gamepads[gamepad]);
}

get_gamepad_name :: (gamepad: s64) -> string {
    if !is_gamepad_available(gamepad) return "";
    handle := gamepad_handle(gamepad);
    if !handle return "Played gamepad";
    return copy_string(to_string(SDL_GetGamepadName(handle)),, temp);
}

gamepad_button_state :: (gamepad: s64, button: GamepadButton) -> KeyState {
    if !is_slot(gamepad) || !is_button(button) return .{};
    return platform.input.gamepads[gamepad].buttons[cast(u32) button];
}

is_gamepad_button_pressed :: (gamepad: s64, button: GamepadButton) -> bool {
    return gamepad_button_state(gamepad, button).pressed;
}

is_gamepad_button_down :: (gamepad: s64, button: GamepadButton) -> bool {
    return gamepad_button_state(gamepad, button).held;
}

is_gamepad_button_released :: (gamepad: s64, button: GamepadButton) -> bool {
    return gamepad_button_state(gamepad, button).released;
}

is_gamepad_button_up :: (gamepad: s64, button: GamepadButton) -> bool {
    return is_gamepad_available(gamepad) && is_button(button) && !gamepad_button_state(gamepad, button).held;
}

get_gamepad_button_pressed :: () -> GamepadButton, gamepad: s64 {
    return platform.input.pressed_gamepad_button, platform.input.pressed_gamepad;
}

get_gamepad_axis_movement :: (gamepad: s64, axis: GamepadAxis) -> float32 {
    code := cast(u32) axis;
    if code >= SDL_GAMEPAD_AXIS_COUNT return 0;
    return ifx is_slot(gamepad) then platform.input.gamepads[gamepad].axes[code] else platform.RESTING_AXES[code];
}

get_gamepad_axis_count :: (gamepad: s64) -> s64 {
    if !is_gamepad_available(gamepad) return 0;
    handle := gamepad_handle(gamepad);
    if !handle return SDL_GAMEPAD_AXIS_COUNT;

    count := 0;
    for 0..SDL_GAMEPAD_AXIS_COUNT - 1 if SDL_GamepadHasAxis(handle, cast(SDL_GamepadAxis) it) count += 1;
    return count;
}

set_gamepad_vibration :: (gamepad: s64, left_motor: float32, right_motor: float32, duration: float32) -> bool, string {
    if platform.window.handle == null return false, platform.NO_WINDOW;
    for float32.[left_motor, right_motor, duration] {
        if !Math.is_finite(it) || it < 0 return false, "Vibration needs finite strengths and a finite duration of at least 0.";
    }
    if !is_gamepad_available(gamepad) return false, tprint("There is no gamepad %.", gamepad);

    low := motor_strength(left_motor);
    high := motor_strength(right_motor);
    milliseconds: u32;
    if duration > 0 milliseconds = cast(u32) max(min(duration, MAX_VIBRATION_SECONDS) * 1000, 1);
    else low, high = 0;

    handle := gamepad_handle(gamepad);
    if !handle {
        if !low && !high return true, "";
        return false, tprint("The played gamepad % has no motors.", gamepad);
    }
    if SDL_RumbleGamepad(handle, low, high, milliseconds) return true, "";
    return false, tprint("Could not vibrate the gamepad (%).", to_string(SDL_GetError()));
}

set_gamepad_mappings :: (mappings: string) -> count: s64, error: string {
    if platform.window.handle == null return 0, platform.NO_WINDOW;
    if !platform.input.gamepads_started return 0, "Gamepad support did not start with this window.";
    for byte: mappings if byte == 0 return 0, "Gamepad mappings cannot contain a null byte.";

    added := 0;
    first_error := "";
    for line: split(mappings, "\n",, temp) {
        mapping := trim(line);
        if !mapping || mapping[0] == #char "#" || !is_for_this_platform(mapping) continue;

        error := add_gamepad_mapping(mapping);
        if !error added += 1;
        else if !first_error first_error = tprint("Line % is not a gamepad mapping. %", it_index + 1, error);
    }
    return added, first_error;
}

#scope_file

#import "Basic";
#import "String";
#import "Extensions/SDL3";
Math :: #import "Math";

platform :: #import "mrknlib/platform";

MAX_VIBRATION_SECONDS: float32 : 65.535;
MAPPING_ID_DIGITS :: 32;

is_slot :: (gamepad: s64) -> bool {
    return gamepad >= 0 && gamepad < MAX_GAMEPADS;
}

is_button :: (button: GamepadButton) -> bool {
    return cast(u32) button < platform.GAMEPAD_BUTTON_COUNT;
}

gamepad_handle :: (gamepad: s64) -> *SDL_Gamepad {
    return ifx is_slot(gamepad) then platform.input.gamepads[gamepad].handle;
}

motor_strength :: (strength: float32) -> u16 {
    return cast(u16) (min(strength, 1) * 65535);
}

add_gamepad_mapping :: (mapping: string) -> string {
    has_id, id := split_from_left(mapping, #char ",");
    if !has_id || !is_mapping_id(id) return "It must start with a 32 digit hexadecimal gamepad id and a comma.";

    c_mapping := to_c_string(mapping);
    defer free(c_mapping);
    return ifx SDL_AddGamepadMapping(c_mapping) < 0 then tprint("%.", to_string(SDL_GetError())) else "";
}

is_mapping_id :: (id: string) -> bool {
    if equal_nocase(id, "xinput") return true;
    if id.count != MAPPING_ID_DIGITS return false;
    for id if !is_hex_digit(it) return false;
    return true;
}

is_hex_digit :: (byte: u8) -> bool {
    letter := byte | 0x20;
    return (byte >= #char "0" && byte <= #char "9") || (letter >= #char "a" && letter <= #char "f");
}

is_for_this_platform :: (mapping: string) -> bool {
    has_platform, rest := contains(mapping, "platform:");
    if !has_platform return true;
    _, name := split_from_left(rest, #char ",");
    return equal_nocase(name, to_string(SDL_GetPlatform()));
}
