Touch_Contact :: struct {
    id: u32;
    x, y: float32;
}

Finger :: struct {
    device: SDL_TouchID;
    id: SDL_FingerID;
}

Gesture :: enum_flags u32 {
    NONE        :: 0;
    TAP         :: 1;
    DOUBLE_TAP  :: 2;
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

Point :: struct {
    x, y: float32;
}

Gesture_Tracker :: struct {
    enabled := ALL_GESTURES;
    kind: Gesture;
    points: s64;
    start, current: [2] Point;
    window_size: Point = .{1, 1};

    touching: bool;
    pressed_ns: u64;
    hold_ns: u64;
    poll_ns: u64;

    second_tap: bool;
    tapped: bool;
    mouse_held: bool;
}

begin_gesture_poll :: () {
    tracker := *input.gestures;
    tracker.poll_ns = SDL_GetTicksNS();
    if tracker.kind & TAPS {
        tracker.kind = ifx tracker.touching then .HOLD else .NONE;
    } else if tracker.kind & SWIPES {
        tracker.kind = .NONE;
    }
}

begin_contact :: (event: *SDL_TouchFingerEvent) {
    if event.windowID != window.id || is_emulated_touch(event.touchID) return;

    if !input.contacts.data {
        input.contacts.allocator = context.default_allocator;
        input.fingers.allocator = context.default_allocator;
    }
    input.last_contact_id += 1;
    contact := Touch_Contact.{id = input.last_contact_id};
    place_contact(*contact, event);
    array_add(*input.contacts, contact);
    array_add(*input.fingers, .{event.touchID, event.fingerID});

    input.gestures.mouse_held = false;
    press_gesture(input.contacts, event.timestamp);
}

move_contact :: (event: *SDL_TouchFingerEvent) {
    index := find_contact(event);
    if index < 0 return;

    place_contact(*input.contacts[index], event);
    move_gesture(input.contacts, event.timestamp);
}

lift_contact :: (event: *SDL_TouchFingerEvent) {
    index := find_contact(event);
    if index < 0 return;

    place_contact(*input.contacts[index], event);
    lift_gesture(input.contacts, event.timestamp);
    remove_contact(index);
}

cancel_contact :: (event: *SDL_TouchFingerEvent) {
    index := find_contact(event);
    if index < 0 return;

    end_gesture();
    remove_contact(index);
}

record_mouse_press :: (event: *SDL_MouseButtonEvent) {
    if event.button != SDL_BUTTON_LEFT || event.which == SDL_TOUCH_MOUSEID || input.contacts.count return;
    down := event.type == SDL_EVENT_MOUSE_BUTTON_DOWN;
    if down == input.gestures.mouse_held return;

    input.gestures.mouse_held = down;
    update := ifx down then press_gesture else lift_gesture;
    update(.[.{x = event.x, y = event.y}], event.timestamp);
}

record_mouse_drag :: (event: *SDL_MouseMotionEvent) {
    if !input.gestures.mouse_held || event.which == SDL_TOUCH_MOUSEID return;
    move_gesture(.[.{x = event.x, y = event.y}], event.timestamp);
}

release_contacts :: () {
    end_gesture();
    input.gestures.mouse_held = false;
    array_reset_keeping_memory(*input.contacts);
    array_reset_keeping_memory(*input.fingers);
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

seconds_between :: (from_ns: u64, to_ns: u64) -> float64 {
    return cast(float64) (cast(s64) to_ns - cast(s64) from_ns) / 1000000000;
}

#scope_file

#import "Basic";
#import "Math";
#import "Extensions/SDL3";

TAPS :: Gesture.TAP | .DOUBLE_TAP;
SWIPES :: Gesture.SWIPE_RIGHT | .SWIPE_LEFT | .SWIPE_UP | .SWIPE_DOWN;

DOUBLE_TAP_SECONDS :: 0.3;
DOUBLE_TAP_DISTANCE :: 0.03;
DRAG_SECONDS :: 0.3;
SWIPE_SPEED :: 0.2;
PINCH_DISTANCE :: 0.005;

is_emulated_touch :: (device: SDL_TouchID) -> bool {
    return device == SDL_MOUSE_TOUCHID || device == SDL_PEN_TOUCHID;
}

find_contact :: (event: *SDL_TouchFingerEvent) -> s64 {
    for input.fingers if it.device == event.touchID && it.id == event.fingerID return it_index;
    return -1;
}

place_contact :: (contact: *Touch_Contact, event: *SDL_TouchFingerEvent) {
    size := window_extent();
    contact.x = event.x * size.x;
    contact.y = event.y * size.y;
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

press_gesture :: (contacts: [] Touch_Contact, now_ns: u64) {
    tracker := *input.gestures;
    previous := tracker.start[0];
    since_press := seconds_between(tracker.pressed_ns, now_ns);
    follows_tap := tracker.tapped;

    track_points(contacts);
    tracker.start = tracker.current;
    tracker.points = contacts.count;
    tracker.pressed_ns = now_ns;
    tracker.hold_ns = now_ns;
    tracker.touching = true;
    tracker.tapped = false;
    tracker.second_tap = false;

    if contacts.count == {
        case 1;
            tracker.second_tap = follows_tap && since_press < DOUBLE_TAP_SECONDS &&
                distance(previous, tracker.start[0]) < DOUBLE_TAP_DISTANCE;
            tracker.kind = ifx tracker.second_tap then .DOUBLE_TAP else .TAP;
        case 2;
            tracker.kind = .HOLD;
        case;
            tracker.kind = .NONE;
    }
}

move_gesture :: (contacts: [] Touch_Contact, now_ns: u64) {
    tracker := *input.gestures;
    if tracker.kind == .NONE return;

    track_points(contacts);
    if contacts.count == 1 {
        if tracker.kind & (TAPS | .HOLD) && seconds_between(tracker.pressed_ns, now_ns) > DRAG_SECONDS tracker.kind = .DRAG;
        return;
    }

    start := tracker.start;
    current := tracker.current;
    if distance(start[0], current[0]) >= PINCH_DISTANCE || distance(start[1], current[1]) >= PINCH_DISTANCE {
        closer := distance(current[0], current[1]) < distance(start[0], start[1]);
        tracker.kind = ifx closer then .PINCH_IN else .PINCH_OUT;
    } else if tracker.kind != .HOLD {
        tracker.kind = .HOLD;
        tracker.hold_ns = now_ns;
    }
}

lift_gesture :: (contacts: [] Touch_Contact, now_ns: u64) {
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
    if travelled > 0 && travelled > SWIPE_SPEED * seconds_between(tracker.pressed_ns, now_ns) {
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
