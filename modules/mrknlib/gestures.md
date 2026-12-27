# Touch and gestures

A gesture is a tap, a swipe or a similar movement. It can come from fingers on a
touch screen or from the mouse, so you can try all gestures for one finger
without a touch screen.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "Swipe to turn the page");
    defer close_window();
    set_target_fps(60);

    page := 1;
    while !window_should_close() {
        if is_gesture_detected(.SWIPE_LEFT) page += 1;
        if is_gesture_detected(.SWIPE_RIGHT) && page > 1 page -= 1;

        begin_drawing();
        clear_background(RAYWHITE);
        draw_text(tprint("Page %", page), 330, 200, 40, DARKBLUE);
        for 0..get_touch_point_count() - 1 draw_circle(get_touch_position(it), 40, ORANGE);
        end_drawing();
        reset_temporary_storage();
    }
}
```

## Gestures

| Call | What it returns |
| --- | --- |
| `is_gesture_detected(gesture)` | Whether this gesture happens now. |
| `get_gesture_detected()` | The gesture that happens now, or `.NONE`. |
| `get_gesture_hold_duration()` | How many seconds a `.HOLD` lasts so far. |
| `get_gesture_drag_vector()`, `get_gesture_drag_angle()` | How far and in which direction one finger moved since it landed. |
| `get_gesture_pinch_vector()`, `get_gesture_pinch_angle()` | How far and in which direction the second finger is from the first. |
| `set_gestures_enabled(flags)` | Nothing. It chooses the gestures that are reported. |

| `Gesture` | When |
| --- | --- |
| `.TAP` | A finger lands. |
| `.DOUBLETAP` | A finger lands again at the same place within 0.3 seconds. |
| `.HOLD` | The finger stays down. |
| `.DRAG` | The finger moves after more than 0.3 seconds, until it lifts. |
| `.SWIPE_RIGHT`, `.SWIPE_LEFT`, `.SWIPE_UP`, `.SWIPE_DOWN` | The finger moved fast and lifts. |
| `.PINCH_IN`, `.PINCH_OUT` | Two fingers move closer together, or apart. |

- Taps and swipes last for one pass of your loop.
- There is only one gesture at a time.
- The vectors count in parts of the window. `0.5` in `x` is half of its width. `y`
  points down.
- Angles are in degrees, from 0 to 360. 0 is right and 90 is up on the screen.
- The left mouse button acts as a finger while no real one is down.
- A third finger ends the gesture.

To get only some gestures, put them together with `|`. `ALL_GESTURES` brings all
of them back.

```jai
set_gestures_enabled(.SWIPE_LEFT | .SWIPE_RIGHT);
```

You can choose before `init_window`. The choice stays when you close the window and
open it again. It hides the name of a gesture, but not its vectors and its time.

## Fingers

| Call | What it returns |
| --- | --- |
| `get_touch_point_count()` | How many fingers are on the screen. |
| `get_touch_position(index)` | Where a finger is, in window units. |
| `get_touch_x()`, `get_touch_y()` | Where the first finger is, as whole numbers. |
| `get_touch_point_id(index)` | A number that stays the same until this finger lifts. |

- The index starts at 0 and goes by the order in which the fingers landed. When
  one lifts, the ones after it move up. Use the id to follow a finger.
- An index without a finger gives the position -1, -1 and the id -1.
- Without a finger, `get_touch_position(0)`, `get_touch_x` and `get_touch_y` give
  the mouse position. The same code then works with both.
- A finger also moves the mouse and presses its left button. Read either the
  fingers or the mouse, or you see a touch twice.
- When the player switches to another window, all fingers and gestures end.

## Differences from raylib

- There is no limit on the number of fingers. raylib reports 8.
- A tap or swipe that begins and ends between two frames is reported. raylib
  misses it.
- raylib stretches angles with the shape of the window, so a movement of 45
  degrees gives another number there.
- The angle of a drag is there while you drag. raylib sets it at the end of a
  swipe. The angle of a pinch is there as soon as the second finger lands. raylib
  waits until a finger moves.
- Times are those of the fingers and not of the frames, so a slow frame does not
  turn a tap into a drag.
- The time of a hold starts when the finger lands and changes once per frame.
  raylib starts it one frame later, and with two fingers it starts again at every
  small movement.
- Only two taps make a double tap. In raylib the first can also be a swipe or a
  drag.
- A third finger ends the gesture. In raylib the old one stays.
- The finger that is left after a pinch makes no gesture until it lands again, so
  that lifting it is not a swipe.
- Only the left mouse button makes gestures. In raylib every button does.
- When a gesture is over, its vector and angle are 0. A second finger ends the
  drag of the first. raylib keeps the old numbers.
- Switching to another window ends all fingers and gestures.
- `set_mouse_offset` and `set_mouse_scale` do not change fingers and gestures.

See the [checks](../../verification/scenarios/gestures.md) for the expected
results.
