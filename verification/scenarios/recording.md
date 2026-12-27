# Verify input recording and playback

Three programs check the calls in the [recording guide](../../modules/mrknlib/recording.md).

- The [file fixture](../fixtures/recording_files.jai) saves and loads events in a new folder
  below `TEMP` and removes it. It needs no window and runs on both backends.
- The [playback fixture](../fixtures/recording.jai) records queued SDL events and plays them
  back. It uses SDL's `dummy` video driver, which shows no window, and SDL virtual joysticks.
  It stops if SDL lists any other controller, and never opens, reads or vibrates a real one.
- The [window fixture](../fixtures/replay_window.jai) opens real windows on both backends. It
  plays a recording across a new window size and a lost focus, and the events that change the
  window.

## Run the programs

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run this from the project
root in PowerShell. Vulkan cannot open a dummy window, so build the playback fixture for
Vulkan without running the result.

```powershell
$settings = @{ SDL_VIDEO_DRIVER = 'dummy' }
foreach ($reader in 'JOYSTICK_HIDAPI', 'JOYSTICK_RAWINPUT', 'JOYSTICK_WGI',
    'JOYSTICK_GAMEINPUT', 'JOYSTICK_DIRECTINPUT', 'XINPUT_ENABLED') { $settings["SDL_$reader"] = '0' }
$previous = @{}
foreach ($name in $settings.Keys) {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name)
    Set-Item "env:$name" $settings[$name]
}
try {
    foreach ($backend in 'vulkan', 'd3d12') {
        foreach ($name in 'recording_files', 'recording') {
            jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name-$backend.exe" - "mrkn_backend=$backend"
            if ($LASTEXITCODE) { throw "$name build failed for $backend" }
            if ($name -eq 'recording' -and $backend -eq 'vulkan') { continue }
            & "./build/$name-$backend.exe"
            if ($LASTEXITCODE) { throw "$name check failed for $backend" }
        }
    }
} finally {
    foreach ($name in $settings.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
}
```

Then run the window fixture on a desktop that nobody uses. It puts one window below the real
pointer and does not move the pointer. Turn on the validation layers of both backends as in the
[text scenario](text.md). Expect no message from them.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/replay_window.jai -import_dir modules -exe "build/replay_window-$backend.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "replay_window build failed for $backend" }
    & "./build/replay_window-$backend.exe"
    if ($LASTEXITCODE) { throw "replay_window check failed for $backend" }
}
```

Expect these lines, the first and the last one twice, and exit code `0`. The playback fixture
takes about 12 seconds because it waits between frames.

```text
PASS recording files, 26 kinds and 50 bad lines
PASS recording and playback, 16 and 36 frames
PASS replay in a window
```

A mismatch prints `FAIL` and the observed value, then exits with code `1`. The playback
fixture runs its whole list twice, first with `poll_input_events` and then from a host loop.

## Playback of every kind of event

The fixture queues the events of one row, polls and compares with the values below. After
closing and reopening the window it polls once per row, plays the events of that frame and
compares with the same values. It then compares every query with what it returned during the
recording: 512 keys, the key queue, the last gamepad button, seven mouse buttons, pointer, wheel, close request, eight
gamepad slots, contacts and the gesture. It does all of this again after a save and a load.
Text input is off during the playback.

| Frame | Queued events | Expected |
| --- | --- | --- |
| 40 | None | Nothing, pointer at (0, 0) and outside |
| 41 | A down, `é😀`, pointer enters, motions (3, -2) and (4.5, 5) ending at (17.125, 23) | A held, E9 and 1F600, delta (7.5, 3) |
| 42 | A up, A down, A up, B down, two repeats of B, A down, A up, a key without a name | Queue A, B, A. A has 2 presses and is up. B repeats. |
| 43 | Wheel (2, 1) and flipped (0.5, -0.25), side button click, right down at (31.5, 41.25), button 9 at (32.5, 41.25) | Wheel (1.5, 1.25), side button pressed and released, right held, pointer (32.5, 41.25) |
| 44 | A pad with its stick pushed down | Slot 0, left y 1, no press |
| 45 | A button, left trigger to its end, left x to raw 1 | `.RIGHT_FACE_DOWN` and `.LEFT_TRIGGER_2` pressed, the trigger last. Left x 0.0000305185. |
| 46 | Second pad | Slot 1 |
| 47 | Pad 2 B, Space, pad 1 A up and down, Enter, pad 1 trigger let go, pad 2 stick right | Keys Space, Enter. Last button A in slot 0. Left trigger -1. |
| 48 | First pad unplugged | Slot 0 empty, its held button released |
| 49 | Fingers land at (100, 60) and (200, 120) | Ids 1 and 2, hold |
| 50 | The second moves to (240.5, 120.25), the first lifts | Id 2 |
| 51 | The second is canceled, one lands at (10, 20) | Id 3, tap |
| 52 | Focus lost, repeat of B, A down, old finger moves | Everything held is released. A is held. No repeat, no contact. |
| 53 | Pointer leaves, motion and left press made from a touch | Left held, pointer (60, 70), no gesture |
| 54, 55 | Close request, then nothing | `window_should_close()` is `true` in both |

The list of recorded events must hold the nine key events of frame 42 in that order, no event for
frame 40, and a time of 2 s for the first finger. The two events of the left trigger must be
at 1 and -1.

## Gestures

Finger and mouse events carry times that the fixture chooses. The session holds each gesture
with the vectors from the [gesture scenario](gestures.md). The first playback runs without a
pause. The second one, in library mode, waits 310 ms before every poll. That is longer than
the limits for a double tap and a drag, and would stop the swipes of 0.05 in 0.1 s if the
clock counted.

| Events in recorded time | Expected in all runs |
| --- | --- |
| Second landing after 0.299 s, after 0.301 s | Double tap, tap |
| Movement 0.299 s and 0.301 s after landing | Hold, drag |
| 0.05 of the window in 0.1 s to each side | Swipe right, left, up, down |
| 0.05 of the width in 0.26 s | None |
| Two fingers apart, together and back | Pinch out, pinch in, hold |
| Land and move 0.35 s later in one frame | Drag |
| Mouse press, movement after 0.301 s, quick release far away | Tap, drag, swipe up |

| Case | Expected |
| --- | --- |
| Pointer event at 4990 s and landing at 5000 s played in one frame, polled 30 ms later | `hold_seconds` matches SDL's clock around the polls within 0.0001 s |
| Press at 10 s, movement recorded at 9.995 s and 10.2995 s, then 10.301 s | Hold, hold, drag. A key event without a time in between changes nothing. |
| The same tap played three times | Tap each time |
| A second recording that goes on with the frame numbers | Tap |
| A live tap at the same place after a playback | Tap |

## Start and stop

| Case | Expected |
| --- | --- |
| Space, W, right mouse button, two pad buttons, stick, trigger and a finger held at the start. Space and one pad button let go in the first frame. | First replayed frame: each pressed once, those two also released. Second frame: every query as recorded. |
| A trigger pulled and let go of by a focus loss, both before the start | Axis 1 and button up |
| Recording stopped while they are held | They stay held after the playback until a played focus loss |
| A gesture begun before the start: a finger that rests, has moved, drags, or drags and returns, a finger down for 5 s, a pinch, one finger left from a pinch, three fingers, a mouse press, a mouse movement, a mouse press 2.6 s before the start whose release waited for 2 s, a mouse press ended by a finger | The next event gives the same gesture and vectors as live |
| Press and release on frames 5 and 6, stop, second press | After a save and a load both transitions on their frames, and nothing in frame 7 |
| Two recordings into two lists, from frame 7 and from frame -3 | Each list holds its own events. The first stays intact. |
| A second start with the same list | The new events follow the old ones, and the frame numbers go on |
| `unload_automation_event_list` while it is being filled | The recording ends, and later input adds nothing |
| Another empty list unloaded during a recording, once declared and once made with `load_automation_event_list("")` | The recording goes on and gets the key events |
| The chosen list unloaded and emptied, once without events and once after a recording | A start is refused, and later input adds nothing |
| Start without a list, during a recording, without a window, in an open host poll | Refused. A running recording goes on. |
| Stop without a recording | Nothing happens |
| `close_window` after a close request | Later input is not added. The close request is the last event. |
| Exit key pressed | Playback closes only with the exit key set |
| A dropped file, a key for another window | Not recorded |

## A new window size and a lost focus

The window fixture records four frames in a window of 400x240 and adds one `.WINDOW_RESIZE`
for frame 1. After a save and a load it plays them in a new window of 400x240. The recording
and the playback must both give these values. A second playback loses the real focus before
every frame and must give them too.

A small game runs along. Its player starts at 200, goes to the middle of the window when
`is_window_resized()` says so, and then moves by 4 while W is held.

| Frame | What happens | Expected | Resized | Player |
| --- | --- | --- | --- | --- |
| 0 | W down, a finger lands at (100, 120) | W pressed, 400x240 | No | 204 |
| 1 | The window becomes 800x480, the finger moves to (180, 120) after 0.35 s | 800x480, W held, a drag of 0.1 of the new width | Yes | 404 |
| 2 | Focus lost | W released, no finger, no gesture | No | 404 |
| 3 | W down, left press at (700, 400) | Both pressed, pointer at (700, 400) | No | 408 |

| Case | Expected |
| --- | --- |
| Played W, right button, gamepad button and finger, a real A, then the real focus is lost | A is let go of, the played input stays held until a played focus loss |
| The same played input, a recording is started, then the real focus is lost | All of it is let go of, and the recording holds the focus loss |
| Real pointer at (150, 100) of the window, played pointer at (37, 41), played size 600x300 | The pointer stays at (37, 41) |
| Played size 640x360, the same again, maximize, minimize | Right after each event the window has that size, is maximized, is minimized. It is resized after the first and the third event, and no longer in the next frame. |
| Restored by hand after that | Resized once more |
| Played size 520x300 for a minimized window | The window comes back with that size and is resized |
| Window without `.WINDOW_RESIZABLE` | Maximize gives an error, size 500x300 works |
| Played frame rate 10, then 0 | The shortest of ten frames takes 0.095 to 0.15 s, then less than 0.05 s. If a frame without a limit takes more than 0.025 s, the fixture chooses a lower rate that makes a frame at least four times as long. |
| Vulkan: a screenshot before the first frame, after a red frame and after a blue one | An error, `screenshot000.png` in red, `screenshot001.png` in blue |
| Direct3D 12: a screenshot | An error that names Vulkan, and no file |

## Refused events

The fixture first plays held input. It then plays 41 bad events: unknown types, keys 0 and
512, a code point above U+10FFFF, mouse button 7, slot 8, gamepad buttons 0 and 18,
axis 6, a stick at 1.5, a trigger at -1.5, fingers 0 and 2147483648, a button and an axis for
an empty slot, a window size with 0, a negative number, half a pixel or 65536, a time beyond
the limit, and NaN or infinity in every number. Each must return an error, and every query,
also for the size of the window, must answer as before. The same holds during a recording, in an open host poll and
without a window.

A move, lift or cancel for a finger that is not down must succeed and change nothing. Such an
event with frame 0 and time 0, played between two taps at 10 s and 10.1 s, must leave the
second one a double tap.

## Played fingers

| Case | Expected |
| --- | --- |
| Mouse press, then a finger with `skips_gestures` that moves after 0.4 s | No gesture. The contact follows the finger. |
| Recording started after that landing, then played | The finger at its own place and no gesture |
| One finger down, then a second with `skips_gestures` that moves | No gesture and both contacts |
| Fingers 1 and 2147483647 played, then two live fingers | Four different ids from 1 to 2147483647. Their recording saves, loads and plays. |
| The same finger lands twice | One contact with a new id |

## Played gamepads

| Case | Expected |
| --- | --- |
| Played connection in slot 0 | Connected, `Played gamepad`, 6 axes, vibration refused, stopping accepted |
| Played trigger axis at 1 | No button press |
| Played trigger axis at -1, -0.5, 0 and 1 | `get_gamepad_axis_movement` returns the same number |
| A virtual pad plugged in | Slot 1 |
| Played connection over that pad | Its name, axis count and motors stay. Its held input goes to rest. |
| Played disconnection over that pad | Still connected, played button released |
| Pad unplugged under a played connection | Slot stays connected. A recording says so too. |
| Window reopened | Slot empty |

## Files

The exact text of 31 events, one line each, stands in the fixture. Saving must give that text
and loading must give back the events.

| Input | Expected |
| --- | --- |
| Negative zero, the smallest and largest subnormal, the smallest normal and the largest `float32`, 0.1, 1/3, 16777217, the value below 1 | The same 32 bits |
| Negative zero, the smallest subnormal, 0.1, 1/3, both time limits as `float64` | The same 64 bits |
| Frames -1, the largest and the smallest `s64` | The same frame |
| Every key, mouse button, gamepad button and axis | The same code |
| Windows line endings, blank lines, extra spaces, no last line ending | The same events |
| No events | The title line alone, and an empty list |
| Each of 50 bad lines, as line 2 and as line 4 after a blank line | No events, and an error that names the line |
| A number of 100 characters, of 101 and of a million | Read, and the other two refused at once |
| Empty file, raylib title, wrong case | An error for line 1 that shows the title |
| Versions 2, 0, 10, 1.0 and none | An error for line 1 |
| Load of a missing file. Save to a missing directory or through a callback that declines. | An error |
| Save of a bad event | An error with its index, and the old file stays |
| The text of the events cut at every length | The events of all complete lines. An incomplete last line gives an error with its number and the file name, or one more event of the same type and frame. |
| Each bit of that text flipped | An error with the file name and no events, or events that can be saved again. The fixture prints how many bits were refused. |

## Memory

A recording started under a counting allocator and polled 100 times under temporary storage
must hold one block of the counting allocator, keep its 200 events after a temporary reset
and leave no block after `array_free`. Loading must leave one block, and none after a bad
line, a cut or a flipped bit. The playback fixture also compares the live allocations at the end of each mode with
those at its start.

## Limits

These checks use queued events, SDL's dummy driver and virtual joysticks. The window fixture
opens real windows, but its keys, fingers and lost focus are queued as well. No check observes a
real keyboard, mouse, touch screen or controller. The `draw_frame` example of the guide is
built, not run.
