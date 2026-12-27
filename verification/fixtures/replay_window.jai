#load "dummy_input.jai";
#load "timed_input.jai";
#load "key_usages.jai";
#import "Math";
#import "String";
File_Utilities :: #import "File_Utilities";
Temporary :: #import "Extensions/File";
Win :: #import "Windows";
render_state :: #import "mrknlib/render_state"(m.Color, m.Texture2D, m.FrameStats);

SMALL :: Size.{400, 240};
LARGE :: Size.{800, 480};

Size :: struct {
    width, height: s32;
}

Seen :: struct {
    size: Size;
    resized: bool;
    player: s64;
    w: m.KeyState;
    left: m.KeyState;
    pointer: m.Vector2;
    fingers: s64;
    finger: m.Vector2;
    gesture: m.Gesture;
    drag: m.Vector2;
}

HELD :: m.KeyState.{held = true};
PRESSED :: m.KeyState.{pressed = true, held = true, press_count = 1};
RELEASED :: m.KeyState.{released = true};

same_size :: (a: Size, b: Size) -> bool {
    return a.width == b.width && a.height == b.height;
}

near :: (a: m.Vector2, b: m.Vector2) -> bool {
    return abs(a.x - b.x) < 0.0001 && abs(a.y - b.y) < 0.0001;
}

same_key :: (a: m.KeyState, b: m.KeyState) -> bool {
    return a.pressed == b.pressed && a.held == b.held && a.released == b.released && a.press_count == b.press_count;
}

PLAYER_START :: 200;
PLAYER_STEP :: 4;

player: s64;

move_player :: () {
    if m.is_window_resized() player = m.get_screen_width() / 2;
    if m.is_key_down(.W) player += PLAYER_STEP;
}

look :: () -> Seen {
    return .{
        size = .{m.get_screen_width(), m.get_screen_height()}, resized = m.is_window_resized(), player = player,
        w = m.key_state(.W), left = m.mouse_button_state(.LEFT), pointer = m.get_mouse_position(),
        fingers = m.get_touch_point_count(), finger = m.get_touch_position(0),
        gesture = m.get_gesture_detected(), drag = m.get_gesture_drag_vector()
    };
}

expect_size :: (label: string, expected: Size) {
    size := Size.{m.get_screen_width(), m.get_screen_height()};
    check(same_size(size, expected), "%: the window is %, expected %", label, size, expected);
}

play :: (event: m.AutomationEvent) {
    ok, error := m.play_automation_event(event);
    check(ok && !error, "play %: %", event, error);
}

refuse :: (event: m.AutomationEvent, reason: string) {
    ok, error := m.play_automation_event(event);
    check(!ok && contains(error, reason), "play % returned % with '%'", event, ok, error);
}

show :: (color: m.Color) {
    m.begin_drawing();
    m.clear_background(color);
    ok, error := m.end_drawing();
    check(ok, "show a frame: %", error);
}

open_window :: (flags: m.ConfigFlags = .WINDOW_RESIZABLE, size := SMALL) {
    m.set_config_flags(flags);
    ok, error := m.init_window(size.width, size.height, "mrknlib replay");
    check(ok, "open window: %", error);
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    fixture_window = windows[0];
    fixture_id = SDL.SDL_GetWindowID(fixture_window);
    SDL.SDL_free(windows);
    for 1..5 { m.poll_input_events(); SDL.SDL_Delay(20); }
}

lose_focus :: () {
    queue_window_event(SDL.SDL_EVENT_WINDOW_FOCUS_LOST, fixture_id);
}

SEQUENCE :: (#type () -> ()).[
    () { queue_key(usage_of(.W), true); land(1, 0, 100, 120); },
    () { check(m.set_window_size(LARGE.width, LARGE.height), "a new size by hand"); slide(1, 350, 90, 60); },
    () { lose_focus(); },
    () { queue_key(usage_of(.W), true); queue_mouse_button(true, 2000, 700, 400); },
];

CENTERED_AND_MOVED :: LARGE.width / 2 + PLAYER_STEP;

PLAYER_IN_FRAME :: s64.[PLAYER_START + PLAYER_STEP, CENTERED_AND_MOVED, CENTERED_AND_MOVED, CENTERED_AND_MOVED + PLAYER_STEP];

expect_frame :: (label: string, frame: s64, seen: Seen) {
    check(seen.resized == (frame == 1), "%: frame % says resized %", label, frame, seen.resized);
    check(seen.player == PLAYER_IN_FRAME[frame], "%: frame % has the player at %, expected %", label, frame, seen.player, PLAYER_IN_FRAME[frame]);
    if frame == {
        case 0;
            check(same_size(seen.size, SMALL), "%: frame 0 is %", label, seen.size);
            check(same_key(seen.w, PRESSED), "%: frame 0 has W %", label, seen.w);
            check(seen.fingers == 1 && near(seen.finger, .{100, 120}), "%: frame 0 has the finger at %", label, seen.finger);
        case 1;
            check(same_size(seen.size, LARGE), "%: frame 1 is %", label, seen.size);
            check(same_key(seen.w, HELD), "%: frame 1 has W %", label, seen.w);
            check(seen.fingers == 1 && near(seen.finger, .{180, 120}), "%: frame 1 has the finger at %", label, seen.finger);
            check(seen.gesture == .DRAG && near(seen.drag, .{0.1, 0}), "%: frame 1 has % by %", label, seen.gesture, seen.drag);
        case 2;
            check(same_size(seen.size, LARGE), "%: frame 2 is %", label, seen.size);
            check(same_key(seen.w, RELEASED), "%: frame 2 has W %", label, seen.w);
            check(seen.fingers == 0 && seen.gesture == .NONE, "%: frame 2 has % fingers and %", label, seen.fingers, seen.gesture);
        case 3;
            check(same_key(seen.w, PRESSED) && same_key(seen.left, PRESSED), "%: frame 3 has W % and the button %", label, seen.w, seen.left);
            check(near(seen.pointer, .{700, 400}), "%: frame 3 has the pointer at %", label, seen.pointer);
    }
}

record_sequence :: () -> m.AutomationEventList {
    list: m.AutomationEventList;
    m.set_automation_event_list(*list);
    m.set_automation_event_base_frame(0);
    ok, error := m.start_automation_event_recording();
    check(ok, "start recording: %", error);
    time_origin_ns = SDL.SDL_GetTicksNS();
    player = PLAYER_START;
    for SEQUENCE {
        it();
        show(m.DARKBLUE);
        move_player();
        expect_frame("recording", it_index, look());
    }
    m.stop_automation_event_recording();
    return list;
}

add_resize :: (list: *m.AutomationEventList, frame: s64, size: Size) {
    index := 0;
    while index < list.events.count && list.events[index].frame < frame index += 1;
    array_insert_at(*list.events, .{type = .WINDOW_RESIZE, frame = frame, x = xx size.width, y = xx size.height}, index);
}

replay_sequence :: (label: string, events: [] m.AutomationEvent, interrupt: bool) {
    open_window();
    player = PLAYER_START;
    for 0..SEQUENCE.count - 1 {
        if interrupt lose_focus();
        show(m.DARKGREEN);
        for event: events if event.frame == it play(event);
        move_player();
        expect_frame(label, it, look());
    }
    m.close_window();
}

check_sequence :: () {
    open_window();
    list := record_sequence();
    add_resize(*list, 1, LARGE);
    m.close_window();

    saved, save_error := m.export_automation_event_list(list, "session.txt");
    check(saved, "save the sequence: %", save_error);
    loaded, load_error := m.load_automation_event_list("session.txt");
    check(!load_error && loaded.events.count == list.events.count, "load the sequence: %", load_error);

    replay_sequence("replay", loaded.events, interrupt = false);
    replay_sequence("replay with the focus lost in every frame", loaded.events, interrupt = true);
    m.unload_automation_event_list(loaded);
    m.unload_automation_event_list(list);
}

expect_played_input :: (label: string, held: bool) {
    check(m.is_key_down(.W) == held, "%: W is held %", label, m.is_key_down(.W));
    check(m.is_mouse_button_down(.RIGHT) == held, "%: the button is held %", label, m.is_mouse_button_down(.RIGHT));
    check(m.is_gamepad_button_down(2, .RIGHT_FACE_DOWN) == held, "%: the gamepad button is held", label);
    check(m.get_touch_point_count() == ifx held then 1 else 0, "%: % fingers", label, m.get_touch_point_count());
    check(m.is_gesture_detected(.HOLD) == held, "%: gesture %", label, m.get_gesture_detected());
}

play_held_input :: () {
    play(.{type = .KEY_DOWN, code = xx m.KeyboardKey.W});
    play(.{type = .MOUSE_BUTTON_DOWN, code = xx m.MouseButton.RIGHT, x = 5, y = 6});
    play(.{type = .GAMEPAD_CONNECTED, source = 2});
    play(.{type = .GAMEPAD_BUTTON_DOWN, source = 2, code = xx m.GamepadButton.RIGHT_FACE_DOWN});
    play(.{type = .TOUCH_LANDED, source = 1, x = 7, y = 8});
    m.poll_input_events();
}

check_focus :: () {
    open_window();
    play_held_input();
    queue_key(usage_of(.A), true);
    m.poll_input_events();
    check(m.is_key_down(.A), "the player holds A");
    lose_focus();
    m.poll_input_events();
    check(!m.is_key_down(.A), "the lost focus lets go of the key of the player");
    expect_played_input("the lost focus of the player", held = true);
    play(.{type = .FOCUS_LOST});
    expect_played_input("a played focus loss", held = false);

    play_held_input();
    list: m.AutomationEventList;
    m.set_automation_event_list(*list);
    m.start_automation_event_recording();
    lose_focus();
    m.poll_input_events();
    expect_played_input("a lost focus during a recording", held = false);
    m.stop_automation_event_recording();
    lost := false;
    for list.events if it.type == .FOCUS_LOST lost = true;
    check(lost, "the lost focus is recorded");
    m.unload_automation_event_list(list);
    m.close_window();
}

expect_change :: (label: string, size: Size, resized: bool, maximized := false, minimized := false) {
    for pass: string.["at once", "a frame later"] {
        expect_size(tprint("% %", label, pass), size);
        first := it_index == 0;
        check(m.is_window_resized() == (resized && first), "% %: resized is %", label, pass, m.is_window_resized());
        check(m.is_window_maximized() == maximized, "% %: maximized is %", label, pass, !maximized);
        check(m.is_window_minimized() == minimized, "% %: minimized is %", label, pass, !minimized);
        if first m.poll_input_events();
    }
}

check_window_events :: () {
    open_window(.WINDOW_RESIZABLE | .WINDOW_ALWAYS_RUN);
    SIZE :: Size.{640, 360};
    play(.{type = .WINDOW_RESIZE, x = 640, y = 360});
    expect_change("a played size", SIZE, resized = true);
    play(.{type = .WINDOW_RESIZE, x = 640, y = 360});
    expect_change("the same size again", SIZE, resized = false);
    show(m.MAROON);

    play(.{type = .WINDOW_MAXIMIZE});
    full := Size.{m.get_screen_width(), m.get_screen_height()};
    check(full.width > SIZE.width && full.height > SIZE.height, "the maximized window is %", full);
    expect_change("a played maximizing", full, resized = true, maximized = true);
    show(m.MAROON);
    play(.{type = .WINDOW_MINIMIZE});
    expect_change("a played minimizing", full, resized = false, minimized = true);
    check(m.restore_window(), "restore from minimized");
    m.poll_input_events();
    check(m.restore_window(), "restore from maximized");
    m.poll_input_events();
    expect_size("restored", SIZE);
    check(m.is_window_resized(), "a new size by hand after a played one is missed");

    play(.{type = .WINDOW_MINIMIZE});
    play(.{type = .WINDOW_RESIZE, x = 520, y = 300});
    expect_change("a played size for a minimized window", .{520, 300}, resized = true);
    play(.{type = .WINDOW_RESIZE, x = 640, y = 360});
    m.poll_input_events();
    show(m.MAROON);

    check(m.clear_window_state(.WINDOW_RESIZABLE), "take the sizing frame away");
    refuse(.{type = .WINDOW_MAXIMIZE}, "RESIZABLE");
    play(.{type = .WINDOW_RESIZE, x = 500, y = 300});
    m.poll_input_events();
    expect_size("a played size without a sizing frame", .{500, 300});
    m.close_window();
}

shortest_of_ten_frames :: () -> float64 {
    show(m.BLACK);
    shortest := m.get_time();
    for 1..10 {
        start := m.get_time();
        show(m.BLACK);
        shortest = min(shortest, m.get_time() - start);
    }
    return shortest;
}

check_frame_rate :: () {
    open_window();
    before := shortest_of_ten_frames();
    rate := clamp(cast(s64) (0.25 / before), 1, 10);
    limit := 1.0 / rate;
    play(.{type = .ACTION_SETTARGETFPS, code = xx rate});
    limited := shortest_of_ten_frames();
    check(limited > 0.95 * limit && limited < 1.5 * limit, "the shortest frame at % frames per second takes % s", rate, limited);
    play(.{type = .ACTION_SETTARGETFPS, code = 0});
    after := shortest_of_ten_frames();
    check(after < 0.5 * limit, "the shortest frame without a limit takes % s, before the limit it was % s", after, before);
    m.close_window();
}

expect_screenshot :: (name: string, color: m.Color) {
    image, error := m.load_image(name);
    check(!error && image.width == SMALL.width && image.height == SMALL.height, "% is % x %: %", name, image.width, image.height, error);
    seen := m.get_image_color(image, 200, 120);
    check(seen.r == color.r && seen.g == color.g && seen.b == color.b, "% shows %, expected %", name, seen, color);
    m.unload_image(image);
}

check_screenshots :: () {
    open_window();
    #if render_state.D3D12 {
        show(m.RED);
        refuse(.{type = .ACTION_TAKE_SCREENSHOT}, "Vulkan");
        check(!File_Utilities.file_exists("screenshot000.png"), "a refused screenshot left a file");
    } else {
        refuse(.{type = .ACTION_TAKE_SCREENSHOT}, "has not shown a frame");
        show(m.RED);
        play(.{type = .ACTION_TAKE_SCREENSHOT});
        show(m.BLUE);
        play(.{type = .ACTION_TAKE_SCREENSHOT});
        expect_screenshot("screenshot000.png", m.RED);
        expect_screenshot("screenshot001.png", m.BLUE);
        check(!File_Utilities.file_exists("screenshot002.png"), "two events made more than two files");
    }
    m.close_window();
}

check_pointer :: () {
    open_window(.WINDOW_RESIZABLE | .WINDOW_TOPMOST);
    cursor: Win.POINT;
    check(xx Win.GetCursorPos(*cursor), "find the real pointer");
    check(m.set_window_position(cursor.x - 150, cursor.y - 100), "move the window below the real pointer");
    for 1..10 { m.poll_input_events(); show(m.DARKBLUE); SDL.SDL_Delay(20); }

    play(.{type = .POINTER_MOVED, x = 37, y = 41});
    play(.{type = .WINDOW_RESIZE, x = 600, y = 300});
    for 1..5 { m.poll_input_events(); show(m.DARKBLUE); SDL.SDL_Delay(20); }
    check(near(m.get_mouse_position(), .{37, 41}), "a new size moved the played pointer to %", m.get_mouse_position());

    m.close_window();
}

main :: () {
    folder, failure := Temporary.make_temp_dir("mrknlib-replay-");
    if Temporary.failed(failure) {
        print("FAIL could not create a temporary directory\n");
        exit(1);
    }
    before := get_working_directory();
    set_working_directory(folder.path);

    check_sequence();
    check_focus();
    check_window_events();
    check_frame_rate();
    check_screenshots();
    check_pointer();

    set_working_directory(before);
    Temporary.remove_temp_dir(*folder);
    print("PASS replay in a window\n");
}
