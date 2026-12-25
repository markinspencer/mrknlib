MAX_GAMEPADS :: platform.MAX_GAMEPADS;
Gamepad_Button :: platform.Gamepad_Button;
Gamepad_Axis :: platform.Gamepad_Axis;

gamepad_connected :: (slot: s64) -> bool {
    return is_slot(slot) && platform.gamepad_is_connected(platform.input.gamepads[slot]);
}

gamepad_name :: (slot: s64) -> string {
    if !gamepad_connected(slot) return "";
    handle := gamepad_handle(slot);
    if !handle return "Played gamepad";
    return copy_string(to_string(SDL_GetGamepadName(handle)),, temp);
}

gamepad_button_state :: (slot: s64, button: Gamepad_Button) -> Button_State {
    code := cast(u32) button;
    if !is_slot(slot) || code >= platform.GAMEPAD_BUTTON_COUNT return .{};
    return platform.input.gamepads[slot].buttons[code];
}

next_pressed_gamepad_button :: () -> s64, Gamepad_Button, bool {
    return platform.take_gamepad_press();
}

gamepad_axis :: (slot: s64, axis: Gamepad_Axis) -> float32 {
    code := cast(u32) axis;
    if !is_slot(slot) || code >= SDL_GAMEPAD_AXIS_COUNT return 0;
    return platform.input.gamepads[slot].axes[code];
}

gamepad_axis_count :: (slot: s64) -> s64 {
    if !gamepad_connected(slot) return 0;
    handle := gamepad_handle(slot);
    if !handle return SDL_GAMEPAD_AXIS_COUNT;

    count := 0;
    for 0..SDL_GAMEPAD_AXIS_COUNT - 1 if SDL_GamepadHasAxis(handle, cast(SDL_GamepadAxis) it) count += 1;
    return count;
}

vibrate_gamepad :: (slot: s64, left: float32, right: float32, seconds: float32) -> bool, string {
    if platform.window.handle == null return false, NO_WINDOW;
    for float32.[left, right, seconds] {
        if !Math.is_finite(it) || it < 0 return false, "Vibration needs finite strengths and seconds of at least 0.";
    }
    if !gamepad_connected(slot) return false, tprint("No gamepad is connected in slot %.", slot);

    low := motor_strength(left);
    high := motor_strength(right);
    milliseconds: u32;
    if seconds > 0 milliseconds = cast(u32) max(min(seconds, MAX_VIBRATION_SECONDS) * 1000, 1);
    else low, high = 0;

    handle := gamepad_handle(slot);
    if !handle {
        if !low && !high return true, "";
        return false, tprint("The played gamepad in slot % has no motors.", slot);
    }
    if SDL_RumbleGamepad(handle, low, high, milliseconds) return true, "";
    return false, tprint("Could not vibrate the gamepad (%).", to_string(SDL_GetError()));
}

add_gamepad_mappings :: (text: string) -> s64, string {
    if platform.window.handle == null return 0, NO_WINDOW;
    if !platform.input.gamepads_started return 0, "Gamepad support did not start with this window.";
    for byte: text if byte == 0 return 0, "Gamepad mappings cannot contain a null byte.";

    added := 0;
    first_error := "";
    for line: split(text, "\n",, temp) {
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

platform :: #import "mrknlib/platform"(Button_State);

NO_WINDOW :: "Open a window first.";
MAX_VIBRATION_SECONDS: float32 : 65.535;
MAPPING_ID_DIGITS :: 32;

is_slot :: (slot: s64) -> bool {
    return slot >= 0 && slot < MAX_GAMEPADS;
}

gamepad_handle :: (slot: s64) -> *SDL_Gamepad {
    return ifx is_slot(slot) then platform.input.gamepads[slot].handle;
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
