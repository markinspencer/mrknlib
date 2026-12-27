Touch_Contact :: struct {
    id: u32;
    x, y: float32;
}

LAST_CONTACT_ID :: 0x7fffffff;

Finger :: struct {
    device: SDL_TouchID;
    id: SDL_FingerID;
    played: bool;
}

Gesture :: enum_flags u32 {
    NONE        :: 0;
    TAP         :: 1;
    DOUBLETAP   :: 2;
    HOLD        :: 4;
    DRAG        :: 8;
    SWIPE_RIGHT :: 16;
    SWIPE_LEFT  :: 32;
    SWIPE_UP    :: 64;
    SWIPE_DOWN  :: 128;
    PINCH_IN    :: 256;
    PINCH_OUT   :: 512;
}

ALL_GESTURES :: cast(Gesture) 1023;

enabled_gestures := ALL_GESTURES;

Point :: struct {
    x, y: float32;
}

Gesture_Tracker :: struct {
    kind: Gesture;
    points: s64;
    start, current: [2] Point;
    window_size: Point = .{1, 1};

    touching: bool;
    pressed_ns: s64;
    moved_ns: s64;
    hold_ns: s64;
    poll_ns: s64;
    playback: u32;

    second_tap: bool;
    tapped: bool;
    mouse_held: bool;
}

begin_gesture_poll :: () {
    tracker := *input.gestures;
    tracker.poll_ns = cast(s64) SDL_GetTicksNS();
    if tracker.kind & TAPS {
        tracker.kind = ifx tracker.touching then .HOLD else .NONE;
    } else if tracker.kind & SWIPES {
        tracker.kind = .NONE;
    }
}

translate_landing :: (event: *SDL_TouchFingerEvent, at: Moment) {
    if event.windowID != window.id || is_emulated_touch(event.touchID) return;

    landing := finger_change(event, .TOUCH_LANDED, free_contact_id(input.last_contact_id + 1));
    land_finger(.{device = event.touchID, id = event.fingerID}, landing, at);
}

translate_finger :: (event: *SDL_TouchFingerEvent, type: AutomationEventType, at: Moment) {
    if event.windowID && event.windowID != window.id return;
    index := find_finger(.{device = event.touchID, id = event.fingerID});
    if index >= 0 change_input(finger_change(event, type, input.contacts[index].id), at);
}

land_finger :: (finger: Finger, landing: AutomationEvent, at: Moment) {
    index := find_finger(finger);
    if index >= 0 change_input(.{type = .TOUCH_CANCELED, source = input.contacts[index].id}, at);

    if !input.fingers.data input.fingers.allocator = context.default_allocator;
    array_add(*input.fingers, finger);
    change_input(landing, at);
}

find_finger :: (finger: Finger) -> s64 {
    for input.fingers if it.device == finger.device && it.id == finger.id && it.played == finger.played return it_index;
    return -1;
}

free_contact_id :: (first: u32) -> u32 {
    id := first;
    while id > LAST_CONTACT_ID || find_contact(id) >= 0 {
        id = ifx id < LAST_CONTACT_ID then id + 1 else 1;
    }
    return id;
}

add_contact :: (change: AutomationEvent, at: Moment) {
    if !input.contacts.data input.contacts.allocator = context.default_allocator;
    array_add(*input.contacts, .{change.source, change.x, change.y});
    input.last_contact_id = change.source;
    input.gestures.mouse_held = false;
    if change.skips_gestures end_gesture();
    else press_gesture(input.contacts, at);
}

move_contact :: (change: AutomationEvent, at: Moment) {
    place_contact(change);
    move_gesture(input.contacts, at);
}

lift_contact :: (change: AutomationEvent, at: Moment) {
    index := place_contact(change);
    lift_gesture(input.contacts, at);
    remove_contact(index);
}

cancel_contact :: (change: AutomationEvent) {
    end_gesture();
    remove_contact(find_contact(change.source));
}

change_mouse_gesture :: (change: AutomationEvent, at: Moment) {
    if change.code != cast(u32) MouseButton.LEFT || change.skips_gestures || input.contacts.count return;
    down := change.type == .MOUSE_BUTTON_DOWN;
    if down == input.gestures.mouse_held return;

    input.gestures.mouse_held = down;
    update := ifx down then press_gesture else lift_gesture;
    update(.[.{x = change.x, y = change.y}], at);
}

move_mouse_gesture :: (change: AutomationEvent, at: Moment) {
    if input.gestures.mouse_held && !change.skips_gestures move_gesture(.[.{x = change.x, y = change.y}], at);
}

release_contacts :: (keeps_played: bool) {
    if !(keeps_played && input.gestures.playback) {
        end_gesture();
        input.gestures.mouse_held = false;
    }
    for < input.fingers if !(keeps_played && it.played) remove_contact(it_index);
}

window_fraction :: (from: Point, to: Point) -> Point {
    size := input.gestures.window_size;
    return .{(to.x - from.x) / size.x, (to.y - from.y) / size.y};
}

angle_between :: (from: Point, to: Point) -> float32 {
    angle := atan2(from.y - to.y, to.x - from.x);
    if angle < 0 angle += TAU;
    return ifx angle >= TAU then 0 else angle;
}

seconds_between :: (from_ns: s64, to_ns: s64) -> float64 {
    return cast(float64) (to_ns - from_ns) / 1000000000;
}

#scope_file

#import "Basic";
#import "Math";
#import "Extensions/SDL3";

TAPS :: Gesture.TAP | .DOUBLETAP;
SWIPES :: Gesture.SWIPE_RIGHT | .SWIPE_LEFT | .SWIPE_UP | .SWIPE_DOWN;

DOUBLE_TAP_SECONDS :: 0.3;
DOUBLE_TAP_DISTANCE :: 0.03;
DRAG_SECONDS :: 0.3;
SWIPE_SPEED :: 0.2;
PINCH_DISTANCE :: 0.005;

is_emulated_touch :: (device: SDL_TouchID) -> bool {
    return device == SDL_MOUSE_TOUCHID || device == SDL_PEN_TOUCHID;
}

finger_change :: (event: *SDL_TouchFingerEvent, type: AutomationEventType, contact: u32) -> AutomationEvent {
    if type == .TOUCH_CANCELED return .{type = type, source = contact};
    size := window_extent();
    return .{type = type, source = contact, x = event.x * size.x, y = event.y * size.y};
}

find_contact :: (id: u32) -> s64 {
    for input.contacts if it.id == id return it_index;
    return -1;
}

place_contact :: (change: AutomationEvent) -> s64 {
    index := find_contact(change.source);
    contact := *input.contacts[index];
    contact.x = change.x;
    contact.y = change.y;
    return index;
}

window_extent :: () -> Point {
    width, height: s32;
    SDL_GetWindowSize(window.handle, *width, *height);
    return .{cast(float32) max(width, 1), cast(float32) max(height, 1)};
}

remove_contact :: (index: s64) {
    array_ordered_remove_by_index(*input.contacts, index);
    array_ordered_remove_by_index(*input.fingers, index);
}

press_gesture :: (contacts: [] Touch_Contact, at: Moment) {
    tracker := *input.gestures;
    previous := tracker.start[0];
    since_press := seconds_between(tracker.pressed_ns, at.event_ns);
    follows_tap := tracker.tapped && tracker.playback == at.playback;

    track_points(contacts);
    tracker.start = tracker.current;
    tracker.points = contacts.count;
    tracker.pressed_ns = at.event_ns;
    tracker.hold_ns = at.clock_ns;
    tracker.playback = at.playback;
    tracker.touching = true;
    tracker.tapped = false;
    tracker.second_tap = false;

    if contacts.count == {
        case 1;
            tracker.second_tap = follows_tap && since_press < DOUBLE_TAP_SECONDS &&
                distance(previous, tracker.start[0]) < DOUBLE_TAP_DISTANCE;
            tracker.kind = ifx tracker.second_tap then .DOUBLETAP else .TAP;
        case 2;
            tracker.kind = .HOLD;
        case;
            tracker.kind = .NONE;
    }
}

move_gesture :: (contacts: [] Touch_Contact, at: Moment) {
    tracker := *input.gestures;
    if tracker.kind == .NONE return;

    track_points(contacts);
    tracker.moved_ns = at.event_ns;
    if contacts.count == 1 {
        if tracker.kind & (TAPS | .HOLD) && seconds_between(tracker.pressed_ns, at.event_ns) > DRAG_SECONDS tracker.kind = .DRAG;
        return;
    }

    start := tracker.start;
    current := tracker.current;
    if distance(start[0], current[0]) >= PINCH_DISTANCE || distance(start[1], current[1]) >= PINCH_DISTANCE {
        closer := distance(current[0], current[1]) < distance(start[0], start[1]);
        tracker.kind = ifx closer then .PINCH_IN else .PINCH_OUT;
    } else if tracker.kind != .HOLD {
        tracker.kind = .HOLD;
        tracker.hold_ns = at.clock_ns;
    }
}

lift_gesture :: (contacts: [] Touch_Contact, at: Moment) {
    tracker := *input.gestures;
    if contacts.count != 1 || tracker.kind == .NONE {
        end_gesture();
        return;
    }

    track_points(contacts);
    tracker.touching = false;
    if tracker.kind == .DRAG {
        tracker.kind = .NONE;
        return;
    }

    travelled := distance(tracker.start[0], tracker.current[0]);
    if travelled > 0 && travelled > SWIPE_SPEED * seconds_between(tracker.pressed_ns, at.event_ns) {
        tracker.kind = swipe_direction(angle_between(tracker.start[0], tracker.current[0]));
        return;
    }
    tracker.tapped = !tracker.second_tap;
    if tracker.kind == .HOLD tracker.kind = .NONE;
}

end_gesture :: () {
    input.gestures.kind = .NONE;
    input.gestures.touching = false;
    input.gestures.tapped = false;
}

track_points :: (contacts: [] Touch_Contact) {
    input.gestures.window_size = window_extent();
    for contact: contacts {
        if it_index == input.gestures.current.count break;
        input.gestures.current[it_index] = .{contact.x, contact.y};
    }
}

distance :: (from: Point, to: Point) -> float32 {
    offset := window_fraction(from, to);
    return sqrt(offset.x * offset.x + offset.y * offset.y);
}

swipe_direction :: (angle: float32) -> Gesture {
    if angle < PI / 6 || angle > PI * 11 / 6 return .SWIPE_RIGHT;
    if angle <= PI * 5 / 6 return .SWIPE_UP;
    if angle < PI * 7 / 6 return .SWIPE_LEFT;
    return .SWIPE_DOWN;
}
