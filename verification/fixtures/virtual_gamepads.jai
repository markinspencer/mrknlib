STICK_X :: 0;
LEAST :: -32768;
MOST :: 32767;

Vibration :: struct {
    low, high: u16;
    calls: s64;
}

Virtual_Pad :: struct {
    id: SDL.SDL_JoystickID;
    joystick: *SDL.SDL_Joystick;
}

plugged: s64;

listed_controllers :: () -> s64 {
    count: s32;
    SDL.SDL_free(SDL.SDL_GetJoysticks(*count));
    return count;
}

require_only_virtual_controllers :: () {
    found := listed_controllers();
    if found == plugged return;
    print("SDL lists % controllers that this fixture did not create. Turn off its controller readers first.\n", found - plugged);
    exit(1);
}

plug_in :: (name: *u8, vibration: *Vibration = null, buttons: u16 = 15, axes: u16 = 6, is_gamepad := true) -> Virtual_Pad {
    require_only_virtual_controllers();

    desc: SDL.SDL_VirtualJoystickDesc;
    desc.version = size_of(SDL.SDL_VirtualJoystickDesc);
    if is_gamepad desc.type = xx SDL.SDL_JoystickType.GAMEPAD;
    desc.name = name;
    desc.nbuttons = buttons;
    desc.naxes = axes;
    if is_gamepad {
        desc.button_mask = (1 << cast(u32) buttons) - 1;
        desc.axis_mask = (1 << cast(u32) axes) - 1;
    }
    if vibration {
        desc.userdata = vibration;
        desc.Rumble = (userdata: *void, low: u16, high: u16) -> bool #c_call {
            vibration := cast(*Vibration) userdata;
            vibration.* = .{low, high, vibration.calls + 1};
            return true;
        };
    }
    id := SDL.SDL_AttachVirtualJoystick(*desc);
    check(id != 0, "attach a virtual controller: %", to_string(SDL.SDL_GetError()));
    plugged += 1;
    joystick := SDL.SDL_OpenJoystick(id);
    check(joystick != null, "open a virtual controller");
    pad := Virtual_Pad.{id, joystick};
    report_rest_position(pad);
    return pad;
}

report_rest_position :: (pad: Virtual_Pad) {
    set_axis(pad, STICK_X, 0);
}

unplug :: (pad: *Virtual_Pad) {
    check(SDL.SDL_DetachVirtualJoystick(pad.id), "detach a virtual controller");
    SDL.SDL_CloseJoystick(pad.joystick);
    pad.* = .{};
    plugged -= 1;
}

queue_removal :: (pad: Virtual_Pad) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_GAMEPAD_REMOVED;
    event.gdevice.which = pad.id;
    queue_event(event);
}

set_button :: (pad: Virtual_Pad, index: s32, down: bool) {
    check(SDL.SDL_SetJoystickVirtualButton(pad.joystick, index, down), "set virtual button %", index);
    SDL.SDL_UpdateJoysticks();
}

set_axis :: (pad: Virtual_Pad, axis: s32, raw: s64) {
    check(SDL.SDL_SetJoystickVirtualAxis(pad.joystick, axis, cast(s16) raw), "set virtual axis %", axis);
    SDL.SDL_UpdateJoysticks();
}
