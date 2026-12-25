#import "Basic";
#import "String";
Temporary :: #import "Extensions/File";
File_Utilities :: #import "File_Utilities";
m :: #import "mrknlib";

TITLE :: "mrknlib input events 1\n";

EVERY_KIND :: m.Input_Event.[
    .{kind = .KEY_DOWN, frame = 0, seconds = 0, code = xx m.Key.SPACE},
    .{kind = .KEY_REPEATED, frame = 1, seconds = 0.5, code = xx m.Key._1},
    .{kind = .KEY_UP, frame = 1, seconds = 0.75, code = 100},
    .{kind = .CHARACTER, frame = 2, seconds = 1, code = 0x41},
    .{kind = .CHARACTER, frame = 2, seconds = 1, code = 0x1f600},
    .{kind = .MOUSE_BUTTON_DOWN, frame = 3, seconds = 1.25, code = xx m.Mouse_Button.LEFT, x = 10.5, y = -20},
    .{kind = .MOUSE_BUTTON_UP, frame = 3, seconds = 1.25, code = xx m.Mouse_Button.X2, x = 1, y = 2, skips_gestures = true},
    .{kind = .POINTER_MOVED, frame = 4, seconds = 1.5, x = 3, y = 4.25, motion_x = -5, motion_y = 0.125},
    .{kind = .POINTER_MOVED, frame = 4, seconds = 1.5, x = 3, y = 4, skips_gestures = true},
    .{kind = .POINTER_ENTERED, frame = 5, seconds = 2},
    .{kind = .POINTER_LEFT, frame = 5, seconds = 2},
    .{kind = .WHEEL_MOVED, frame = 5, seconds = 2, x = -0.5, y = 3},
    .{kind = .GAMEPAD_CONNECTED, frame = 6, seconds = 2.5, source = 7},
    .{kind = .GAMEPAD_AXIS_MOVED, frame = 6, seconds = 2.5, source = 7, code = xx m.Gamepad_Axis.RIGHT_TRIGGER, x = 0.75},
    .{kind = .GAMEPAD_BUTTON_DOWN, frame = 6, seconds = 2.5, source = 7, code = xx m.Gamepad_Button.RIGHT_FACE_DOWN},
    .{kind = .GAMEPAD_BUTTON_UP, frame = 7, seconds = 3, source = 7, code = xx m.Gamepad_Button.LEFT_THUMB},
    .{kind = .GAMEPAD_DISCONNECTED, frame = 7, seconds = 3, source = 7},
    .{kind = .TOUCH_LANDED, frame = 8, seconds = -0.25, source = 1, x = 100, y = 50},
    .{kind = .TOUCH_LANDED, frame = 8, seconds = 4, source = 2, x = 1, y = 2, skips_gestures = true},
    .{kind = .TOUCH_MOVED, frame = 8, seconds = 4, source = 1, x = 101, y = 50.5},
    .{kind = .TOUCH_LIFTED, frame = 9, seconds = 4.5, source = 1, x = 102, y = 51},
    .{kind = .TOUCH_CANCELED, frame = 9, seconds = 4.5, source = 2},
    .{kind = .FOCUS_LOST, frame = 10, seconds = 5},
    .{kind = .CLOSE_REQUESTED, frame = 9000000000, seconds = 100},
];

EVERY_KIND_TEXT :: #string TEXT
mrknlib input events 1
0 0 KEY_DOWN SPACE
1 0.5 KEY_REPEATED _1
1 0.75 KEY_UP 100
2 1 CHARACTER U+0041
2 1 CHARACTER U+1f600
3 1.25 MOUSE_BUTTON_DOWN LEFT 10.5 -20
3 1.25 MOUSE_BUTTON_UP X2 1 2 NO_GESTURE
4 1.5 POINTER_MOVED 3 4.25 -5 0.125
4 1.5 POINTER_MOVED 3 4 0 0 NO_GESTURE
5 2 POINTER_ENTERED
5 2 POINTER_LEFT
5 2 WHEEL_MOVED -0.5 3
6 2.5 GAMEPAD_CONNECTED 7
6 2.5 GAMEPAD_AXIS_MOVED 7 RIGHT_TRIGGER 0.75
6 2.5 GAMEPAD_BUTTON_DOWN 7 RIGHT_FACE_DOWN
7 3 GAMEPAD_BUTTON_UP 7 LEFT_THUMB
7 3 GAMEPAD_DISCONNECTED 7
8 -0.25 TOUCH_LANDED 1 100 50
8 4 TOUCH_LANDED 2 1 2 NO_GESTURE
8 4 TOUCH_MOVED 1 101 50.5
9 4.5 TOUCH_LIFTED 1 102 51
9 4.5 TOUCH_CANCELED 2
10 5 FOCUS_LOST
9000000000 100 CLOSE_REQUESTED
TEXT

Bad_Line :: struct {
    reason: string;
    line: string;
}

BAD_LINES :: Bad_Line.[
    .{"a word for the frame", "x 0 FOCUS_LOST"},
    .{"a fraction for the frame", "1.5 0 FOCUS_LOST"},
    .{"a frame above 64 bits", "9223372036854775808 0 FOCUS_LOST"},
    .{"a frame alone", "1"},
    .{"a word for the time", "1 soon FOCUS_LOST"},
    .{"no kind", "1 0"},
    .{"an unknown kind", "1 0 KEY_PUSHED A"},
    .{"a kind in small letters", "1 0 focus_lost"},
    .{"the empty kind", "1 0 NONE"},
    .{"a kind as a number", "1 0 1 A"},
    .{"no key", "1 0 KEY_DOWN"},
    .{"an unknown key", "1 0 KEY_DOWN JUMP"},
    .{"the empty key", "1 0 KEY_DOWN NONE"},
    .{"key 0", "1 0 KEY_DOWN 0"},
    .{"key 512", "1 0 KEY_UP 512"},
    .{"a negative key", "1 0 KEY_UP -4"},
    .{"two keys", "1 0 KEY_DOWN A B"},
    .{"a character without U+", "1 0 CHARACTER 41"},
    .{"a character without digits", "1 0 CHARACTER U+"},
    .{"a character above U+10FFFF", "1 0 CHARACTER U+110000"},
    .{"an unknown mouse button", "1 0 MOUSE_BUTTON_DOWN SIDE 1 2"},
    .{"mouse button 6", "1 0 MOUSE_BUTTON_DOWN 6 1 2"},
    .{"mouse button 0", "1 0 MOUSE_BUTTON_UP 0 1 2"},
    .{"a missing y", "1 0 MOUSE_BUTTON_DOWN LEFT 1"},
    .{"a wrong mark", "1 0 MOUSE_BUTTON_DOWN LEFT 1 2 GESTURE"},
    .{"a missing motion", "1 0 POINTER_MOVED 1 2 3"},
    .{"an extra number", "1 0 WHEEL_MOVED 1 2 3"},
    .{"an x that is no number", "1 0 POINTER_MOVED nan 2 3 4"},
    .{"an infinite y", "1 0 POINTER_MOVED 1 inf 3 4"},
    .{"a horizontal motion above 32 bits", "1 0 POINTER_MOVED 1 2 1e39 4"},
    .{"a vertical motion with letters", "1 0 POINTER_MOVED 1 2 3 4px"},
    .{"gamepad slot 8", "1 0 GAMEPAD_CONNECTED 8"},
    .{"a negative gamepad slot", "1 0 GAMEPAD_DISCONNECTED -1"},
    .{"an unknown gamepad button", "1 0 GAMEPAD_BUTTON_DOWN 0 A"},
    .{"gamepad button 18", "1 0 GAMEPAD_BUTTON_UP 0 18"},
    .{"the empty gamepad button", "1 0 GAMEPAD_BUTTON_UP 0 NONE"},
    .{"an unknown gamepad axis", "1 0 GAMEPAD_AXIS_MOVED 0 LEFT 1"},
    .{"gamepad axis 6", "1 0 GAMEPAD_AXIS_MOVED 0 6 1"},
    .{"a stick past its end", "1 0 GAMEPAD_AXIS_MOVED 0 LEFT_X -1.01"},
    .{"a trigger below 0", "1 0 GAMEPAD_AXIS_MOVED 0 LEFT_TRIGGER -0.5"},
    .{"finger 0", "1 0 TOUCH_LANDED 0 1 2"},
    .{"finger 2147483648", "1 0 TOUCH_CANCELED 2147483648"},
    .{"an infinite time", "1 inf FOCUS_LOST"},
    .{"a time beyond the limit", "1 1.1e9 FOCUS_LOST"},
];

folder: Temporary.Temp_Dir;
live_allocations: s64;

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

check :: (ok: bool, format: string, args: .. Any) {
    if ok return;
    print("FAIL ");
    print(format, ..args);
    print("\n");
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

place :: (name: string, text: string) -> string {
    path := in_folder(name);
    ok, error := m.write_text(path, text);
    check(ok, "place %: %", name, error);
    return path;
}

expect_text :: (label: string, path: string, expected: string) {
    text, error := m.read_text(path);
    check(!error, "%: %", label, error);
    check(text == expected, "%: the file holds\n%\nexpected\n%", label, text, expected);
    free(text);
}

same_bits :: (a: float32, b: float32) -> bool {
    return (cast(*u32) *a).* == (cast(*u32) *b).*;
}

same_event :: (a: m.Input_Event, b: m.Input_Event) -> bool {
    a_seconds := a.seconds;
    b_seconds := b.seconds;
    return a.kind == b.kind && a.frame == b.frame && a.source == b.source && a.code == b.code &&
        (cast(*u64) *a_seconds).* == (cast(*u64) *b_seconds).* && same_bits(a.x, b.x) && same_bits(a.y, b.y) &&
        same_bits(a.motion_x, b.motion_x) && same_bits(a.motion_y, b.motion_y) && a.skips_gestures == b.skips_gestures;
}

expect_events :: (label: string, path: string, expected: [] m.Input_Event) {
    events, error := m.load_input_events(path);
    check(!error, "%: %", label, error);
    check(events.count == expected.count, "%: % events, expected %", label, events.count, expected.count);
    for events check(same_event(it, expected[it_index]), "%: event % is %, expected %", label, it_index, it, expected[it_index]);
    array_free(events);
}

round_trip :: (label: string, events: [] m.Input_Event) {
    path := in_folder("round-trip.txt");
    ok, error := m.save_input_events(path, events);
    check(ok && !error, "%: %", label, error);
    expect_events(label, path, events);
}

check_format :: () {
    path := in_folder("every-kind.txt");
    ok, error := m.save_input_events(path, EVERY_KIND);
    check(ok && !error, "save every kind: %", error);
    expect_text("every kind", path, EVERY_KIND_TEXT);
    expect_events("every kind", path, EVERY_KIND);

    ok, error = m.save_input_events(path, .[]);
    check(ok && !error, "save an empty recording: %", error);
    expect_text("empty recording", path, TITLE);
    expect_events("empty recording", path, .[]);
}

check_accepted_text :: () {
    crlf := replace(EVERY_KIND_TEXT, "\n", "\r\n");
    expect_events("Windows line endings", place("crlf.txt", crlf), EVERY_KIND);
    cut_short := slice(EVERY_KIND_TEXT, 0, EVERY_KIND_TEXT.count - 1);
    expect_events("no last line ending", place("cut.txt", cut_short), EVERY_KIND);
    expect_events("title without a line ending", place("title.txt", "mrknlib input events 1"), .[]);

    lost := m.Input_Event.[.{kind = .FOCUS_LOST, frame = 3, seconds = 0.5}, .{kind = .KEY_UP, frame = 4, seconds = 1, code = 4}];
    expect_events("blank lines and spaces", place("blank.txt", join(TITLE, "\n3  0.5   FOCUS_LOST \n\n4 1 KEY_UP A\n\n",, temp)), lost);
}

check_awkward_numbers :: () {
    LEAST_POSITIVE :: 0h00000001;
    LARGEST_SUBNORMAL :: 0h007fffff;
    LEAST_NORMAL :: 0h00800000;
    LARGEST :: 0h7f7fffff;
    NEGATIVE_ZERO :: 0h80000000;

    events: [..] m.Input_Event;
    floats := float32.[NEGATIVE_ZERO, LEAST_POSITIVE, LARGEST_SUBNORMAL, LEAST_NORMAL, LARGEST, -LARGEST, 0.1, 1.0 / 3, 16777217, 0h3f7fffff];
    for floats {
        next := floats[(it_index + 1) % floats.count];
        array_add(*events, .{kind = .POINTER_MOVED, x = it, y = next, motion_x = -it, motion_y = -next});
    }
    for float64.[-0.0, 0h0000000000000001, 0.1, 1.0 / 3, 123456.789012345, -1.0e9, 1.0e9, 0h3fefffffffffffff] {
        array_add(*events, .{kind = .FOCUS_LOST, seconds = it});
    }
    for s64.[-1, 0x7fffffffffffffff, -0x8000000000000000] array_add(*events, .{kind = .FOCUS_LOST, frame = it});
    for float32.[-1, 1, 0.0000305185, NEGATIVE_ZERO] {
        array_add(*events, .{kind = .GAMEPAD_AXIS_MOVED, code = xx m.Gamepad_Axis.LEFT_Y, x = it});
    }
    check(events[0].x == 0 && (cast(*u32) *events[0].x).* == 0x80000000, "the list starts with negative zero");
    round_trip("awkward numbers", events);
    array_free(events);
}

check_every_code :: () {
    events: [..] m.Input_Event;
    for 1..511 array_add(*events, .{kind = .KEY_DOWN, code = xx it});
    for 1..5 array_add(*events, .{kind = .MOUSE_BUTTON_DOWN, code = xx it});
    for 1..17 array_add(*events, .{kind = .GAMEPAD_BUTTON_DOWN, source = 3, code = xx it});
    for 0..5 array_add(*events, .{kind = .GAMEPAD_AXIS_MOVED, source = 3, code = xx it, x = 0.5});
    for u32.[0, 0x7f, 0xfffd, 0x10ffff] array_add(*events, .{kind = .CHARACTER, code = it});
    for u32.[1, 0x7fffffff] array_add(*events, .{kind = .TOUCH_CANCELED, source = it});
    round_trip("every code", events);
    array_free(events);
}

repeated :: (text: string, count: s64) -> string {
    memory := talloc_string(text.count * count);
    for 0..memory.count - 1 memory[it] = text[it % text.count];
    return memory;
}

expect_load_error :: (label: string, path: string, words: .. string) {
    events, error := m.load_input_events(path);
    check(!events.count && error, "%: % events and error '%'", label, events.count, error);
    for words check(contains(error, it), "%: error '%' does not say '%'", label, error, it);
}

check_refused_text :: () {
    for BAD_LINES {
        path := place("bad.txt", join(TITLE, it.line,, temp));
        expect_load_error(it.reason, path, "Line 2 of ");
        path = place("bad.txt", join(TITLE, "0 0 KEY_DOWN A\r\n\r\n", it.line, "\r\n1 0 FOCUS_LOST\r\n",, temp));
        expect_load_error(it.reason, path, "Line 4 of ");
    }

    for s64.[101, 1000000] {
        digits := tprint("0.%", repeated("1", it - 2));
        for line: string.[tprint("1 % FOCUS_LOST", digits), tprint("1 0 WHEEL_MOVED % 0", digits)] {
            expect_load_error(tprint("a number of % characters", it), place("bad.txt", join(TITLE, line,, temp)), "Line 2 of ");
        }
    }
    longest := join(TITLE, "1 0.", repeated("1", 98), " FOCUS_LOST",, temp);
    events, error := m.load_input_events(place("long.txt", longest));
    check(events.count == 1 && events[0].seconds > 0.1111111 && events[0].seconds < 0.1111112, "a number of 100 characters: %", error);
    array_free(events);

    for string.["", "\n", "0 0 FOCUS_LOST\n", "Mrknlib input events 1\n", "# Automation events exporter v1.0\n", " mrknlib input events 1\n"] {
        expect_load_error(tprint("a file that starts with '%'", it), place("bad.txt", it), "Line 1 of ", "mrknlib input events 1");
    }
    for string.["2", "0", "10", "1.0", "1 ", ""] {
        text := tprint("mrknlib input events %\n0 0 FOCUS_LOST\n", it);
        expect_load_error(tprint("version '%'", it), place("bad.txt", text), "Line 1 of ", "version 1");
    }
    expect_load_error("a missing file", in_folder("missing.txt"), "missing.txt");
}

expect_save_refused :: (label: string, bad: m.Input_Event) {
    path := place("kept.txt", "kept");
    ok, error := m.save_input_events(path, .[.{kind = .FOCUS_LOST}, bad]);
    check(!ok && contains(error, "event 1"), "%: saved % with error '%'", label, ok, error);
    expect_text(label, path, "kept");
}

check_refused_saves :: () {
    infinity: float32 = 0h7f800000;
    not_a_number: float32 = 0h7fc00000;
    expect_save_refused("no kind", .{});
    expect_save_refused("unknown kind", .{kind = cast(m.Input_Event_Kind) 999});
    expect_save_refused("key 512", .{kind = .KEY_DOWN, code = 512});
    expect_save_refused("infinite x", .{kind = .WHEEL_MOVED, x = infinity});
    expect_save_refused("y that is no number", .{kind = .TOUCH_MOVED, source = 1, y = not_a_number});
    expect_save_refused("infinite time", .{kind = .FOCUS_LOST, seconds = infinity});
    expect_save_refused("time that is no number", .{kind = .FOCUS_LOST, seconds = not_a_number});

    ok, error := m.save_input_events(in_folder("absent/recording.txt"), EVERY_KIND);
    check(!ok && error, "save to a missing directory");
}

check_callbacks :: () {
    keep :: (path: string, text: string, user_data: *void) -> bool {
        destination := cast(*string) user_data;
        destination.* = copy_string(text);
        return path == "pack:/session";
    }
    supply :: (path: string, user_data: *void) -> text: string, ok: bool {
        return copy_string("mrknlib input events 1\n7 0.5 KEY_DOWN A\n"), path == "pack:/session";
    }
    kept: string;
    m.set_write_text_callback(keep, *kept);
    m.set_read_text_callback(supply);
    ok, error := m.save_input_events("pack:/session", .[.{kind = .KEY_DOWN, frame = 7, seconds = 0.5, code = 4}]);
    check(ok && kept == "mrknlib input events 1\n7 0.5 KEY_DOWN A\n", "saving uses the text callback: %", error);
    expect_events("loading uses the text callback", "pack:/session", .[.{kind = .KEY_DOWN, frame = 7, seconds = 0.5, code = 4}]);
    ok, error = m.save_input_events("elsewhere", .[]);
    check(!ok && error, "a declined save");
    m.set_write_text_callback(null);
    m.set_read_text_callback(null);
}

check_without_a_window :: () {
    ok, error := m.start_recording_input();
    check(!ok && error, "recording needs a window");
    ok, error = m.play_input_event(.{kind = .KEY_DOWN, code = 4});
    check(!ok && error, "playing needs a window");
    check(!m.key_state(.A).held, "a refused event presses no key");
    events := m.stop_recording_input();
    check(events.count == 0, "nothing was recorded");
    array_free(events);
}

count_allocations :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, allocator_data: *void) -> *void {
    heap := context.default_allocator;
    result := heap.proc(mode, size, old_size, old_memory, heap.data);
    if mode == .ALLOCATE && result live_allocations += 1;
    if mode == .RESIZE && !old_memory && result live_allocations += 1;
    if mode == .FREE && old_memory live_allocations -= 1;
    return result;
}

check_ownership :: () {
    good := place("owned.txt", EVERY_KIND_TEXT);
    empty := place("owned-empty.txt", TITLE);
    bad := place("owned-bad.txt", join(TITLE, "1 0 KEY_DOWN A\n1 0 KEY_DOWN\n",, temp));
    saved := in_folder("owned-saved.txt");
    after_load, after_release: s64;
    {
        push_allocator(.{count_allocations, null});
        events := m.load_input_events(good);
        after_load = live_allocations;
        array_free(events);
        array_free(m.load_input_events(empty));
        m.load_input_events(bad);
        m.save_input_events(saved, EVERY_KIND);
        m.save_input_events(saved, .[.{}]);
        after_release = live_allocations;
    }
    check(after_load == 1, "a loaded list is one block, got %", after_load);
    check(after_release == 0, "% blocks remain", after_release);
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-recording-");
    if Temporary.failed(failure) {
        print("FAIL could not create a temporary directory\n");
        exit(1);
    }

    check_format();
    check_accepted_text();
    check_awkward_numbers();
    check_every_code();
    check_refused_text();
    check_refused_saves();
    check_callbacks();
    check_without_a_window();
    check_ownership();

    Temporary.remove_temp_dir(*folder);
    _, folder_remains := File_Utilities.is_directory(folder.path);
    if folder_remains {
        print("FAIL the temporary directory remains\n");
        exit(1);
    }
    print("PASS recording files, % kinds and % bad lines\n", type_info(m.Input_Event_Kind).values.count - 1, BAD_LINES.count);
}
