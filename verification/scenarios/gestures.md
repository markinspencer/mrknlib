# Verify touch and gestures without a touch screen

The [fixture](../fixtures/gestures.jai) queues SDL finger and mouse events with timestamps it
chooses. The recognizer measures time with those timestamps, so the speed of the machine
does not change a result. It uses SDL's `dummy` video driver, which shows no window.

## Run the program

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run this from the project
root in PowerShell. It turns off every SDL reader for real controllers, because opening a
window starts gamepad support. Vulkan cannot open a dummy window, so build for Vulkan
without running the result.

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
    jaic verification/fixtures/gestures.jai -import_dir modules -exe build/gestures-vulkan.exe - mrkn_backend=vulkan
    if ($LASTEXITCODE) { throw 'Gesture build failed for Vulkan' }
    jaic verification/fixtures/gestures.jai -import_dir modules -exe build/gestures.exe - mrkn_backend=d3d12
    if ($LASTEXITCODE) { throw 'Gesture build failed for Direct3D 12' }
    .\build\gestures.exe
    if ($LASTEXITCODE) { throw 'Gesture check failed' }
} finally {
    foreach ($name in $settings.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
}
```

Expect `PASS touch and gestures` and exit code `0`. A mismatch prints `FAIL`, the mode and
the observed value, then exits with code `1`. The program runs its whole list twice, first
with `poll_input_events` and then from a host loop.

All positions below are window units in a 400 by 240 window.

## Contacts

A mouse offset and scale are set throughout. They must not change a contact. An index
without a contact must give the position (-1, -1) and the id -1.

| Events | Expected contacts |
| --- | --- |
| Finger 5 lands at (100, 60) | First |
| Fingers 9 and 12 land | First, second, third with three ids |
| Finger 9 moves | Same order and ids, new position |
| Finger 5 lifts | Second, third |
| Finger 5 lands again | Second, third, fourth with a new id |
| Finger 12 is canceled | Second, fourth |
| No events | Second, fourth |
| Finger 9 lands on another screen | A fifth id beside the second |
| Finger 5 lands again without lifting | A new id at the new place instead of the fourth |
| A finger that never landed moves and lifts | No change |
| A finger in another window, a finger SDL made from the mouse, a pen | None, and no gesture |
| Ten fingers | Ten |
| Focus lost, then old fingers move and lift | None, and no gesture |

## Taps, holds and drags

| Events | Expected |
| --- | --- |
| Land, poll, poll, lift | Tap, hold, hold, none |
| Land and lift in one poll | Tap, then none |
| Second landing at the same place 0.299 s or 0.301 s after the first | Double tap, tap |
| Second landing 11 or 13 to the right, 0.0275 or 0.0325 of the width | Double tap, tap |
| Second landing 7 or 8 down, 0.029 or 0.033 of the height | Double tap, tap |
| Four quick taps | Tap, double tap, tap, double tap |
| Move at 0.3 s, then at 0.301 s | Hold, drag |
| Lift far away after a drag | None, no swipe |
| Land and move 0.35 s later in one poll, then lift at 0.4 s | Drag, then none |
| Land, move at 0.35 s and lift at 0.4 s in one poll | None, no swipe |
| A double tap and a move 0.301 s after it in one poll | Drag |
| Land and move 0.3 s later in one poll | Tap |
| A tap soon after a swipe, a drag, a pinch or a canceled finger | Tap |

The hold time must match SDL's clock around the poll within 0.0001 s. A press with a
timestamp in the future must read 0. The time must count from the second landing with two
fingers, keep counting through a movement of 1 unit, and start again when a pinch returns.

In a window widened to 800 by 240, a finger at a quarter of the width must read x 200. A
drag of 0.1 right and 0.1 up must read atan2(24, 80), which is 16.69924 degrees.

## Vectors and angles

The vector is the movement divided by 400 and 240. The angle comes from the movement in
window units. It is in degrees and counts counterclockwise.

| From (100, 120) to | Vector | Angle |
| --- | --- | --- |
| (140, 96) | (0.1, -0.1) | atan(24 / 40) = 30.96376 |
| (140, 80) | (0.1, -0.1666667) | 45 |
| (60, 160) | (-0.1, 0.1666667) | 225 |

| First and second finger | Pinch vector | Angle |
| --- | --- | --- |
| (100, 120), (240, 120) | (0.35, 0) | 0 |
| (100, 120), (100, 60) | (0, -0.25) | 90 |
| (140, 100), (100, 60) | (-0.1, -0.1666667) | 135 |

## Swipes

Each finger lands at (200, 120), stays for two polls and lifts elsewhere.

| Angle in degrees | Expected |
| --- | --- |
| 0, 29.5, 330.5 | Right |
| 30.5, 90, 149.5 | Up |
| 150.5, 180, 209.5 | Left |
| 210.5, 270, 329.5 | Down |

20 units are 0.05 of the width. In 0.24 s that is 0.208 per second and a swipe. In 0.26 s it
is 0.192 and not a swipe. Every swipe must end at the next poll. A swipe within one poll
must be reported.

## Pinches

Fingers land at (100, 120) and (200, 120).

| Second finger moves to | Expected |
| --- | --- |
| (201, 121), 0.0049 away | Hold |
| (203, 120), 0.0075 away | Out |
| (240, 120) | Out |
| (197, 120) | In |
| Both fingers back at the start | Hold |
| One finger lifts, the other moves, then lifts | None |

A third finger must end the gesture until another finger lands.

## Mouse and settings

- The left button must tap, hold, drag and swipe without making a contact. The right
  button must make nothing. Without a finger, `get_touch_x` and `get_touch_y` must give
  the mouse position.
- Mouse events that SDL makes from touch must change no gesture.
- A finger that lands must take over from a held mouse button. Clicks under a finger must
  do nothing. A pen must make one tap through its mouse events.
- `set_gestures_enabled(.TAP | .SWIPE_LEFT)` must hide a hold and a right swipe, but keep
  their drag vectors. `.NONE` must hide every gesture and keep the contacts and the time of
  a hold.
- A choice made before the window opens must count in it. `.TAP` must report a tap and hide
  the hold after it. The choice must also outlive closing and reopening the window.

The program polls with temporary storage as the caller's allocator, resets it, overwrites
it and then reads the contacts. It counts live allocations before opening and after
closing. They must match.

## Comparison with raylib

The same traces ran through mrknlib and through raylib's
[rgestures.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rgestures.h)
at commit `02566453880e06bec97f5b8160fa6fe1e98397ca`, built with MSVC and a clock set from the
trace. Each poll compared the gesture, the vector and the angle. This was a separate run.
The comparison programs are not in the repository.

| Traces | Reference | Same polls |
| --- | --- | --- |
| 20 written by hand, 400 by 240 | Original | 93 of 107 |
| 2,400 random, 397 by 397 | Original | 37,076 of 45,467 |
| 2,400 random, 397 by 397 | Copy with five corrections | 45,435 of 45,467 |

- In the first row, 6 polls differ because mrknlib measures angles in window units. The
  other 8 are the corrected faults in the
  [guide](../../modules/mrknlib/gestures.md#differences-from-raylib).
- The five corrections report a tap or swipe within one poll, end the gesture at a third
  finger, ignore the last finger of a pinch, start a new tap count after a swipe, drag or
  pinch, and accept a double tap whose first tap has not left raylib's state yet.
- In the last row, 31 polls have two fingers at one point, where raylib keeps an old drag
  vector. One poll is a rounding tie between pinching in and out at equal distance.
- A square window hides the angle difference. Its width of 397 keeps movements off the exact
  0.005 border, where rounding decides.
- Hold times were not compared, because raylib starts them at another moment.

## Check by hand on a desktop

The queued events replace the touch screen and Windows. Record each result with the
device and the revision.

1. Put down three fingers one at a time and lift the first. Expect the other two contacts
   to keep their ids and to stay under the fingers.
2. Repeat step 1 in a window on a display scaled to 150 percent.
3. Tap, double tap, hold, drag and swipe in all four directions with one finger. Expect
   each gesture once, although SDL also makes mouse events from the finger.
4. Pinch in and out with two fingers. Rotate them and watch the angle grow counterclockwise.
5. Repeat step 3 with the left mouse button. Expect no contacts.
6. Hold a finger and switch to another window with Alt and Tab. Expect no contact and no
   gesture.
7. Tap with a pen. Expect a gesture and no contact.
