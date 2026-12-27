# Record and play input

Record what a player does and play it back later. While you play it,
`is_key_down`, `get_mouse_position` and all other [input calls](input.md) give the
recorded answers again. This helps to repeat a bug, to show a demo or to test a
game without a player.

Press S to start and to stop the recording, and P to play it.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "S records, P plays");
    defer close_window();
    set_target_fps(60);

    list := load_automation_event_list("");
    defer unload_automation_event_list(list);
    set_automation_event_list(*list);

    recording := false;
    playing := false;
    frame := 0;
    next := 0;
    x: float32 = 400;

    while !window_should_close() {
        if playing {
            if next == list.events.count {
                playing = false;
                play_automation_event(.{type = .FOCUS_LOST});
            }
            while next < list.events.count && list.events[next].frame == frame {
                play_automation_event(list.events[next]);
                next += 1;
            }
            frame += 1;
        }

        if is_key_down(.RIGHT) x += 4;
        if is_key_down(.LEFT) x -= 4;

        if is_key_pressed(.S) && !playing {
            recording = !recording;
            if recording {
                x = 400;
                list.events.count = 0;
                set_automation_event_base_frame(0);
                start_automation_event_recording();
            } else {
                stop_automation_event_recording();
            }
        }
        if is_key_pressed(.P) && !recording && !playing {
            playing = true;
            frame = 0;
            next = 0;
            x = 400;
        }

        begin_drawing();
        clear_background(ifx recording then MAROON else DARKBLUE);
        draw_circle(.{x, 225}, 20, GOLD);
        end_drawing();
        reset_temporary_storage();
    }
}
```

| Call | What it does |
| --- | --- |
| `list, error := load_automation_event_list(file_name)` | Loads a recording. An empty name gives an empty list to record into. |
| `unload_automation_event_list(list)` | Frees the list. |
| `ok, error := export_automation_event_list(list, file_name)` | Saves a recording. |
| `set_automation_event_list(*list)` | Chooses the list that recordings go into. |
| `set_automation_event_base_frame(frame)` | Gives the next frame this number. |
| `ok, error := start_automation_event_recording()` | Starts to record. |
| `stop_automation_event_recording()` | Stops to record. |
| `ok, error := play_automation_event(event)` | Plays one event, as if the player had done it. |

## Record

- A list owns its events. A copy of the variable is not a second list, it shows
  the same events. Unload a list only once. A second time, also through a copy,
  frees the memory twice, as in raylib.
- After `set_automation_event_list(*list)` mrknlib keeps the address of your
  variable. Until you choose another list or unload this one, do not move the
  variable and do not free or replace its array `list.events`.
- To get rid of a list, call `unload_automation_event_list`. It also ends its
  recording. Load and choose another list before you record again.
- A new recording is added to the end of the list. Set `list.events.count = 0`
  before it to start with an empty one.
- Frames count from the moment the window opened. Set the base frame to 0 before
  the start, and the first recorded frame is 0.
- Everything that is held at the start is recorded in the first frame.
- `close_window` stops the recording. The events stay in the list.
- Dropped files are not recorded.

## Play

- Play all events of a frame at the start of one pass of your loop, in order.
- What the player really does still counts. Leave the keys and the mouse alone
  while a recording plays.
- Another window may come to the front. Played keys, buttons and fingers stay
  held, only the real ones are let go.
- Keys that were held at the end stay held. `.{type = .FOCUS_LOST}` lets go of
  everything.
- The input repeats exactly, the time does not. A game that moves by
  `get_frame_time()` ends up at a slightly different place. Move by a fixed step
  if it must be the same.
- The window needs the same size for the same [gestures](gestures.md). A
  recording does not contain its size, so [play it too](#play-a-new-window-size).
- You cannot play events while you record.
- A played gamepad needs no real one. `get_gamepad_name` calls it
  `Played gamepad`, and it cannot vibrate. A real one that is plugged in keeps its
  name.

With [host events](events.md), play the events after `end_poll()`.

## Play a new window size

These events change the window or the program. As in raylib, they can be played,
but the recorder does not write them. Play them yourself, or add them to
`list.events`.

| `type` | What it does |
| --- | --- |
| `.WINDOW_RESIZE` | Calls `set_window_size` with `x` as the width and `y` as the height |
| `.WINDOW_MAXIMIZE`, `.WINDOW_MINIMIZE` | Calls `maximize_window` or `minimize_window` |
| `.ACTION_TAKE_SCREENSHOT` | Saves `screenshot000.png`, then `screenshot001.png` and so on, with `take_screenshot` |
| `.ACTION_SETTARGETFPS` | Calls `set_target_fps` with `code`. 0 means no limit. |

This makes a recording start in the size that it was made in.

```jai
array_insert_at(*list.events, .{type = .WINDOW_RESIZE, x = 800, y = 450}, 0);
```

- If the size changed during the recording, add one more `.WINDOW_RESIZE` with the
  `frame` of the change, before the other events of that frame.
- The change counts at once. `get_screen_width()`, `is_window_resized()`,
  `is_window_maximized()` and `is_window_minimized()` give the new answers right
  after the event, as in raylib. `is_window_resized()` is `false` again in the next
  frame.
- The call returns the same error as the call in the table. A window without
  `.WINDOW_RESIZABLE` cannot be maximized, for example.
- After `.WINDOW_MINIMIZE` the program rests until the window is restored, unless
  it has `.WINDOW_ALWAYS_RUN`.
- Screenshots need the Vulkan renderer. A program that contains
  `play_automation_event` [copies every frame](textures.md#take-a-screenshot) for
  them on the graphics card.

## Events

You can also write events yourself.

```jai
play_automation_event(.{type = .KEY_DOWN, code = xx KeyboardKey.SPACE});
```

| `type` | Fields |
| --- | --- |
| `.KEY_DOWN`, `.KEY_UP`, `.KEY_REPEATED` | `code` is a `KeyboardKey` |
| `.CHARACTER` | `code` is a Unicode number |
| `.MOUSE_BUTTON_DOWN`, `.MOUSE_BUTTON_UP` | `code` is a `MouseButton`, `x`, `y` |
| `.POINTER_MOVED` | `x`, `y`, `motion_x`, `motion_y` |
| `.WHEEL_MOVED` | `x`, `y` |
| `.GAMEPAD_CONNECTED`, `.GAMEPAD_DISCONNECTED` | `source` is the gamepad |
| `.GAMEPAD_BUTTON_DOWN`, `.GAMEPAD_BUTTON_UP` | `source`, `code` is a `GamepadButton` |
| `.GAMEPAD_AXIS_MOVED` | `source`, `code` is a `GamepadAxis`, `x` |
| `.TOUCH_LANDED`, `.TOUCH_MOVED`, `.TOUCH_LIFTED` | `source` is the finger, from 1 up, `x`, `y` |
| `.TOUCH_CANCELED` | `source` |
| `.POINTER_ENTERED`, `.POINTER_LEFT`, `.FOCUS_LOST`, `.CLOSE_REQUESTED` | None |
| `.WINDOW_RESIZE` | `x` is the width, `y` is the height, whole numbers from 1 to 65535 |
| `.ACTION_SETTARGETFPS` | `code` is the number of frames per second |
| `.WINDOW_MAXIMIZE`, `.WINDOW_MINIMIZE`, `.ACTION_TAKE_SCREENSHOT` | None |

- `frame` is the number of the frame. `seconds` is the time since the start of the
  recording. Gestures need it, so let it grow.
- Positions are the ones before `set_mouse_offset` and `set_mouse_scale`.
- A stick and a trigger go from -1 to 1. A trigger at rest is at -1. Moving it does
  not press `.LEFT_TRIGGER_2` by itself. That is a button event.
- `skips_gestures` marks an event that makes no gesture. The recorder sets it for
  mouse events that come from a finger.
- An event with a wrong number is refused with an error and changes nothing. So is
  a button or an axis of a gamepad that is not there.

## Files

A recording is a text file with one event in each line: the frame, the seconds,
the type and its fields.

```text
mrknlib input events 1
0 0.25 KEY_DOWN SPACE
1 0.5 POINTER_MOVED 10.5 20 3 -2
1 0.5 MOUSE_BUTTON_DOWN LEFT 10.5 20
2 0.75 CHARACTER U+00e9
2 0.75 GAMEPAD_AXIS_MOVED 0 LEFT_X -0.5
3 1 WINDOW_RESIZE 800 450
```

A line that is wrong gives an error with its number, and you get an empty list.
The file does not mark its end. If it was cut at the end of a line or inside its
last number, it loads without an error. The events after the cut are missing, and
the last number can be wrong.

For files from versions between `v0.2.1` and Release 3, record the input again. Their first
line is the same, so the library cannot tell them apart. Even a file that loads can play
another key or another value of a trigger.

## Differences from raylib

- The list is `list.events`, a Jai array that grows as needed. raylib stops at
  16384 events.
- An event has names for its fields. raylib numbers four of them.
- raylib's `.rae` files cannot be loaded.
- Typed characters, repeated keys, lost focus and the close button are recorded
  too. A held key is one event. raylib writes one in every frame.
- Gestures are not recorded. They come out of the fingers and the mouse again.

See the [checks](../../verification/scenarios/recording.md) for the expected
results.
