SCREEN :: 40;
OTHER_SCREEN :: 41;
WIDTH :: 400.0;
HEIGHT :: 240.0;

time_origin_ns: u64;

queue_finger :: (type: u32, finger: u64, ns: u64, x: float32, y: float32, screen: u64, window: SDL.SDL_WindowID) {
    event: SDL.SDL_Event;
    event.type = type;
    event.tfinger.timestamp = time_origin_ns + ns;
    event.tfinger.touchID = screen;
    event.tfinger.fingerID = finger;
    event.tfinger.windowID = window;
    event.tfinger.x = x / WIDTH;
    event.tfinger.y = y / HEIGHT;
    queue_event(event);
}

land :: (finger: u64, ms: u64, x: float32, y: float32, screen: u64 = SCREEN, window: SDL.SDL_WindowID = fixture_id) {
    queue_finger(SDL.SDL_EVENT_FINGER_DOWN, finger, ms * 1000000, x, y, screen, window);
}

slide :: (finger: u64, ms: u64, x: float32, y: float32, screen: u64 = SCREEN) {
    queue_finger(SDL.SDL_EVENT_FINGER_MOTION, finger, ms * 1000000, x, y, screen, fixture_id);
}

lift :: (finger: u64, ms: u64, x: float32, y: float32, screen: u64 = SCREEN) {
    queue_finger(SDL.SDL_EVENT_FINGER_UP, finger, ms * 1000000, x, y, screen, fixture_id);
}

cancel :: (finger: u64, ms: u64, x: float32, y: float32) {
    queue_finger(SDL.SDL_EVENT_FINGER_CANCELED, finger, ms * 1000000, x, y, SCREEN, fixture_id);
}

Contact :: struct {
    id: s64;
    x, y: float32;
}

contacts :: () -> [] Contact {
    found := NewArray(m.get_touch_point_count(), Contact,, temp);
    for *found {
        position := m.get_touch_position(it_index);
        it.* = .{m.get_touch_point_id(it_index), position.x, position.y};
    }
    return found;
}

Seen_Gesture :: struct {
    kind: m.Gesture;
    hold_seconds: float32;
    drag: m.Vector2;
    drag_angle: float32;
    pinch: m.Vector2;
    pinch_angle: float32;
}

seen_gesture :: () -> Seen_Gesture {
    return .{
        kind = m.get_gesture_detected(), hold_seconds = m.get_gesture_hold_duration(),
        drag = m.get_gesture_drag_vector(), drag_angle = m.get_gesture_drag_angle(),
        pinch = m.get_gesture_pinch_vector(), pinch_angle = m.get_gesture_pinch_angle()
    };
}

queue_mouse_button :: (down: bool, ms: u64, x: float32, y: float32, button: u8 = 1, mouse: u32 = 1) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_MOUSE_BUTTON_DOWN else SDL.SDL_EVENT_MOUSE_BUTTON_UP;
    event.button.timestamp = time_origin_ns + ms * 1000000;
    event.button.windowID = fixture_id;
    event.button.which = mouse;
    event.button.button = button;
    event.button.down = down;
    event.button.x = x;
    event.button.y = y;
    queue_event(event);
}

queue_mouse_motion :: (ms: u64, x: float32, y: float32, mouse: u32 = 1, motion_x: float32 = 0, motion_y: float32 = 0) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_MOTION;
    event.motion.timestamp = time_origin_ns + ms * 1000000;
    event.motion.windowID = fixture_id;
    event.motion.which = mouse;
    event.motion.x = x;
    event.motion.y = y;
    event.motion.xrel = motion_x;
    event.motion.yrel = motion_y;
    queue_event(event);
}
