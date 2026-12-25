#import "Math";
#load "dummy_input.jai";

SCREEN :: 40;
OTHER_SCREEN :: 41;
WIDTH :: 400.0;
HEIGHT :: 240.0;

queue_finger :: (type: u32, finger: u64, ns: u64, x: float32, y: float32, screen: u64, window: SDL.SDL_WindowID) {
    event: SDL.SDL_Event;
    event.type = type;
    event.tfinger.timestamp = ns;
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

queue_mouse_button :: (down: bool, ms: u64, x: float32, y: float32, button: u8 = 1, mouse: u32 = 1) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_MOUSE_BUTTON_DOWN else SDL.SDL_EVENT_MOUSE_BUTTON_UP;
    event.button.timestamp = ms * 1000000;
    event.button.windowID = fixture_id;
    event.button.which = mouse;
    event.button.button = button;
    event.button.down = down;
    event.button.x = x;
    event.button.y = y;
    queue_event(event);
}

queue_mouse_motion :: (ms: u64, x: float32, y: float32, mouse: u32 = 1) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_MOTION;
    event.motion.timestamp = ms * 1000000;
    event.motion.windowID = fixture_id;
    event.motion.which = mouse;
    event.motion.x = x;
    event.motion.y = y;
    queue_event(event);
}

expect_contacts :: (label: string, expected: .. m.Touch_Contact) {
    contacts := m.touch_contacts();
    check(contacts.count == expected.count, "%: % contacts, expected %", label, contacts.count, expected.count);
    for contacts {
        wanted := expected[it_index];
        same_place := abs(it.x - wanted.x) < 0.001 && abs(it.y - wanted.y) < 0.001;
        check(it.id == wanted.id && same_place, "%: contact % is %, expected %", label, it_index, it, wanted);
    }
}

expect_gesture :: (label: string, kind: m.Gesture) -> m.Gesture_State {
    state := m.current_gesture();
    check(state.kind == kind, "%: gesture %, expected %", label, state.kind, kind);
    return state;
}

expect_vector :: (label: string, vector: m.Vec2, angle: float32, x: float32, y: float32, expected_angle: float32) {
    check(abs(vector.x - x) < 0.00001 && abs(vector.y - y) < 0.00001, "%: vector %, expected (%, %)", label, vector, x, y);
    check(abs(angle - expected_angle) < 0.0001, "%: angle %, expected %", label, angle, expected_angle);
}

expect_nothing :: (label: string) {
    state := expect_gesture(label, .NONE);
    expect_vector(label, state.drag, state.drag_angle, 0, 0, 0);
    expect_vector(label, state.pinch, state.pinch_angle, 0, 0, 0);
    check(state.hold_seconds == 0, "%: held for % s", label, state.hold_seconds);
}

poll_and_expect :: (label: string, kind: m.Gesture) -> m.Gesture_State {
    poll_snapshot();
    return expect_gesture(label, kind);
}

forget_gestures :: () {
    queue_window_event(SDL.SDL_EVENT_WINDOW_FOCUS_LOST, fixture_id);
    poll_snapshot();
    poll_snapshot();
    expect_nothing("fresh start");
    expect_contacts("fresh start");
}

check_closed :: () {
    m.set_enabled_gestures(.NONE);
    expect_contacts("closed window");
    expect_nothing("closed window");
}

check_contacts :: () {
    m.set_pointer_transform(offset = .{50, 50}, scale = .{3, 3});
    land(5, 10, 100, 60);
    poll_snapshot();
    first := m.touch_contacts()[0].id;
    expect_contacts("one finger", .{first, 100, 60});
    land(9, 20, 200, 120);
    land(12, 30, 300, 180);
    poll_snapshot();
    check(m.touch_contacts().count == 3, "three fingers");
    second := m.touch_contacts()[1].id;
    third := m.touch_contacts()[2].id;
    check(first != second && second != third && first != third, "contact ids differ");
    expect_contacts("three fingers", .{first, 100, 60}, .{second, 200, 120}, .{third, 300, 180});

    slide(9, 40, 220, 130);
    poll_snapshot();
    expect_contacts("second finger moves", .{first, 100, 60}, .{second, 220, 130}, .{third, 300, 180});
    lift(5, 50, 100, 60);
    poll_snapshot();
    expect_contacts("first finger lifts", .{second, 220, 130}, .{third, 300, 180});
    slide(12, 55, 310, 190);
    land(5, 60, 10, 20);
    poll_snapshot();
    fourth := m.touch_contacts()[2].id;
    check(fourth != first && fourth != second && fourth != third, "a new contact gets its own id");
    expect_contacts("finger returns", .{second, 220, 130}, .{third, 310, 190}, .{fourth, 10, 20});
    cancel(12, 70, 310, 190);
    poll_snapshot();
    expect_contacts("canceled finger", .{second, 220, 130}, .{fourth, 10, 20});
    poll_snapshot();
    expect_contacts("contacts stay without events", .{second, 220, 130}, .{fourth, 10, 20});

    slide(77, 80, 1, 1);
    lift(77, 80, 1, 1);
    land(9, 90, 40, 50, screen = OTHER_SCREEN);
    poll_snapshot();
    fifth := m.touch_contacts()[2].id;
    check(fifth != second && fifth != fourth, "equal finger numbers get different ids");
    expect_contacts("same finger number on another screen", .{second, 220, 130}, .{fourth, 10, 20}, .{fifth, 40, 50});
    lift(9, 100, 40, 50, screen = OTHER_SCREEN);
    poll_snapshot();
    expect_contacts("other screen lifts", .{second, 220, 130}, .{fourth, 10, 20});
    lift(9, 110, 220, 130);
    lift(5, 110, 10, 20);
    poll_snapshot();
    expect_contacts("all lifted");
    m.set_pointer_transform();

    land(1, 120, 10, 10, window = fixture_id + 1);
    land(1, 120, 10, 10, screen = SDL.SDL_MOUSE_TOUCHID);
    land(1, 120, 10, 10, screen = SDL.SDL_PEN_TOUCHID);
    poll_snapshot();
    expect_contacts("other window, mouse and pen");
    expect_nothing("other window, mouse and pen");

    for 1..10 land(cast(u64) it, 130, 10.0 * cast(float32) it, 10);
    poll_snapshot();
    check(m.touch_contacts().count == 10, "% of 10 fingers", m.touch_contacts().count);
    forget_gestures();
    slide(3, 140, 20, 20);
    lift(3, 150, 20, 20);
    poll_snapshot();
    expect_contacts("fingers from before the focus loss");
    expect_nothing("fingers from before the focus loss");
}

check_tap_and_hold :: () {
    land(1, 0, 100, 100);
    expect_vectorless(poll_and_expect("press", .TAP));
    expect_vectorless(poll_and_expect("next poll", .HOLD));
    poll_and_expect("still holding", .HOLD);
    lift(1, 900, 100, 100);
    poll_snapshot();
    expect_nothing("release");

    land(1, 2000, 100, 100);
    lift(1, 2010, 100, 100);
    poll_and_expect("press and release in one poll", .TAP);
    poll_snapshot();
    expect_nothing("after a quick tap");
    forget_gestures();
}

expect_vectorless :: (state: m.Gesture_State) {
    expect_vector("no movement", state.drag, state.drag_angle, 0, 0, 0);
    expect_vector("no second finger", state.pinch, state.pinch_angle, 0, 0, 0);
}

expect_second_tap :: (label: string, ms: u64, x: float32, y: float32, kind: m.Gesture) {
    land(1, 1000, 100, 100);
    poll_and_expect("first tap", .TAP);
    lift(1, 1050, 100, 100);
    poll_and_expect("first tap ends", .NONE);
    land(2, 1000 + ms, x, y);
    poll_and_expect(label, kind);
    lift(2, 1000 + ms + 10, x, y);
    poll_and_expect("second tap ends", .NONE);
    forget_gestures();
}

check_double_tap :: () {
    expect_second_tap("same place after 0.1 s", 100, 100, 100, .DOUBLE_TAP);
    expect_second_tap("same place after 0.299 s", 299, 100, 100, .DOUBLE_TAP);
    expect_second_tap("same place after 0.301 s", 301, 100, 100, .TAP);
    expect_second_tap("0.0275 of the width away", 100, 111, 100, .DOUBLE_TAP);
    expect_second_tap("0.0325 of the width away", 100, 113, 100, .TAP);
    expect_second_tap("0.029 of the height away", 100, 100, 107, .DOUBLE_TAP);
    expect_second_tap("0.033 of the height away", 100, 100, 108, .TAP);

    kinds := m.Gesture.[.TAP, .DOUBLE_TAP, .TAP, .DOUBLE_TAP];
    for kinds {
        start := 1000 + cast(u64) it_index * 100;
        land(1, start, 100, 100);
        poll_and_expect("tap run", it);
        lift(1, start + 50, 100, 100);
        poll_snapshot();
    }
    forget_gestures();

    for kinds {
        start := 1000 + cast(u64) it_index * 20;
        land(1, start, 100, 100);
        lift(1, start + 10, 100, 100);
        if it_index % 2 poll_and_expect("two taps in one poll", it);
    }
    forget_gestures();

    land(1, 1000, 100, 100);
    poll_snapshot();
    poll_snapshot();
    lift(1, 1050, 200, 100);
    poll_and_expect("swipe before a tap", .SWIPE_RIGHT);
    land(1, 1100, 100, 100);
    poll_and_expect("a swipe is not a first tap", .TAP);
    forget_gestures();
}

check_drag :: () {
    land(1, 1000, 100, 120);
    poll_snapshot();
    slide(1, 1300, 110, 120);
    state := poll_and_expect("moved at 0.3 s", .HOLD);
    expect_vector("moved at 0.3 s", state.drag, state.drag_angle, 0.025, 0, 0);
    slide(1, 1301, 140, 96);
    state = poll_and_expect("moved at 0.301 s", .DRAG);
    expect_vector("drag right and up", state.drag, state.drag_angle, 0.1, -0.1, 0.5404195);
    slide(1, 1400, 140, 80);
    state = poll_and_expect("drag", .DRAG);
    expect_vector("45 degrees on screen", state.drag, state.drag_angle, 0.1, -0.1666667, PI / 4);
    slide(1, 1410, 60, 160);
    state = poll_and_expect("drag", .DRAG);
    expect_vector("225 degrees on screen", state.drag, state.drag_angle, -0.1, 0.1666667, PI * 5 / 4);
    state = poll_and_expect("drag without movement", .DRAG);
    expect_vector("drag without movement", state.drag, state.drag_angle, -0.1, 0.1666667, PI * 5 / 4);
    lift(1, 1420, 300, 160);
    poll_snapshot();
    expect_nothing("a drag never ends as a swipe");
    land(1, 1500, 100, 120);
    poll_and_expect("a drag is not a first tap", .TAP);
    forget_gestures();
}

check_drag_in_slow_polls :: () {
    land(1, 1000, 100, 120);
    slide(1, 1350, 200, 120);
    state := poll_and_expect("landing and late move in one poll", .DRAG);
    expect_vector("landing and late move in one poll", state.drag, state.drag_angle, 0.25, 0, 0);
    poll_and_expect("the drag goes on", .DRAG);
    lift(1, 1400, 200, 120);
    poll_snapshot();
    expect_nothing("a drag from a slow poll never ends as a swipe");

    land(1, 2000, 100, 120);
    slide(1, 2350, 200, 120);
    lift(1, 2400, 200, 120);
    poll_snapshot();
    expect_nothing("a whole drag in one poll is not a swipe");

    land(1, 3000, 100, 120);
    lift(1, 3050, 100, 120);
    land(1, 3100, 100, 120);
    slide(1, 3401, 140, 120);
    poll_and_expect("a double tap and a late move in one poll", .DRAG);
    forget_gestures();

    land(1, 4000, 100, 120);
    slide(1, 4300, 140, 120);
    poll_and_expect("landing and early move in one poll", .TAP);
    forget_gestures();
}

swipe :: (label: string, degrees: float32, distance: float32, ms: u64, kind: m.Gesture) -> m.Gesture_State {
    radians := degrees * PI / 180;
    land(1, 1000, 200, 120);
    poll_snapshot();
    poll_and_expect("before a swipe", .HOLD);
    lift(1, 1000 + ms, 200 + distance * cos(radians), 120 - distance * sin(radians));
    state := poll_and_expect(tprint("% at % degrees", label, degrees), kind);
    poll_snapshot();
    expect_nothing("a swipe lasts one poll");
    forget_gestures();
    return state;
}

check_swipes :: () {
    state := swipe("right", 0, 80, 100, .SWIPE_RIGHT);
    expect_vector("right", state.drag, state.drag_angle, 0.2, 0, 0);
    state = swipe("up", 90, 60, 100, .SWIPE_UP);
    expect_vector("up", state.drag, state.drag_angle, 0, -0.25, PI / 2);
    state = swipe("left", 180, 80, 100, .SWIPE_LEFT);
    expect_vector("left", state.drag, state.drag_angle, -0.2, 0, PI);
    state = swipe("down", 270, 60, 100, .SWIPE_DOWN);
    expect_vector("down", state.drag, state.drag_angle, 0, 0.25, PI * 3 / 2);

    swipe("boundary", 29.5, 100, 100, .SWIPE_RIGHT);
    swipe("boundary", 30.5, 100, 100, .SWIPE_UP);
    swipe("boundary", 149.5, 100, 100, .SWIPE_UP);
    swipe("boundary", 150.5, 100, 100, .SWIPE_LEFT);
    swipe("boundary", 209.5, 100, 100, .SWIPE_LEFT);
    swipe("boundary", 210.5, 100, 100, .SWIPE_DOWN);
    swipe("boundary", 329.5, 100, 100, .SWIPE_DOWN);
    swipe("boundary", 330.5, 100, 100, .SWIPE_RIGHT);

    swipe("0.05 of the width in 0.24 s", 0, 20, 240, .SWIPE_RIGHT);
    swipe("0.05 of the width in 0.26 s", 0, 20, 260, .NONE);
    swipe("no movement in no time", 0, 0, 0, .NONE);

    land(1, 1000, 200, 120);
    slide(1, 1040, 100, 120);
    lift(1, 1050, 100, 120);
    poll_and_expect("swipe within one poll", .SWIPE_LEFT);
    forget_gestures();
}

check_pinch :: () {
    land(1, 1000, 100, 120);
    poll_and_expect("first finger", .TAP);
    land(2, 1010, 200, 120);
    state := poll_and_expect("second finger", .HOLD);
    expect_vector("second finger", state.pinch, state.pinch_angle, 0.25, 0, 0);
    slide(2, 1020, 201, 121);
    poll_and_expect("moved 0.0049", .HOLD);
    slide(2, 1030, 203, 120);
    poll_and_expect("moved 0.0075 apart", .PINCH_OUT);
    slide(2, 1040, 240, 120);
    state = poll_and_expect("apart", .PINCH_OUT);
    expect_vector("apart", state.pinch, state.pinch_angle, 0.35, 0, 0);
    expect_vector("two fingers do not drag", state.drag, state.drag_angle, 0, 0, 0);
    slide(2, 1050, 197, 120);
    poll_and_expect("closer than at the start", .PINCH_IN);
    slide(2, 1060, 100, 60);
    state = poll_and_expect("second finger above", .PINCH_OUT);
    expect_vector("second finger above", state.pinch, state.pinch_angle, 0, -0.25, PI / 2);
    slide(1, 1070, 140, 100);
    state = poll_and_expect("45 degrees between fingers", .PINCH_IN);
    expect_vector("45 degrees between fingers", state.pinch, state.pinch_angle, -0.1, -0.1666667, PI * 3 / 4);
    state = poll_and_expect("pinch without movement", .PINCH_IN);
    slide(1, 1080, 100, 120);
    slide(2, 1080, 200, 120);
    poll_and_expect("back at the start", .HOLD);

    lift(2, 1090, 200, 120);
    poll_snapshot();
    expect_nothing("one finger left");
    slide(1, 1500, 300, 120);
    poll_snapshot();
    expect_nothing("the last finger does not drag");
    lift(1, 1510, 300, 120);
    poll_snapshot();
    expect_nothing("the last finger does not swipe");
    land(1, 1520, 100, 120);
    poll_and_expect("a pinch is not a first tap", .TAP);
    forget_gestures();
}

check_third_finger :: () {
    land(1, 1000, 100, 120);
    land(2, 1000, 200, 120);
    slide(2, 1010, 250, 120);
    poll_and_expect("two fingers", .PINCH_OUT);
    land(3, 1020, 300, 120);
    poll_snapshot();
    expect_nothing("third finger");
    slide(3, 1030, 350, 120);
    poll_snapshot();
    expect_nothing("third finger moves");
    lift(1, 1040, 100, 120);
    slide(2, 1050, 200, 120);
    poll_snapshot();
    expect_nothing("back to two fingers");
    lift(2, 1060, 200, 120);
    land(4, 1070, 150, 120);
    state := poll_and_expect("a new second finger", .HOLD);
    expect_vector("a new second finger", state.pinch, state.pinch_angle, -0.5, 0, PI);
    slide(4, 1080, 100, 120);
    poll_and_expect("a new pinch", .PINCH_OUT);
    forget_gestures();
}

check_cancel :: () {
    land(1, 1000, 200, 120);
    poll_snapshot();
    poll_snapshot();
    cancel(1, 1050, 300, 120);
    poll_snapshot();
    expect_nothing("a canceled finger does not swipe");
    land(1, 1100, 200, 120);
    poll_and_expect("a canceled finger is not a first tap", .TAP);
    cancel(1, 1110, 200, 120);
    poll_snapshot();

    land(1, 1200, 200, 120);
    poll_snapshot();
    poll_snapshot();
    queue_window_event(SDL.SDL_EVENT_WINDOW_FOCUS_LOST, fixture_id);
    lift(1, 1250, 300, 120);
    poll_snapshot();
    expect_nothing("losing focus ends the gesture");
    expect_contacts("losing focus ends the contact");
}

check_enabled :: () {
    m.set_enabled_gestures(.TAP | .SWIPE_LEFT);
    land(1, 1000, 200, 120);
    poll_and_expect("tap enabled", .TAP);
    slide(1, 1010, 210, 120);
    poll_snapshot();
    expect_nothing("hold disabled");
    lift(1, 1050, 100, 120);
    poll_and_expect("swipe left enabled", .SWIPE_LEFT);
    land(1, 2000, 200, 120);
    poll_snapshot();
    poll_snapshot();
    lift(1, 2050, 300, 120);
    poll_snapshot();
    expect_nothing("swipe right disabled");

    m.set_enabled_gestures(.NONE);
    land(1, 3000, 200, 120);
    poll_snapshot();
    expect_nothing("all disabled");
    check(m.touch_contacts().count == 1, "contacts work with all gestures disabled");
    m.set_enabled_gestures();
    expect_gesture("all enabled", .TAP);
    forget_gestures();
}

check_mouse :: () {
    m.set_pointer_transform(offset = .{50, 50}, scale = .{3, 3});
    queue_mouse_motion(990, 300, 200);
    poll_snapshot();
    expect_nothing("motion without a button");
    queue_mouse_button(true, 1000, 100, 120);
    poll_and_expect("left press", .TAP);
    expect_contacts("the mouse is not a contact");
    poll_and_expect("left hold", .HOLD);
    queue_mouse_motion(1301, 140, 80);
    state := poll_and_expect("left drag", .DRAG);
    expect_vector("left drag", state.drag, state.drag_angle, 0.1, -0.1666667, PI / 4);
    queue_mouse_button(false, 1400, 140, 80);
    poll_snapshot();
    expect_nothing("left release");
    m.set_pointer_transform();

    queue_mouse_button(true, 2000, 100, 120);
    poll_snapshot();
    poll_snapshot();
    queue_mouse_button(false, 2050, 100, 40);
    poll_and_expect("mouse swipe", .SWIPE_UP);
    queue_mouse_button(true, 3000, 100, 120, button = 3);
    poll_snapshot();
    expect_nothing("right press");
    queue_mouse_button(false, 3010, 100, 120, button = 3);
    poll_snapshot();
    forget_gestures();
}

check_mouse_events_from_touch :: () {
    queue_mouse_motion(1000, 100, 120, mouse = SDL.SDL_TOUCH_MOUSEID);
    queue_mouse_button(true, 1000, 100, 120, mouse = SDL.SDL_TOUCH_MOUSEID);
    poll_snapshot();
    expect_nothing("mouse press made from touch");
    queue_mouse_motion(1301, 200, 120, mouse = SDL.SDL_TOUCH_MOUSEID);
    queue_mouse_button(false, 1310, 200, 120, mouse = SDL.SDL_TOUCH_MOUSEID);
    poll_snapshot();
    expect_nothing("mouse release made from touch");

    queue_mouse_button(true, 2000, 100, 120);
    poll_snapshot();
    poll_and_expect("mouse hold", .HOLD);
    queue_mouse_motion(2400, 200, 120, mouse = SDL.SDL_TOUCH_MOUSEID);
    state := poll_and_expect("motion made from touch while the mouse holds", .HOLD);
    expect_vector("motion made from touch while the mouse holds", state.drag, state.drag_angle, 0, 0, 0);
    land(1, 2010, 300, 120);
    state = poll_and_expect("a finger takes over from the mouse", .TAP);
    expect_vector("a finger takes over from the mouse", state.drag, state.drag_angle, 0, 0, 0);
    queue_mouse_motion(2400, 200, 120);
    poll_and_expect("the mouse moves under a finger", .HOLD);
    lift(1, 2410, 300, 120);
    queue_mouse_button(false, 2420, 390, 120);
    poll_snapshot();
    expect_nothing("the old mouse press does not swipe");

    land(1, 3000, 100, 120);
    poll_snapshot();
    queue_mouse_button(true, 3010, 300, 120);
    queue_mouse_button(false, 3020, 380, 120);
    poll_and_expect("mouse clicks under a finger", .HOLD);
    forget_gestures();

    queue_mouse_button(true, 4000, 100, 120, mouse = SDL.SDL_PEN_MOUSEID);
    land(1, 4000, 100, 120, screen = SDL.SDL_PEN_TOUCHID);
    poll_and_expect("a pen acts as one mouse", .TAP);
    expect_contacts("a pen is not a contact");
    forget_gestures();
}

check_resize :: () {
    check(SDL.SDL_SetWindowSize(fixture_window, 800, 240), "widen the window");
    land(1, 1000, 100, 120);
    poll_snapshot();
    expect_contacts("wide window", .{m.touch_contacts()[0].id, 200, 120});
    slide(1, 1301, 140, 96);
    state := poll_and_expect("wide window", .DRAG);
    expect_vector("wide window", state.drag, state.drag_angle, 0.1, -0.1, 0.2914568);
    check(SDL.SDL_SetWindowSize(fixture_window, 400, 240), "restore the window");
    forget_gestures();
}

expect_hold_since :: (label: string, start_ns: u64) {
    before := SDL.SDL_GetTicksNS();
    poll_snapshot();
    after := SDL.SDL_GetTicksNS();
    state := expect_gesture(label, .HOLD);
    least := cast(float64) (before - start_ns) / 1000000000;
    most := cast(float64) (after - start_ns) / 1000000000;
    held := cast(float64) state.hold_seconds;
    check(held >= least - 0.0001 && held <= most + 0.0001, "%: held for % s, expected % to % s", label, held, least, most);
}

check_hold_time :: () {
    first := SDL.SDL_GetTicksNS();
    queue_finger(SDL.SDL_EVENT_FINGER_DOWN, 1, first, 100, 120, SCREEN, fixture_id);
    SDL.SDL_Delay(20);
    state := poll_and_expect("press", .TAP);
    check(state.hold_seconds == 0, "a tap has no hold time");
    SDL.SDL_Delay(20);
    expect_hold_since("hold since the press", first);
    SDL.SDL_Delay(20);
    expect_hold_since("hold keeps counting", first);

    second := SDL.SDL_GetTicksNS();
    queue_finger(SDL.SDL_EVENT_FINGER_DOWN, 2, second, 200, 120, SCREEN, fixture_id);
    SDL.SDL_Delay(20);
    expect_hold_since("hold since the second finger", second);
    queue_finger(SDL.SDL_EVENT_FINGER_MOTION, 2, SDL.SDL_GetTicksNS(), 201, 120, SCREEN, fixture_id);
    SDL.SDL_Delay(20);
    expect_hold_since("a small movement keeps the time", second);
    queue_finger(SDL.SDL_EVENT_FINGER_MOTION, 2, SDL.SDL_GetTicksNS(), 300, 120, SCREEN, fixture_id);
    state = poll_and_expect("spread", .PINCH_OUT);
    check(state.hold_seconds == 0, "a pinch has no hold time");
    SDL.SDL_Delay(20);
    returned := SDL.SDL_GetTicksNS();
    queue_finger(SDL.SDL_EVENT_FINGER_MOTION, 2, returned, 200, 120, SCREEN, fixture_id);
    SDL.SDL_Delay(20);
    expect_hold_since("hold since the pinch returned", returned);
    forget_gestures();

    later := SDL.SDL_GetTicksNS() + 3600000000000;
    queue_finger(SDL.SDL_EVENT_FINGER_DOWN, 1, later, 100, 120, SCREEN, fixture_id);
    poll_snapshot();
    state = poll_and_expect("press with a later time", .HOLD);
    check(state.hold_seconds == 0, "a later press was held for % s", state.hold_seconds);
    forget_gestures();
}

session :: () {
    before := live_allocations();
    check_closed();
    open_fixture_window();
    check_contacts();
    check_tap_and_hold();
    check_double_tap();
    check_drag();
    check_drag_in_slow_polls();
    check_swipes();
    check_pinch();
    check_third_finger();
    check_cancel();
    check_enabled();
    check_mouse();
    check_mouse_events_from_touch();
    check_resize();
    check_hold_time();

    m.set_enabled_gestures(.NONE);
    land(1, 1000, 100, 120);
    poll_snapshot();
    m.close_window();
    check_closed();

    open_fixture_window();
    expect_contacts("reopened");
    expect_nothing("reopened");
    land(1, 1000, 100, 120);
    land(2, 1010, 200, 120);
    {
        push_allocator(temp);
        poll_snapshot();
    }
    overwrite_temporary_storage();
    check(m.touch_contacts().count == 2 && m.touch_contacts()[1].x == 200, "contacts outlive temporary storage");
    poll_and_expect("reopening enables every gesture", .HOLD);
    m.close_window();
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
}

main :: () {
    run_in_both_modes(session);
    print("PASS touch and gestures\n");
}
