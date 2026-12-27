Touch_Contact :: platform.Touch_Contact;
Gesture :: platform.Gesture;
ALL_GESTURES :: platform.ALL_GESTURES;

Gesture_State :: struct {
    kind: Gesture;
    hold_seconds: float32;
    drag: Vec2;
    drag_angle: float32;
    pinch: Vec2;
    pinch_angle: float32;
}

touch_contacts :: () -> [] Touch_Contact {
    return platform.input.contacts;
}

current_gesture :: () -> Gesture_State {
    tracker := *platform.input.gestures;
    if !(tracker.kind & tracker.enabled) return .{};

    state := Gesture_State.{kind = tracker.kind};
    if tracker.kind == .HOLD {
        state.hold_seconds = cast(float32) max(platform.seconds_between(tracker.hold_ns, tracker.poll_ns), 0);
    }
    if tracker.points == 1 {
        state.drag, state.drag_angle = measure(tracker.start[0], tracker.current[0]);
    } else {
        state.pinch, state.pinch_angle = measure(tracker.current[0], tracker.current[1]);
    }
    return state;
}

set_enabled_gestures :: (gestures := ALL_GESTURES) {
    if platform.window.handle != null platform.input.gestures.enabled = gestures;
}

#scope_file

#import "Basic";

platform :: #import "mrknlib/platform"(Button_State);

measure :: (from: platform.Point, to: platform.Point) -> Vec2, float32 {
    fraction := platform.window_fraction(from, to);
    return .{fraction.x, fraction.y}, platform.angle_between(from, to);
}
