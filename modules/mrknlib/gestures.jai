Gesture :: platform.Gesture;
ALL_GESTURES :: platform.ALL_GESTURES;

get_touch_point_count :: () -> s64 {
    return platform.input.contacts.count;
}

get_touch_position :: (index: s64) -> Vector2 {
    contacts := platform.input.contacts;
    if index >= 0 && index < contacts.count return .{contacts[index].x, contacts[index].y};
    if index == 0 return .{platform.input.x, platform.input.y};
    return .{-1, -1};
}

get_touch_x :: () -> s32 {
    return cast(s32) get_touch_position(0).x;
}

get_touch_y :: () -> s32 {
    return cast(s32) get_touch_position(0).y;
}

get_touch_point_id :: (index: s64) -> s64 {
    contacts := platform.input.contacts;
    return ifx index >= 0 && index < contacts.count then cast(s64) contacts[index].id else -1;
}

set_gestures_enabled :: (flags: Gesture) {
    platform.enabled_gestures = flags;
}

is_gesture_detected :: (gesture: Gesture) -> bool {
    return get_gesture_detected() == gesture;
}

get_gesture_detected :: () -> Gesture {
    return platform.input.gestures.kind & platform.enabled_gestures;
}

get_gesture_hold_duration :: () -> float32 {
    tracker := *platform.input.gestures;
    if tracker.kind != .HOLD return 0;
    return cast(float32) max(platform.seconds_between(tracker.hold_ns, tracker.poll_ns), 0);
}

get_gesture_drag_vector :: () -> Vector2 {
    from, to := drag();
    return fraction_of_window(from, to);
}

get_gesture_drag_angle :: () -> float32 {
    from, to := drag();
    return degrees_between(from, to);
}

get_gesture_pinch_vector :: () -> Vector2 {
    from, to := pinch();
    return fraction_of_window(from, to);
}

get_gesture_pinch_angle :: () -> float32 {
    from, to := pinch();
    return degrees_between(from, to);
}

#scope_file

#import "Basic";
Math :: #import "Math";

platform :: #import "mrknlib/platform";

drag :: () -> from: platform.Point, to: platform.Point {
    tracker := *platform.input.gestures;
    if tracker.kind == .NONE || tracker.points != 1 return .{}, .{};
    return tracker.start[0], tracker.current[0];
}

pinch :: () -> from: platform.Point, to: platform.Point {
    tracker := *platform.input.gestures;
    if tracker.kind == .NONE || tracker.points == 1 return .{}, .{};
    return tracker.current[0], tracker.current[1];
}

degrees_between :: (from: platform.Point, to: platform.Point) -> float32 {
    return platform.angle_between(from, to) * (180 / Math.PI);
}

fraction_of_window :: (from: platform.Point, to: platform.Point) -> Vector2 {
    fraction := platform.window_fraction(from, to);
    return .{fraction.x, fraction.y};
}
