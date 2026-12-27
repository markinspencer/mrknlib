#import "Basic";
#import "String";
Temporary :: #import "Extensions/File";
File_Utilities :: #import "File_Utilities";
m :: #import "mrknlib";

TITLE :: "mrknlib input events 1\n";

EVERY_KIND :: m.AutomationEvent.[
    .{type = .KEY_DOWN, frame = 0, seconds = 0, code = xx m.KeyboardKey.SPACE},
    .{type = .KEY_REPEATED, frame = 1, seconds = 0.5, code = xx m.KeyboardKey.ONE},
    .{type = .KEY_UP, frame = 1, seconds = 0.75, code = 100},
    .{type = .CHARACTER, frame = 2, seconds = 1, code = 0x41},
    .{type = .CHARACTER, frame = 2, seconds = 1, code = 0x1f600},
    .{type = .MOUSE_BUTTON_DOWN, frame = 3, seconds = 1.25, code = xx m.MouseButton.LEFT, x = 10.5, y = -20},
    .{type = .MOUSE_BUTTON_UP, frame = 3, seconds = 1.25, code = xx m.MouseButton.EXTRA, x = 1, y = 2, skips_gestures = true},
    .{type = .POINTER_MOVED, frame = 4, seconds = 1.5, x = 3, y = 4.25, motion_x = -5, motion_y = 0.125},
    .{type = .POINTER_MOVED, frame = 4, seconds = 1.5, x = 3, y = 4, skips_gestures = true},
    .{type = .POINTER_ENTERED, frame = 5, seconds = 2},
    .{type = .POINTER_LEFT, frame = 5, seconds = 2},
    .{type = .WHEEL_MOVED, frame = 5, seconds = 2, x = -0.5, y = 3},
    .{type = .GAMEPAD_CONNECTED, frame = 6, seconds = 2.5, source = 7},
    .{type = .GAMEPAD_AXIS_MOVED, frame = 6, seconds = 2.5, source = 7, code = xx m.GamepadAxis.RIGHT_TRIGGER, x = 0.75},
    .{type = .GAMEPAD_BUTTON_DOWN, frame = 6, seconds = 2.5, source = 7, code = xx m.GamepadButton.RIGHT_FACE_DOWN},
    .{type = .GAMEPAD_BUTTON_UP, frame = 7, seconds = 3, source = 7, code = xx m.GamepadButton.LEFT_THUMB},
    .{type = .GAMEPAD_DISCONNECTED, frame = 7, seconds = 3, source = 7},
    .{type = .TOUCH_LANDED, frame = 8, seconds = -0.25, source = 1, x = 100, y = 50},
    .{type = .TOUCH_LANDED, frame = 8, seconds = 4, source = 2, x = 1, y = 2, skips_gestures = true},
    .{type = .TOUCH_MOVED, frame = 8, seconds = 4, source = 1, x = 101, y = 50.5},
    .{type = .TOUCH_LIFTED, frame = 9, seconds = 4.5, source = 1, x = 102, y = 51},
    .{type = .TOUCH_CANCELED, frame = 9, seconds = 4.5, source = 2},
    .{type = .FOCUS_LOST, frame = 10, seconds = 5},
    .{type = .CLOSE_REQUESTED, frame = 9000000000, seconds = 100},
    .{type = .WINDOW_MAXIMIZE, frame = 9000000001, seconds = 101},
    .{type = .WINDOW_MINIMIZE, frame = 9000000001, seconds = 101},
    .{type = .WINDOW_RESIZE, frame = 9000000002, seconds = 102, x = 800, y = 450},
    .{type = .WINDOW_RESIZE, frame = 9000000002, seconds = 102, x = 1, y = 65535},
    .{type = .ACTION_TAKE_SCREENSHOT, frame = 9000000003, seconds = 103},
    .{type = .ACTION_SETTARGETFPS, frame = 9000000003, seconds = 103, code = 30},
    .{type = .ACTION_SETTARGETFPS, frame = 9000000003, seconds = 103},
];

EVERY_KIND_TEXT :: #string TEXT
mrknlib input events 1
0 0 KEY_DOWN SPACE
1 0.5 KEY_REPEATED ONE
1 0.75 KEY_UP 100
2 1 CHARACTER U+0041
2 1 CHARACTER U+1f600
3 1.25 MOUSE_BUTTON_DOWN LEFT 10.5 -20
3 1.25 MOUSE_BUTTON_UP EXTRA 1 2 NO_GESTURE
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
9000000001 101 WINDOW_MAXIMIZE
9000000001 101 WINDOW_MINIMIZE
9000000002 102 WINDOW_RESIZE 800 450
9000000002 102 WINDOW_RESIZE 1 65535
9000000003 103 ACTION_TAKE_SCREENSHOT
9000000003 103 ACTION_SETTARGETFPS 30
9000000003 103 ACTION_SETTARGETFPS 0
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
    .{"the empty key", "1 0 KEY_DOWN NULL"},
    .{"key 0", "1 0 KEY_DOWN 0"},
    .{"key 512", "1 0 KEY_UP 512"},
    .{"a negative key", "1 0 KEY_UP -4"},
    .{"two keys", "1 0 KEY_DOWN A B"},
    .{"a character without U+", "1 0 CHARACTER 41"},
    .{"a character without digits", "1 0 CHARACTER U+"},
    .{"a character above U+10FFFF", "1 0 CHARACTER U+110000"},
    .{"an unknown mouse button", "1 0 MOUSE_BUTTON_DOWN X1 1 2"},
    .{"mouse button 7", "1 0 MOUSE_BUTTON_DOWN 7 1 2"},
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
    .{"the empty gamepad button", "1 0 GAMEPAD_BUTTON_UP 0 UNKNOWN"},
    .{"an unknown gamepad axis", "1 0 GAMEPAD_AXIS_MOVED 0 LEFT 1"},
    .{"gamepad axis 6", "1 0 GAMEPAD_AXIS_MOVED 0 6 1"},
    .{"a stick past its end", "1 0 GAMEPAD_AXIS_MOVED 0 LEFT_X -1.01"},
    .{"a trigger past its end", "1 0 GAMEPAD_AXIS_MOVED 0 LEFT_TRIGGER -1.01"},
    .{"finger 0", "1 0 TOUCH_LANDED 0 1 2"},
    .{"finger 2147483648", "1 0 TOUCH_CANCELED 2147483648"},
    .{"a width without a height", "1 0 WINDOW_RESIZE 800"},
    .{"width 0", "1 0 WINDOW_RESIZE 0 450"},
    .{"half a pixel", "1 0 WINDOW_RESIZE 800 450.5"},
    .{"a height above 65535", "1 0 WINDOW_RESIZE 800 65536"},
    .{"no frame rate", "1 0 ACTION_SETTARGETFPS"},
    .{"a negative frame rate", "1 0 ACTION_SETTARGETFPS -1"},
    .{"a name for a screenshot", "1 0 ACTION_TAKE_SCREENSHOT one.png"},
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
    ok, error := m.save_file_text(path, text);
    check(ok, "place %: %", name, error);
    return path;
}

expect_text :: (label: string, path: string, expected: string) {
    text, error := m.load_file_text(path);
    check(!error, "%: %", label, error);
    check(text == expected, "%: the file holds\n%\nexpected\n%", label, text, expected);
    free(text);
}

same_bits :: (a: float32, b: float32) -> bool {
    return (cast(*u32) *a).* == (cast(*u32) *b).*;
}

same_event :: (a: m.AutomationEvent, b: m.AutomationEvent) -> bool {
    a_seconds := a.seconds;
    b_seconds := b.seconds;
    return a.type == b.type && a.frame == b.frame && a.source == b.source && a.code == b.code &&
        (cast(*u64) *a_seconds).* == (cast(*u64) *b_seconds).* && same_bits(a.x, b.x) && same_bits(a.y, b.y) &&
        same_bits(a.motion_x, b.motion_x) && same_bits(a.motion_y, b.motion_y) && a.skips_gestures == b.skips_gestures;
}

expect_events :: (label: string, path: string, expected: [] m.AutomationEvent) {
    list, error := m.load_automation_event_list(path);
    events := list.events;
    check(!error, "%: %", label, error);
    check(events.count == expected.count, "%: % events, expected %", label, events.count, expected.count);
    for events check(same_event(it, expected[it_index]), "%: event % is %, expected %", label, it_index, it, expected[it_index]);
    m.unload_automation_event_list(list);
}

export :: (events: [] m.AutomationEvent, path: string) -> bool, string {
    ok, error := m.export_automation_event_list(.{events = events}, path);
    return ok, error;
}

round_trip :: (label: string, events: [] m.AutomationEvent) {
    path := in_folder("round-trip.txt");
    ok, error := export(events, path);
    check(ok && !error, "%: %", label, error);
    expect_events(label, path, events);
}

check_format :: () {
    path := in_folder("every-kind.txt");
    ok, error := export(EVERY_KIND, path);
    check(ok && !error, "save every kind: %", error);
    expect_text("every kind", path, EVERY_KIND_TEXT);
    expect_events("every kind", path, EVERY_KIND);

    ok, error = export(.[], path);
    check(ok && !error, "save an empty recording: %", error);
    expect_text("empty recording", path, TITLE);
    expect_events("empty recording", path, .[]);
}

check_empty_name :: () {
    list, error := m.load_automation_event_list("");
    check(!list.events.count && !error, "an empty name gives % events and error '%'", list.events.count, error);
}

check_accepted_text :: () {
    crlf := replace(EVERY_KIND_TEXT, "\n", "\r\n");
    expect_events("Windows line endings", place("crlf.txt", crlf), EVERY_KIND);
    cut_short := slice(EVERY_KIND_TEXT, 0, EVERY_KIND_TEXT.count - 1);
    expect_events("no last line ending", place("cut.txt", cut_short), EVERY_KIND);
    expect_events("title without a line ending", place("title.txt", "mrknlib input events 1"), .[]);

    lost := m.AutomationEvent.[.{type = .FOCUS_LOST, frame = 3, seconds = 0.5}, .{type = .KEY_UP, frame = 4, seconds = 1, code = xx m.KeyboardKey.A}];
    expect_events("blank lines and spaces", place("blank.txt", join(TITLE, "\n3  0.5   FOCUS_LOST \n\n4 1 KEY_UP A\n\n",, temp)), lost);
}

check_awkward_numbers :: () {
    LEAST_POSITIVE :: 0h00000001;
    LARGEST_SUBNORMAL :: 0h007fffff;
    LEAST_NORMAL :: 0h00800000;
    LARGEST :: 0h7f7fffff;
    NEGATIVE_ZERO :: 0h80000000;

    events: [..] m.AutomationEvent;
    floats := float32.[NEGATIVE_ZERO, LEAST_POSITIVE, LARGEST_SUBNORMAL, LEAST_NORMAL, LARGEST, -LARGEST, 0.1, 1.0 / 3, 16777217, 0h3f7fffff];
    for floats {
        next := floats[(it_index + 1) % floats.count];
        array_add(*events, .{type = .POINTER_MOVED, x = it, y = next, motion_x = -it, motion_y = -next});
    }
    for float64.[-0.0, 0h0000000000000001, 0.1, 1.0 / 3, 123456.789012345, -1.0e9, 1.0e9, 0h3fefffffffffffff] {
        array_add(*events, .{type = .FOCUS_LOST, seconds = it});
    }
    for s64.[-1, 0x7fffffffffffffff, -0x8000000000000000] array_add(*events, .{type = .FOCUS_LOST, frame = it});
    for float32.[-1, 1, 0.0000305185, NEGATIVE_ZERO] {
        array_add(*events, .{type = .GAMEPAD_AXIS_MOVED, code = xx m.GamepadAxis.LEFT_Y, x = it});
    }
    check(events[0].x == 0 && (cast(*u32) *events[0].x).* == 0x80000000, "the list starts with negative zero");
    round_trip("awkward numbers", events);
    array_free(events);
}

check_every_code :: () {
    events: [..] m.AutomationEvent;
    for 1..cast(s64) m.KeyboardKey.KB_MENU array_add(*events, .{type = .KEY_DOWN, code = xx it});
    for 1..5 array_add(*events, .{type = .MOUSE_BUTTON_DOWN, code = xx it});
    for 1..17 array_add(*events, .{type = .GAMEPAD_BUTTON_DOWN, source = 3, code = xx it});
    for 0..5 array_add(*events, .{type = .GAMEPAD_AXIS_MOVED, source = 3, code = xx it, x = 0.5});
    for u32.[0, 0x7f, 0xfffd, 0x10ffff] array_add(*events, .{type = .CHARACTER, code = it});
    for u32.[1, 0x7fffffff] array_add(*events, .{type = .TOUCH_CANCELED, source = it});
    round_trip("every code", events);
    array_free(events);
}

repeated :: (text: string, count: s64) -> string {
    memory := talloc_string(text.count * count);
    for 0..memory.count - 1 memory[it] = text[it % text.count];
    return memory;
}

expect_load_error :: (label: string, path: string, words: .. string) {
    list, error := m.load_automation_event_list(path);
    events := list.events;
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
    list, error := m.load_automation_event_list(place("long.txt", longest));
    events := list.events;
    check(events.count == 1 && events[0].seconds > 0.1111111 && events[0].seconds < 0.1111112, "a number of 100 characters: %", error);
    m.unload_automation_event_list(list);

    for string.["", "\n", "0 0 FOCUS_LOST\n", "Mrknlib input events 1\n", "# Automation events exporter v1.0\n", " mrknlib input events 1\n"] {
        expect_load_error(tprint("a file that starts with '%'", it), place("bad.txt", it), "Line 1 of ", "mrknlib input events 1");
    }
    for string.["2", "0", "10", "1.0", "1 ", ""] {
        text := tprint("mrknlib input events %\n0 0 FOCUS_LOST\n", it);
        expect_load_error(tprint("version '%'", it), place("bad.txt", text), "Line 1 of ", "version 1");
    }
    expect_load_error("a missing file", in_folder("missing.txt"), "missing.txt");
}

expect_save_refused :: (label: string, bad: m.AutomationEvent) {
    path := place("kept.txt", "kept");
    ok, error := export(.[.{type = .FOCUS_LOST}, bad], path);
    check(!ok && contains(error, "event 1"), "%: saved % with error '%'", label, ok, error);
    expect_text(label, path, "kept");
}

check_refused_saves :: () {
    infinity: float32 = 0h7f800000;
    not_a_number: float32 = 0h7fc00000;
    expect_save_refused("no kind", .{});
    expect_save_refused("unknown kind", .{type = cast(m.AutomationEventType) 999});
    expect_save_refused("key 512", .{type = .KEY_DOWN, code = 512});
    expect_save_refused("infinite x", .{type = .WHEEL_MOVED, x = infinity});
    expect_save_refused("y that is no number", .{type = .TOUCH_MOVED, source = 1, y = not_a_number});
    expect_save_refused("infinite time", .{type = .FOCUS_LOST, seconds = infinity});
    expect_save_refused("time that is no number", .{type = .FOCUS_LOST, seconds = not_a_number});

    ok, error := export(EVERY_KIND, in_folder("absent/recording.txt"));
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
    m.set_save_file_text_callback(keep, *kept);
    m.set_load_file_text_callback(supply);
    ok, error := export(.[.{type = .KEY_DOWN, frame = 7, seconds = 0.5, code = xx m.KeyboardKey.A}], "pack:/session");
    check(ok && kept == "mrknlib input events 1\n7 0.5 KEY_DOWN A\n", "saving uses the text callback: %", error);
    expect_events("loading uses the text callback", "pack:/session", .[.{type = .KEY_DOWN, frame = 7, seconds = 0.5, code = xx m.KeyboardKey.A}]);
    ok, error = export(.[], "elsewhere");
    check(!ok && error, "a declined save");
    m.set_save_file_text_callback(null);
    m.set_load_file_text_callback(null);
}

Recording_Text :: struct {
    text: string;
    saved: string;
}

supply_recording :: (path: string, user_data: *void) -> text: string, ok: bool {
    recording := cast(*Recording_Text) user_data;
    return copy_string(recording.text), true;
}

keep_recording :: (path: string, text: string, user_data: *void) -> bool {
    recording := cast(*Recording_Text) user_data;
    recording.saved = copy_string(text);
    return true;
}

check_every_cut :: () {
    PATH :: "pack:/session";
    recording: Recording_Text;
    m.set_load_file_text_callback(supply_recording, *recording);
    push_allocator(.{count_allocations, null});
    for size: 0..EVERY_KIND_TEXT.count {
        recording.text = slice(EVERY_KIND_TEXT, 0, size);
        complete_lines, line_start := 0;
        for cast([] u8) recording.text if it == #char "\n" {
            complete_lines += 1;
            line_start = it_index + 1;
        }
        complete_events := max(complete_lines - 1, 0);
        ends_with_a_line := complete_lines && line_start == size;

        before := live_allocations;
        list, error := m.load_automation_event_list(PATH);
        if error {
            check(!ends_with_a_line, "cut to % bytes at the end of a line: %", size, error);
            check(contains(error, tprint("Line % of %", complete_lines + 1, PATH)), "cut to % bytes: %", size, error);
            check(!list.events.count, "cut to % bytes gives % events and an error", size, list.events.count);
        } else {
            in_last_line := list.events.count - complete_events;
            check(in_last_line == 0 || (in_last_line == 1 && !ends_with_a_line), "cut to % bytes gives % events", size, list.events.count);
            for 0..complete_events - 1 {
                check(same_event(list.events[it], EVERY_KIND[it]), "cut to % bytes: event % is %", size, it, list.events[it]);
            }
            if in_last_line {
                last, whole := list.events[complete_events], EVERY_KIND[complete_events];
                check(last.type == whole.type && last.frame == whole.frame, "cut to % bytes: the last event is %", size, last);
            }
        }
        m.unload_automation_event_list(list);
        check(live_allocations == before, "cut to % bytes leaves % allocations", size, live_allocations - before);
        reset_temporary_storage();
    }
    m.set_load_file_text_callback(null);
}

check_changed_bytes :: () {
    PATH :: "pack:/session";
    recording: Recording_Text;
    m.set_load_file_text_callback(supply_recording, *recording);
    m.set_save_file_text_callback(keep_recording, *recording);
    push_allocator(.{count_allocations, null});
    changed := copy_string(EVERY_KIND_TEXT);
    defer free(changed);
    refused := 0;
    for index: 0..changed.count - 1 for bit: 0..7 {
        changed[index] ^= cast(u8) (1 << bit);
        recording.text = changed;
        before := live_allocations;
        list, error := m.load_automation_event_list(PATH);
        if error {
            refused += 1;
            check(!list.events.count && contains(error, PATH), "bit % of byte % changed: % events and \"%\"", bit, index, list.events.count, error);
        } else {
            ok, save_error := export(list.events, PATH);
            check(ok, "bit % of byte % changed: an event cannot be saved again: %", bit, index, save_error);
            free(recording.saved);
        }
        m.unload_automation_event_list(list);
        check(live_allocations == before, "bit % of byte % changed leaves % allocations", bit, index, live_allocations - before);
        changed[index] ^= cast(u8) (1 << bit);
        reset_temporary_storage();
    }
    m.set_load_file_text_callback(null);
    m.set_save_file_text_callback(null);
    print("% of % changed bits refused\n", refused, changed.count * 8);
}

check_without_a_window :: () {
    recorded: m.AutomationEventList;
    m.set_automation_event_list(*recorded);
    ok, error := m.start_automation_event_recording();
    check(!ok && error, "recording needs a window");
    ok, error = m.play_automation_event(.{type = .KEY_DOWN, code = xx m.KeyboardKey.A});
    check(!ok && error, "playing needs a window");
    check(!m.is_key_down(.A), "a refused event presses no key");
    m.stop_automation_event_recording();
    check(recorded.events.count == 0, "nothing was recorded");
    m.unload_automation_event_list(recorded);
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
        list := m.load_automation_event_list(good);
        after_load = live_allocations;
        m.unload_automation_event_list(list);
        m.unload_automation_event_list(m.load_automation_event_list(empty));
        m.load_automation_event_list(bad);
        export(EVERY_KIND, saved);
        export(.[.{}], saved);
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
    check_empty_name();
    check_accepted_text();
    check_awkward_numbers();
    check_every_code();
    check_refused_text();
    check_refused_saves();
    check_callbacks();
    check_every_cut();
    check_changed_bytes();
    check_without_a_window();
    check_ownership();

    Temporary.remove_temp_dir(*folder);
    _, folder_remains := File_Utilities.is_directory(folder.path);
    if folder_remains {
        print("FAIL the temporary directory remains\n");
        exit(1);
    }
    print("PASS recording files, % kinds and % bad lines\n", type_info(m.AutomationEventType).values.count - 1, BAD_LINES.count);
}
