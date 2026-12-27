AutomationEvent :: platform.AutomationEvent;
AutomationEventList :: platform.AutomationEventList;
AutomationEventType :: platform.AutomationEventType;

load_automation_event_list :: (file_name: string) -> AutomationEventList, string {
    list: AutomationEventList;
    list.events.allocator = context.allocator;
    if !file_name return list, "";

    text, read_error := load_file_text(file_name);
    if read_error return list, read_error;
    defer free(text);

    rest := text;
    line_number := 0;
    while rest || !line_number {
        _, line, following := split_from_left(rest, #char "\n");
        rest = following;
        line_number += 1;
        line = trim_right(line, "\r");

        event: AutomationEvent;
        error: string;
        if line_number == 1 error = title_error(line);
        else if line event, error = parse_event(line);
        else continue;

        if error {
            array_reset(*list.events);
            return list, reported(tprint("Line % of % is wrong. %", line_number, file_name, error));
        }
        if line_number > 1 array_add(*list.events, event);
    }
    return list, "";
}

unload_automation_event_list :: (list: AutomationEventList) {
    platform.unchoose_list(list);
    array_free(list.events);
}

export_automation_event_list :: (list: AutomationEventList, file_name: string) -> bool, string {
    for list.events {
        error := event_error(it);
        if error return false, reported(tprint("Could not save event %. %", it_index, error));
    }

    builder: String_Builder;
    print_to_builder(*builder, "%1%2\n", FILE_TITLE, formatInt(FILE_VERSION));
    for list.events append_event(*builder, it);

    text := builder_to_string(*builder);
    defer free(text);
    saved, error := save_file_text(file_name, text);
    return saved, error;
}

set_automation_event_list :: (list: *AutomationEventList) {
    platform.choose_list(list);
}

set_automation_event_base_frame :: (frame: s64) {
    platform.set_recorded_frame(frame);
}

start_automation_event_recording :: () -> bool, string {
    if platform.window.handle == null return false, platform.NO_WINDOW;
    if platform.window.reader == .HOST_POLL return false, "Call sdl_events.end_poll() before start_automation_event_recording().";
    if platform.recording.list == null return false, "Call set_automation_event_list() before start_automation_event_recording().";
    if platform.recording.running return false, "Stop the current recording before starting another.";

    platform.begin_recording();
    return true, "";
}

stop_automation_event_recording :: () {
    platform.end_recording();
}

play_automation_event :: (event: AutomationEvent) -> bool, string {
    if platform.window.handle == null return false, platform.NO_WINDOW;
    if platform.window.reader == .HOST_POLL return false, "Call sdl_events.end_poll() before play_automation_event().";
    if platform.recording.running return false, "Stop the current recording before playing events.";

    error := event_error(event);
    if error return false, error;
    if needs_gamepad(event.type) && !is_gamepad_available(event.source) {
        return false, tprint("No gamepad is connected in slot %.", event.source);
    }

    if event.type == {
        case .WINDOW_MAXIMIZE; #through;
        case .WINDOW_MINIMIZE; #through;
        case .WINDOW_RESIZE;          return play_window_change(event);
        case .ACTION_TAKE_SCREENSHOT; return take_numbered_screenshot();
        case .ACTION_SETTARGETFPS;    set_target_fps(event.code);
        case;                         platform.play_event(event);
    }
    return true, "";
}

#scope_file

#import "Basic";
#import "Reflection";
#import "String";
Math :: #import "Math";

platform :: #import "mrknlib/platform";

FILE_TITLE :: "mrknlib input events ";
FILE_VERSION :: 1;
GESTURE_MARK :: "NO_GESTURE";
LONGEST_SECONDS :: 1.0e9;
MOST_NUMBER_CHARACTERS :: 100;
LARGEST_PLAIN_INTEGER :: 1.0e15;
LAST_CODE_POINT :: 0x10ffff;
LARGEST_WINDOW_SIDE :: 65535;

play_window_change :: (event: AutomationEvent) -> ok: bool, error: string {
    ok := false;
    error := "";
    if event.type == {
        case .WINDOW_MAXIMIZE; ok, error = maximize_window();
        case .WINDOW_MINIMIZE; ok, error = minimize_window();
        case .WINDOW_RESIZE;   ok, error = set_window_size(cast(int) event.x, cast(int) event.y);
    }
    if ok platform.follow_played_size();
    return ok, error;
}

next_screenshot := 0;

take_numbered_screenshot :: () -> bool, string {
    ok, error := take_screenshot(tprint("screenshot%.png", formatInt(next_screenshot, minimum_digits = 3)));
    if ok next_screenshot += 1;
    return ok, error;
}

Event_Field :: enum {
    KEY;
    CHARACTER;
    MOUSE_BUTTON;
    SLOT;
    GAMEPAD_BUTTON;
    GAMEPAD_AXIS;
    AXIS_POSITION;
    FINGER;
    X;
    Y;
    MOTION_X;
    MOTION_Y;
    GESTURE_MARK;
    WIDTH;
    HEIGHT;
    FRAME_RATE;
}

event_fields :: (type: AutomationEventType) -> fields: [] Event_Field, known: bool {
    if type == {
        case .KEY_DOWN; #through;
        case .KEY_UP; #through;
        case .KEY_REPEATED;         return Event_Field.[.KEY], true;
        case .CHARACTER;            return Event_Field.[.CHARACTER], true;
        case .MOUSE_BUTTON_DOWN; #through;
        case .MOUSE_BUTTON_UP;      return Event_Field.[.MOUSE_BUTTON, .X, .Y, .GESTURE_MARK], true;
        case .POINTER_MOVED;        return Event_Field.[.X, .Y, .MOTION_X, .MOTION_Y, .GESTURE_MARK], true;
        case .WHEEL_MOVED;          return Event_Field.[.X, .Y], true;
        case .GAMEPAD_CONNECTED; #through;
        case .GAMEPAD_DISCONNECTED; return Event_Field.[.SLOT], true;
        case .GAMEPAD_BUTTON_DOWN; #through;
        case .GAMEPAD_BUTTON_UP;    return Event_Field.[.SLOT, .GAMEPAD_BUTTON], true;
        case .GAMEPAD_AXIS_MOVED;   return Event_Field.[.SLOT, .GAMEPAD_AXIS, .AXIS_POSITION], true;
        case .TOUCH_LANDED;         return Event_Field.[.FINGER, .X, .Y, .GESTURE_MARK], true;
        case .TOUCH_MOVED; #through;
        case .TOUCH_LIFTED;         return Event_Field.[.FINGER, .X, .Y], true;
        case .TOUCH_CANCELED;       return Event_Field.[.FINGER], true;
        case .POINTER_ENTERED; #through;
        case .POINTER_LEFT; #through;
        case .FOCUS_LOST; #through;
        case .CLOSE_REQUESTED; #through;
        case .WINDOW_MAXIMIZE; #through;
        case .WINDOW_MINIMIZE; #through;
        case .ACTION_TAKE_SCREENSHOT; return .[], true;
        case .WINDOW_RESIZE;        return Event_Field.[.WIDTH, .HEIGHT], true;
        case .ACTION_SETTARGETFPS;  return Event_Field.[.FRAME_RATE], true;
    }
    return .[], false;
}

needs_gamepad :: (type: AutomationEventType) -> bool {
    return type == .GAMEPAD_BUTTON_DOWN || type == .GAMEPAD_BUTTON_UP || type == .GAMEPAD_AXIS_MOVED;
}

event_error :: (event: AutomationEvent) -> string {
    fields, known := event_fields(event.type);
    if !known return "Choose a type listed in AutomationEventType.";
    if !(Math.abs(event.seconds) <= LONGEST_SECONDS) return "The time must lie within 1000000000 seconds of the start.";
    for fields {
        error := field_error(event, it);
        if error return error;
    }
    return "";
}

field_error :: (event: AutomationEvent, field: Event_Field) -> string {
    if #complete field == {
        case .KEY;            if event.code == 0 || event.code >= platform.input.keys.count return tprint("There is no key %.", event.code);
        case .CHARACTER;      if event.code > LAST_CODE_POINT return tprint("There is no character %.", event.code);
        case .MOUSE_BUTTON;   if event.code >= platform.input.buttons.count return tprint("There is no mouse button %.", event.code);
        case .SLOT;           if event.source >= MAX_GAMEPADS return tprint("There is no gamepad slot %.", event.source);
        case .GAMEPAD_BUTTON; if event.code == 0 || event.code >= platform.GAMEPAD_BUTTON_COUNT return tprint("There is no gamepad button %.", event.code);
        case .GAMEPAD_AXIS;   if event.code >= type_info(GamepadAxis).values.count return tprint("There is no gamepad axis %.", event.code);
        case .AXIS_POSITION;  if !(Math.abs(event.x) <= 1) return "The axis position must be from -1 to 1.";
        case .FINGER;         if event.source == 0 || event.source > platform.LAST_CONTACT_ID return tprint("There is no finger %.", event.source);
        case .X;              if !Math.is_finite(event.x) return "x must be finite.";
        case .Y;              if !Math.is_finite(event.y) return "y must be finite.";
        case .MOTION_X;       if !Math.is_finite(event.motion_x) return "motion_x must be finite.";
        case .MOTION_Y;       if !Math.is_finite(event.motion_y) return "motion_y must be finite.";
        case .WIDTH;          if !is_window_side(event.x) return tprint("x must be a width in whole numbers from 1 to %.", formatInt(LARGEST_WINDOW_SIDE));
        case .HEIGHT;         if !is_window_side(event.y) return tprint("y must be a height in whole numbers from 1 to %.", formatInt(LARGEST_WINDOW_SIDE));
        case .FRAME_RATE; #through;
        case .GESTURE_MARK;
    }
    return "";
}

is_window_side :: (length: float32) -> bool {
    return length >= 1 && length <= LARGEST_WINDOW_SIDE && Math.floor(length) == length;
}

append_event :: (builder: *String_Builder, event: AutomationEvent) {
    append_integer(builder, event.frame);
    append(builder, " ");
    append_float(builder, event.seconds);
    append(builder, " ");
    append(builder, enum_value_to_name(event.type));
    for event_fields(event.type) append_field(builder, event, it);
    append(builder, "\n");
}

append_field :: (builder: *String_Builder, event: AutomationEvent, field: Event_Field) {
    if field == .GESTURE_MARK && !event.skips_gestures return;

    append(builder, " ");
    if #complete field == {
        case .KEY;            append_name(builder, cast(KeyboardKey) event.code);
        case .CHARACTER;      print_to_builder(builder, "U+%", formatInt(event.code, base = 16, minimum_digits = 4));
        case .MOUSE_BUTTON;   append_name(builder, cast(MouseButton) event.code);
        case .SLOT;           append_integer(builder, event.source);
        case .GAMEPAD_BUTTON; append_name(builder, cast(GamepadButton) event.code);
        case .GAMEPAD_AXIS;   append_name(builder, cast(GamepadAxis) event.code);
        case .AXIS_POSITION;  append_float(builder, event.x);
        case .FINGER;         append_integer(builder, event.source);
        case .X;              append_float(builder, event.x);
        case .Y;              append_float(builder, event.y);
        case .MOTION_X;       append_float(builder, event.motion_x);
        case .MOTION_Y;       append_float(builder, event.motion_y);
        case .GESTURE_MARK;   append(builder, GESTURE_MARK);
        case .WIDTH;          append_float(builder, event.x);
        case .HEIGHT;         append_float(builder, event.y);
        case .FRAME_RATE;     append_integer(builder, event.code);
    }
}

append_name :: (builder: *String_Builder, value: $T) {
    name := enum_value_to_name(value);
    if name append(builder, name);
    else append_integer(builder, cast(s64) value);
}

append_integer :: (builder: *String_Builder, value: s64) {
    print_to_builder(builder, "%", formatInt(value));
}

append_float :: (builder: *String_Builder, value: $T) {
    is_plain_integer := value != 0 && Math.abs(value) < LARGEST_PLAIN_INTEGER && cast(T) cast(s64) value == value;
    if is_plain_integer append_integer(builder, cast(s64) value);
    else print_to_builder(builder, "%", formatFloat(value, mode = .SHORTEST));
}

title_error :: (line: string) -> string {
    if !begins_with(line, FILE_TITLE) return tprint("An input recording starts with \"%1%2\".", FILE_TITLE, FILE_VERSION);
    version := slice(line, FILE_TITLE.count, line.count - FILE_TITLE.count);
    if version != tprint("%", formatInt(FILE_VERSION)) return tprint("This library reads version %, not version %.", FILE_VERSION, version);
    return "";
}

parse_event :: (line: string) -> AutomationEvent, string {
    rest := line;
    event: AutomationEvent;
    ok: bool;

    event.frame, ok = whole_integer(next_word(*rest), s64);
    if !ok return .{}, "It must start with a frame number.";
    event.seconds, ok = whole_float(next_word(*rest), float64);
    if !ok return .{}, "The time in seconds must follow the frame number.";
    type := next_word(*rest);
    event.type, ok = enum_name_to_value(AutomationEventType, type);
    if !ok return .{}, tprint("\"%\" is not a type of event.", type);

    for event_fields(event.type) {
        word := next_word(*rest);
        if it == .GESTURE_MARK && !word break;
        if !parse_field(*event, it, word) return .{}, tprint("\"%\" is not a valid %.", word, field_name(it));
    }
    extra := next_word(*rest);
    if extra return .{}, tprint("\"%\" is one word too many.", extra);
    return event, event_error(event);
}

parse_field :: (event: *AutomationEvent, field: Event_Field, word: string) -> bool {
    ok: bool;
    if #complete field == {
        case .KEY;            event.code, ok = name_or_integer(word, KeyboardKey);
        case .CHARACTER;      if begins_with(word, "U+") event.code, ok = whole_integer(slice(word, 2, word.count - 2), u32, base = 16);
        case .MOUSE_BUTTON;   event.code, ok = name_or_integer(word, MouseButton);
        case .SLOT;           event.source, ok = whole_integer(word, u32);
        case .GAMEPAD_BUTTON; event.code, ok = name_or_integer(word, GamepadButton);
        case .GAMEPAD_AXIS;   event.code, ok = name_or_integer(word, GamepadAxis);
        case .AXIS_POSITION;  event.x, ok = whole_float(word, float32);
        case .FINGER;         event.source, ok = whole_integer(word, u32);
        case .X;              event.x, ok = whole_float(word, float32);
        case .Y;              event.y, ok = whole_float(word, float32);
        case .MOTION_X;       event.motion_x, ok = whole_float(word, float32);
        case .MOTION_Y;       event.motion_y, ok = whole_float(word, float32);
        case .GESTURE_MARK;   ok = word == GESTURE_MARK; event.skips_gestures = ok;
        case .WIDTH;          event.x, ok = whole_float(word, float32);
        case .HEIGHT;         event.y, ok = whole_float(word, float32);
        case .FRAME_RATE;     event.code, ok = whole_integer(word, u32);
    }
    return ok;
}

field_name :: (field: Event_Field) -> string {
    if #complete field == {
        case .KEY;            return "key";
        case .CHARACTER;      return "character";
        case .MOUSE_BUTTON;   return "mouse button";
        case .SLOT;           return "gamepad slot";
        case .GAMEPAD_BUTTON; return "gamepad button";
        case .GAMEPAD_AXIS;   return "gamepad axis";
        case .AXIS_POSITION;  return "axis position";
        case .FINGER;         return "finger";
        case .X;              return "x";
        case .Y;              return "y";
        case .MOTION_X;       return "motion_x";
        case .MOTION_Y;       return "motion_y";
        case .GESTURE_MARK;   return "gesture mark";
        case .WIDTH;          return "width";
        case .HEIGHT;         return "height";
        case .FRAME_RATE;     return "frame rate";
    }
}

next_word :: (line: *string) -> string {
    _, word, rest := split_from_left(trim_left(line.*, " "), #char " ");
    line.* = rest;
    return word;
}

name_or_integer :: (word: string, $T: Type) -> u32, bool {
    value, named := enum_name_to_value(T, word);
    if named return cast(u32) value, true;
    code, ok := whole_integer(word, u32);
    return code, ok;
}

whole_integer :: (word: string, $T: Type, base := 10) -> T, bool {
    value, ok, rest := string_to_int(word, base, T);
    return value, ok && !rest;
}

whole_float :: (word: string, $T: Type) -> T, bool {
    if word.count > MOST_NUMBER_CHARACTERS return 0, false;
    #if T == float32 value, ok, rest := string_to_float(word);
    else             value, ok, rest := string_to_float64(word);
    return value, ok && !rest;
}
