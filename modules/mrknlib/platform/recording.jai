AutomationEventType :: enum u32 {
    NONE :: 0;
    KEY_DOWN; KEY_UP; KEY_REPEATED;
    CHARACTER;
    MOUSE_BUTTON_DOWN; MOUSE_BUTTON_UP;
    POINTER_MOVED; POINTER_ENTERED; POINTER_LEFT;
    WHEEL_MOVED;
    FOCUS_LOST;
    GAMEPAD_CONNECTED; GAMEPAD_DISCONNECTED;
    GAMEPAD_BUTTON_DOWN; GAMEPAD_BUTTON_UP;
    GAMEPAD_AXIS_MOVED;
    TOUCH_LANDED; TOUCH_MOVED; TOUCH_LIFTED; TOUCH_CANCELED;
    CLOSE_REQUESTED;
    WINDOW_MAXIMIZE; WINDOW_MINIMIZE; WINDOW_RESIZE;
    ACTION_TAKE_SCREENSHOT;
    ACTION_SETTARGETFPS;
}

AutomationEvent :: struct {
    type: AutomationEventType;
    frame: s64;
    seconds: float64;
    source: u32;
    code: u32;
    x, y: float32;
    motion_x, motion_y: float32;
    skips_gestures: bool;
}

AutomationEventList :: struct {
    events: [..] AutomationEvent;
}

Recording :: struct {
    running: bool;
    list: *AutomationEventList;
    start_ns: s64;
    frame: s64;
    next_frame: s64;
}

recording: Recording;

Playback :: struct {
    number: u32;
    frame: s64;
    recorded_ns: s64;
    clock_offset_ns: s64;
}

choose_list :: (list: *AutomationEventList) {
    if list own_memory(list);
    recording.list = list;
}

unchoose_list :: (list: AutomationEventList) {
    if !recording.list || !list.events.data || recording.list.events.data != list.events.data return;
    end_recording();
    recording.list = null;
}

begin_recording :: () {
    own_memory(recording.list);
    recording.running = true;
    recording.start_ns = cast(s64) SDL_GetTicksNS();
    record_present_state();
}

begin_recorded_frame :: () {
    recording.frame = recording.next_frame;
    recording.next_frame += 1;
}

set_recorded_frame :: (frame: s64) {
    recording.frame = frame;
    recording.next_frame = frame;
}

end_recording :: () {
    recording.running = false;
}

record_change :: (change: AutomationEvent, at: Moment) {
    if !recording.running || !recording.list return;

    event := change;
    event.frame = recording.frame;
    event.seconds = seconds_between(recording.start_ns, at.event_ns);
    array_add(*recording.list.events, event);
}

follow_played_size :: () {
    follow_new_size(live_moment(SDL_GetTicksNS()));
}

play_event :: (event: AutomationEvent) {
    if event.type == {
        case .MOUSE_BUTTON_DOWN; #through;
        case .MOUSE_BUTTON_UP;   #through;
        case .POINTER_MOVED;
            change_input(event, playback_moment(event));

        case .TOUCH_LANDED;   #through;
        case .TOUCH_MOVED;    #through;
        case .TOUCH_LIFTED;   #through;
        case .TOUCH_CANCELED;
            play_touch(event);

        case .GAMEPAD_CONNECTED; #through;
        case .GAMEPAD_DISCONNECTED;
            input.gamepads[event.source].played = event.type == .GAMEPAD_CONNECTED;
            change_input(event, PLAYED_WITHOUT_TIME);

        case;
            change_input(event, PLAYED_WITHOUT_TIME);
    }
}

#scope_file

#import "Basic";
#import "Math";
#import "Extensions/SDL3";

CLOCK_JITTER_NS :: 1000000000;
PLAYED_WITHOUT_TIME :: Moment.{playback = 1};

own_memory :: (list: *AutomationEventList) {
    if list.events.data return;
    if !list.events.allocator.proc list.events.allocator = context.allocator;
    array_reserve(*list.events, 1);
}

playback_moment :: (event: AutomationEvent) -> Moment {
    playback := *input.playback;
    recorded_ns := cast(s64) floor(event.seconds * 1000000000 + 0.5);
    poll_ns := input.gestures.poll_ns;

    starts_again := event.frame < playback.frame || recorded_ns < playback.recorded_ns - CLOCK_JITTER_NS;
    if !playback.number || starts_again {
        playback.number += 1;
        playback.clock_offset_ns = poll_ns - recorded_ns;
    }
    playback.frame = event.frame;
    playback.recorded_ns = recorded_ns;
    return .{event_ns = recorded_ns + playback.clock_offset_ns, clock_ns = poll_ns, playback = playback.number};
}

play_touch :: (event: AutomationEvent) {
    finger := Finger.{id = event.source, played = true};
    change := event;
    if event.type == .TOUCH_LANDED {
        change.source = free_contact_id(max(event.source, input.last_contact_id + 1));
        land_finger(finger, change, playback_moment(event));
        return;
    }

    index := find_finger(finger);
    if index < 0 return;
    change.source = input.contacts[index].id;
    change_input(change, playback_moment(event));
}

record_present_state :: () {
    now := Moment.{event_ns = recording.start_ns};
    for gamepad, slot: input.gamepads if gamepad_is_connected(gamepad) record_gamepad(gamepad, cast(u32) slot, now);
    for state, code: input.keys if state.held record_change(.{type = .KEY_DOWN, code = cast(u32) code}, now);
    record_pointer(now);
    record_contacts(now);
    if window.close_requested record_change(.{type = .CLOSE_REQUESTED}, now);
}

record_gamepad :: (gamepad: Gamepad, slot: u32, now: Moment) {
    record_change(.{type = .GAMEPAD_CONNECTED, source = slot}, now);
    for position, axis: gamepad.axes {
        if position != RESTING_AXES[axis] record_change(.{type = .GAMEPAD_AXIS_MOVED, source = slot, code = cast(u32) axis, x = position}, now);
    }
    for state, button: gamepad.buttons {
        if state.held record_change(.{type = .GAMEPAD_BUTTON_DOWN, source = slot, code = cast(u32) button}, now);
    }
}

record_pointer :: (now: Moment) {
    if input.pointer_inside record_change(.{type = .POINTER_ENTERED}, now);
    tracker := *input.gestures;
    latest := now;
    if tracker.mouse_held latest.event_ns = ifx has_moved(0) then tracker.moved_ns else tracker.pressed_ns;
    for state, code: input.buttons {
        if !state.held continue;
        is_left := code == cast(s64) MouseButton.LEFT;
        if is_left && tracker.mouse_held record_mouse_gesture();
        else record_change(.{type = .MOUSE_BUTTON_DOWN, code = cast(u32) code, x = input.x, y = input.y, skips_gestures = is_left}, latest);
    }
    if input.x || input.y || tracker.mouse_held {
        record_change(.{type = .POINTER_MOVED, x = input.x, y = input.y, skips_gestures = true}, latest);
    }
}

record_mouse_gesture :: () {
    tracker := *input.gestures;
    start := tracker.start[0];
    record_change(.{type = .MOUSE_BUTTON_DOWN, code = cast(u32) MouseButton.LEFT, x = start.x, y = start.y}, .{event_ns = tracker.pressed_ns});
    if has_moved(0) {
        current := tracker.current[0];
        record_change(.{type = .POINTER_MOVED, x = current.x, y = current.y}, .{event_ns = tracker.moved_ns});
    }
}

record_contacts :: (now: Moment) {
    tracker := *input.gestures;
    if tracker.kind == .NONE {
        for input.contacts {
            record_change(.{type = .TOUCH_LANDED, source = it.id, x = it.x, y = it.y, skips_gestures = true}, now);
        }
        return;
    }

    for input.contacts {
        start := tracker.start[it_index];
        record_change(.{type = .TOUCH_LANDED, source = it.id, x = start.x, y = start.y}, .{event_ns = tracker.pressed_ns});
    }
    for input.contacts if has_moved(it_index) {
        record_change(.{type = .TOUCH_MOVED, source = it.id, x = it.x, y = it.y}, .{event_ns = tracker.moved_ns});
    }
}

has_moved :: (point: s64) -> bool {
    start := input.gestures.start[point];
    current := input.gestures.current[point];
    return start.x != current.x || start.y != current.y || input.gestures.kind == .DRAG;
}
