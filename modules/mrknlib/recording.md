# Record and play back input

Record what a player does, save it as text and play it back later. During playback
`key_state`, `pointer_position`, `current_gesture` and the other input queries give the
recorded answers again. Use it to repeat a bug or to check a game without a player.
[Declarations](recording.jai) · [Keyboard and mouse](input.md) · [Gamepads](gamepads.md) ·
[Touch and gestures](gestures.md)

```jai
#import "Basic";
m :: #import "mrknlib";

PATH :: "session.txt";

Replay :: struct {
    events: [] m.Input_Event;
    next: s64;
    frame: s64;
}

play_frame :: (replay: *Replay) -> string {
    while replay.next < replay.events.count && replay.events[replay.next].frame <= replay.frame {
        ok, error := m.play_input_event(replay.events[replay.next]);
        if !ok return error;
        replay.next += 1;
    }
    replay.frame += 1;
    return "";
}

run :: (replaying: bool) -> string {
    ok, error := m.open_window("Recording", 640, 360);
    if !ok return error;
    defer m.close_window();

    replay: Replay;
    defer array_free(replay.events);
    if replaying replay.events, error = m.load_input_events(PATH);
    else ok, error = m.start_recording_input();
    if error return error;

    m.set_target_fps(60);
    x: float32 = 16;
    while !m.window_should_close() {
        reset_temporary_storage();
        _, diagnostic := m.draw_frame(m.DARKBLUE, #code {
            play_error := play_frame(*replay);
            if play_error return play_error;

            if m.key_state(.RIGHT).held x += 4;
            if m.key_state(.LEFT).held x -= 4;
            drawn, draw_error := m.draw_rectangle(x, 100, 32, 32, m.GOLD);
            if !drawn return draw_error;
        });
        if diagnostic return diagnostic;
    }
    if replaying return "";

    events := m.stop_recording_input();
    defer array_free(events);
    ok, error = m.save_input_events(PATH, events);
    return error;
}

main :: () {
    arguments := get_command_line_arguments();
    defer array_free(arguments);
    error := run(replaying = arguments.count > 1 && arguments[1] == "replay");
    if error print("%\n", error);
}
```

Run it once and move the square. Run it again with `replay` and the square repeats its way.

A [host that owns the SDL queue](events.md) plays the events after `end_poll()`. Its
drawing stays the same, because every draw before the next poll reads the same input.

```jai
update :: (replay: *Replay) -> string {
    sdl_events.begin_poll();
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) sdl_events.forward_event(*event);
    sdl_events.end_poll();
    return play_frame(replay);
}
```

Import `Extensions/SDL3` as `SDL` and `mrknlib/sdl_events` as `sdl_events` for
the host form.

## Record

`start_recording_input(first_frame = 0) -> bool, string` needs an open window.
`stop_recording_input() -> [] Input_Event` ends the recording and hands you the events.

- Every poll is one frame, also a poll whose `draw_frame` skips the drawing. The first poll
  after the start has the number `first_frame`.
- Keys, buttons, sticks, fingers and gamepads that are active at the start are written first,
  with the number of the first frame. Playing them shows them as pressed in that frame.
- The library holds the list while it records. The list grows as needed with the allocator
  that was current at the start. The allocator of a later poll does not matter.
- You own the returned list. Release it with `array_free(events)` under the allocator of the
  start. Without a recording the list is empty.
- `close_window()` ends a recording and keeps its events until `stop_recording_input()`, so
  the last close request is there. Take them before you start another recording.
- A second start during a recording is refused. So is a start during an open host poll.

Dropped files are not recorded. raylib leaves them out too, and their paths would need
memory of their own. Calls such as `set_pointer_position` and `set_text_input` are not input
either. The game makes them again during the playback.

## Play

`play_input_event(event) -> bool, string` changes the input of the latest poll. Poll first,
then play the events with the number of this frame, in order.

- Playback adds to live input. Events of a real keyboard or mouse still count. Nobody should
  touch them during an exact replay.
- Begin in the state in which the recording began. A key that is already down cannot be
  pressed. A window of the same size gives the same gestures.
- Keys and buttons that were down at the end of the recording stay down. Play
  `.{kind = .FOCUS_LOST}` to let go of every key, button and finger.
- Input repeats exactly. Time does not. Move by a fixed step per frame, not by
  `frame_time()`, if the game must reach the same state.
- `draw_frame` looks for a close request before it runs its block. A close request that you
  play inside the block ends the loop at the next `window_should_close()`.
- A played character arrives without `set_text_input(true)`. A played press of the
  [exit key](input.md#keys) closes the window only if the exit key is set.

These events are refused and change nothing: any event without an open window, during a
recording or during an open host poll, an unknown kind, a key, button, axis, slot or finger
that does not exist, a number that is not finite or outside its range, and a gamepad button
or axis for an empty slot. A move, lift or cancel for a finger that is not down succeeds and
changes nothing, as in live input after a focus loss.

### Gestures

Gestures come out again from the played fingers and mouse events. Their thresholds use the
recorded times, so a double tap, drag or swipe is the same however fast the frames run.

- The first pointer, mouse button or finger event of a playback is lined up with the time of
  the latest poll. Later ones keep their recorded distance from it.
- A lower frame number, or a time that goes back by more than a second, starts a new
  playback. It is lined up again. A tap from another playback or a live tap never makes a
  double tap with a played one. A recording whose pointer events all lie in one frame and
  less than a second apart cannot be told from its repeat. Its repeated tap can be a double
  tap.
- `hold_seconds` counts from the poll in which the hold was played, on the clock of the
  playback.
- The recording does not know a tap that ended before it began. The next tap is a first tap
  on playback.

A played finger keeps its recorded `id` in a window that has not given out that id yet.
Otherwise it gets the next free one, as a [live finger](gestures.md#contacts) does.

### Gamepads

A played connection fills its slot without a device. The slot stays connected until a played
disconnection or `close_window()`, and a real pad that is plugged in takes another slot.

| Call | Slot with only a played gamepad | Slot that also holds a real pad |
| --- | --- | --- |
| `gamepad_connected` | `true` | `true`, also after a played disconnection |
| `gamepad_name` | `Played gamepad` | Name of the real pad |
| `gamepad_axis_count` | 6 | Axes of the real pad |
| `vibrate_gamepad` | Refused, but stopping succeeds | Vibrates the real pad |

A connection or disconnection puts the buttons and axes of its slot at rest. If you recorded
with a pad in slot 0, you can replay with the pad plugged in or without it.

## Events

`Input_Event` is a plain value. You can store, change and write events yourself.

| Field | Meaning |
| --- | --- |
| `kind` | What happened, an `Input_Event_Kind` |
| `frame` | Number of the poll |
| `seconds` | Time since the recording began. Negative for something that began earlier. The limit is 1000000000 in both directions. |
| `source` | Gamepad slot from 0 to 7, or finger id from 1 to 2147483647 |
| `code` | `Key`, `Mouse_Button`, `Gamepad_Button`, `Gamepad_Axis` or Unicode code point, as in `code = xx m.Key.SPACE` |
| `x`, `y` | Position in raw window units, wheel steps, or axis position in `x` |
| `motion_x`, `motion_y` | Relative motion of the pointer |
| `skips_gestures` | The event moves the pointer or lands the finger without starting a gesture. A finger that lands this way also ends the current gesture. The recorder sets it for mouse events that SDL makes from a touch, and for fingers that were down without a gesture when the recording began. |

| `kind` | Fields |
| --- | --- |
| `.KEY_DOWN`, `.KEY_UP`, `.KEY_REPEATED` | `code` |
| `.CHARACTER` | `code` |
| `.MOUSE_BUTTON_DOWN`, `.MOUSE_BUTTON_UP` | `code`, `x`, `y`, `skips_gestures` |
| `.POINTER_MOVED` | `x`, `y`, `motion_x`, `motion_y`, `skips_gestures` |
| `.WHEEL_MOVED` | `x`, `y` |
| `.GAMEPAD_CONNECTED`, `.GAMEPAD_DISCONNECTED` | `source` |
| `.GAMEPAD_BUTTON_DOWN`, `.GAMEPAD_BUTTON_UP` | `source`, `code` |
| `.GAMEPAD_AXIS_MOVED` | `source`, `code`, `x` |
| `.TOUCH_LANDED` | `source`, `x`, `y`, `skips_gestures` |
| `.TOUCH_MOVED`, `.TOUCH_LIFTED` | `source`, `x`, `y` |
| `.TOUCH_CANCELED` | `source` |
| `.POINTER_ENTERED`, `.POINTER_LEFT`, `.FOCUS_LOST`, `.CLOSE_REQUESTED` | None |

- Positions are recorded before the [pointer transform](input.md#mouse). The transform of the
  playing game applies to them.
- A trigger and its button are two events. An axis event alone never presses
  `.LEFT_TRIGGER_2`.
- An exit key press is only a key press. It has no close request of its own.
- Give events you write yourself increasing `seconds` if they should make gestures.

## Files

`save_input_events(path, events) -> bool, string` writes the events and
`load_input_events(path) -> [] Input_Event, string` reads them back. Neither needs a window.
Release the loaded list with `array_free(events)`. Paths, callbacks and errors follow
[`write_text` and `read_text`](files.md).

```text
mrknlib input events 1
0 0.25 KEY_DOWN SPACE
1 0.5 POINTER_MOVED 10.5 20 3 -2
1 0.5 MOUSE_BUTTON_DOWN LEFT 10.5 20
2 0.75 CHARACTER U+00e9
2 0.75 GAMEPAD_AXIS_MOVED 0 LEFT_X -0.5
```

- The first line names the format and its version. Another version is refused.
- Each line holds the frame, the seconds, the kind and the fields of that kind in the order of
  the table. `NO_GESTURE` at the end stands for `skips_gestures`.
- Names are the names in Jai. A key without a name is its number.
- Every number comes back with the same bits. A number with a fraction can have up to 100
  characters. Fields that the kind does not use are not saved.
- Windows and Unix line endings, blank lines and a missing last line ending are fine.
- A bad line gives an error with its line number and no events. An event that
  `play_input_event` would refuse for its numbers is not saved, and the file stays as it was.

raylib's `.rae` files are not read. They hold GLFW key numbers and actions of raylib itself.

## raylib names

| raylib | mrknlib |
| --- | --- |
| `LoadAutomationEventList(fileName)` | `events, error := load_input_events(path)` |
| `LoadAutomationEventList(NULL)` | Nothing to call. A recording makes its own list. |
| `UnloadAutomationEventList` | `array_free(events)` |
| `ExportAutomationEventList` | `save_input_events(path, events)` |
| `SetAutomationEventList` | No destination argument. Recording starts a new list and `stop_recording_input()` returns it. |
| `SetAutomationEventBaseFrame` | `start_recording_input(first_frame)` |
| `StartAutomationEventRecording` | `start_recording_input()` |
| `StopAutomationEventRecording` | `stop_recording_input()` |
| `PlayAutomationEvent` | `play_input_event(event)` |

`AutomationEvent` is `Input_Event` and `AutomationEventList` is `[] Input_Event`.

## Differences from raylib

- raylib can also play a window maximize, minimize or resize, a screenshot and a new frame
  rate. It never records them. Here there are no such events. Call
  [`set_target_fps`](timing.md) for the frame rate.
- Events are recorded in the order they arrive. raylib compares the state at two frames, so it
  misses a tap within one frame and writes a held key in every frame.
- Characters, key repeats, the pointer entering and leaving, focus loss, gamepad connections
  and the close request are recorded. raylib leaves them out.
- Positions and axes keep their fractions. raylib rounds them to integers.
- A gesture is recognized again. raylib records its kind and loses its vectors.
- There is no limit on the number of events. raylib stops at 16384.
- A refused event returns an error. raylib does nothing during a recording and does not check
  the numbers.

See the [checks](../../verification/scenarios/recording.md) for the expected results.
