MAX_GAMEPADS :: 8;

GamepadButton :: enum u32 {
    UNKNOWN :: 0;
    LEFT_FACE_UP; LEFT_FACE_RIGHT; LEFT_FACE_DOWN; LEFT_FACE_LEFT;
    RIGHT_FACE_UP; RIGHT_FACE_RIGHT; RIGHT_FACE_DOWN; RIGHT_FACE_LEFT;
    LEFT_TRIGGER_1; LEFT_TRIGGER_2; RIGHT_TRIGGER_1; RIGHT_TRIGGER_2;
    MIDDLE_LEFT; MIDDLE; MIDDLE_RIGHT;
    LEFT_THUMB; RIGHT_THUMB;
}

GamepadAxis :: enum u32 {
    LEFT_X        :: SDL_GAMEPAD_AXIS_LEFTX;
    LEFT_Y        :: SDL_GAMEPAD_AXIS_LEFTY;
    RIGHT_X       :: SDL_GAMEPAD_AXIS_RIGHTX;
    RIGHT_Y       :: SDL_GAMEPAD_AXIS_RIGHTY;
    LEFT_TRIGGER  :: SDL_GAMEPAD_AXIS_LEFT_TRIGGER;
    RIGHT_TRIGGER :: SDL_GAMEPAD_AXIS_RIGHT_TRIGGER;
}

GAMEPAD_BUTTON_COUNT :: cast(s64) GamepadButton.RIGHT_THUMB + 1;
RESTING_AXES :: float32.[0, 0, 0, 0, -1, -1];

Gamepad :: struct {
    id: SDL_JoystickID;
    handle: *SDL_Gamepad;
    played: bool;
    buttons: [GAMEPAD_BUTTON_COUNT] KeyState;
    axes: [SDL_GAMEPAD_AXIS_COUNT] float32 = RESTING_AXES;
}

start_gamepads :: () {
    if !SDL_InitSubSystem(.GAMEPAD) {
        logging.report_error("Could not start gamepad support (%).", to_string(SDL_GetError()));
        return;
    }
    input.gamepads_started = true;

    count: s32;
    ids := SDL_GetGamepads(*count);
    defer SDL_free(ids);
    at := live_moment(SDL_GetTicksNS());
    for 0..count - 1 connect_gamepad(ids[it], at);
}

stop_gamepads :: () {
    if !input.gamepads_started return;

    for input.gamepads if it.handle SDL_CloseGamepad(it.handle);
    SDL_QuitSubSystem(.GAMEPAD);
}

gamepad_is_connected :: (gamepad: Gamepad) -> bool {
    return gamepad.handle != null || gamepad.played;
}

connect_gamepad :: (id: SDL_JoystickID, at: Moment) {
    if find_gamepad(id) >= 0 return;
    slot := free_slot();
    if slot < 0 return;

    handle := SDL_OpenGamepad(id);
    if !handle {
        logging.report_error("Could not open a gamepad (%).", to_string(SDL_GetError()));
        return;
    }
    input.gamepads[slot].id = id;
    input.gamepads[slot].handle = handle;
    change_input(.{type = .GAMEPAD_CONNECTED, source = cast(u32) slot}, at);
    read_gamepad_axes(slot, at);
}

disconnect_gamepad :: (id: SDL_JoystickID, at: Moment) {
    slot := find_gamepad(id);
    if slot < 0 return;

    gamepad := *input.gamepads[slot];
    SDL_CloseGamepad(gamepad.handle);
    gamepad.id = 0;
    gamepad.handle = null;
    change_input(.{type = .GAMEPAD_DISCONNECTED, source = cast(u32) slot}, at);
    if gamepad.played change_input(.{type = .GAMEPAD_CONNECTED, source = cast(u32) slot}, at);
}

remap_gamepad :: (id: SDL_JoystickID, at: Moment) {
    slot := find_gamepad(id);
    if slot < 0 return;

    for state, button: input.gamepads[slot].buttons {
        if state.held change_gamepad_button(slot, cast(GamepadButton) button, false, at);
    }
    read_gamepad_axes(slot, at);
}

release_gamepad_buttons :: (gamepad: *Gamepad) {
    for *state: gamepad.buttons set_held(state, false);
}

rest_gamepad :: (gamepad: *Gamepad) {
    release_gamepad_buttons(gamepad);
    gamepad.axes = RESTING_AXES;
}

press_gamepad_button :: (slot: u32, button: u32) {
    state := *input.gamepads[slot].buttons[button];
    if state.held return;

    set_held(state, true);
    input.pressed_gamepad_button = cast(GamepadButton) button;
    input.pressed_gamepad = slot;
}

translate_gamepad_button :: (event: *SDL_GamepadButtonEvent, at: Moment) {
    slot := find_gamepad(event.which);
    button := button_position(event.button);
    if slot >= 0 && button != .UNKNOWN change_gamepad_button(slot, button, event.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN, at);
}

translate_gamepad_axis :: (event: *SDL_GamepadAxisEvent, at: Moment) {
    slot := find_gamepad(event.which);
    if slot < 0 || event.axis >= SDL_GAMEPAD_AXIS_COUNT return;

    axis := cast(GamepadAxis) event.axis;
    before := input.gamepads[slot].axes[event.axis];
    now := axis_position(axis, event.value);
    change_gamepad_axis(slot, axis, now, at);

    if !is_trigger(axis) return;
    pressed := now > TRIGGER_PRESS_POINT;
    if pressed == (before > TRIGGER_PRESS_POINT) return;
    change_gamepad_button(slot, ifx axis == .LEFT_TRIGGER then .LEFT_TRIGGER_2 else .RIGHT_TRIGGER_2, pressed, at);
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
logging :: #import "mrknlib/logging";

TRIGGER_PRESS_POINT: float32 : 0.1;

is_trigger :: (axis: GamepadAxis) -> bool {
    return axis == .LEFT_TRIGGER || axis == .RIGHT_TRIGGER;
}

find_gamepad :: (id: SDL_JoystickID) -> s64 {
    for input.gamepads if it.handle && it.id == id return it_index;
    return -1;
}

free_slot :: () -> s64 {
    for input.gamepads if !gamepad_is_connected(it) return it_index;
    return -1;
}

read_gamepad_axes :: (slot: s64, at: Moment) {
    gamepad := *input.gamepads[slot];
    for before, index: gamepad.axes {
        axis := cast(GamepadAxis) index;
        now := axis_position(axis, SDL_GetGamepadAxis(gamepad.handle, cast(SDL_GamepadAxis) index));
        if now != before change_gamepad_axis(slot, axis, now, at);
    }
}

change_gamepad_button :: (slot: s64, button: GamepadButton, down: bool, at: Moment) {
    type := ifx down then AutomationEventType.GAMEPAD_BUTTON_DOWN else .GAMEPAD_BUTTON_UP;
    change_input(.{type = type, source = cast(u32) slot, code = cast(u32) button}, at);
}

change_gamepad_axis :: (slot: s64, axis: GamepadAxis, position: float32, at: Moment) {
    change_input(.{type = .GAMEPAD_AXIS_MOVED, source = cast(u32) slot, code = cast(u32) axis, x = position}, at);
}

button_position :: (button: u8) -> GamepadButton {
    if button == {
        case SDL_GAMEPAD_BUTTON_DPAD_UP;        return .LEFT_FACE_UP;
        case SDL_GAMEPAD_BUTTON_DPAD_RIGHT;     return .LEFT_FACE_RIGHT;
        case SDL_GAMEPAD_BUTTON_DPAD_DOWN;      return .LEFT_FACE_DOWN;
        case SDL_GAMEPAD_BUTTON_DPAD_LEFT;      return .LEFT_FACE_LEFT;
        case SDL_GAMEPAD_BUTTON_NORTH;          return .RIGHT_FACE_UP;
        case SDL_GAMEPAD_BUTTON_EAST;           return .RIGHT_FACE_RIGHT;
        case SDL_GAMEPAD_BUTTON_SOUTH;          return .RIGHT_FACE_DOWN;
        case SDL_GAMEPAD_BUTTON_WEST;           return .RIGHT_FACE_LEFT;
        case SDL_GAMEPAD_BUTTON_LEFT_SHOULDER;  return .LEFT_TRIGGER_1;
        case SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER; return .RIGHT_TRIGGER_1;
        case SDL_GAMEPAD_BUTTON_BACK;           return .MIDDLE_LEFT;
        case SDL_GAMEPAD_BUTTON_GUIDE;          return .MIDDLE;
        case SDL_GAMEPAD_BUTTON_START;          return .MIDDLE_RIGHT;
        case SDL_GAMEPAD_BUTTON_LEFT_STICK;     return .LEFT_THUMB;
        case SDL_GAMEPAD_BUTTON_RIGHT_STICK;    return .RIGHT_THUMB;
    }
    return .UNKNOWN;
}

axis_position :: (axis: GamepadAxis, value: s16) -> float32 {
    if is_trigger(axis) return cast(float32) max(value, 0) / 32767 * 2 - 1;
    return cast(float32) value / ifx value < 0 then 32768.0 else 32767.0;
}
