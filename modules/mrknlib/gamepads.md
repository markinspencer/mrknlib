# Gamepads

Up to eight gamepads have the numbers 0 to 7. The first one that is plugged in
is 0.

```jai
#import "Basic";
#import "Math";
#import "mrknlib";

main :: () {
    init_window(800, 450, "Move with the left stick");
    defer close_window();
    set_target_fps(60);

    GAMEPAD :: 0;
    DEAD_ZONE :: 0.2;
    position := Vector2.{400, 225};
    color := MAROON;

    while !window_should_close() {
        x := get_gamepad_axis_movement(GAMEPAD, .LEFT_X);
        y := get_gamepad_axis_movement(GAMEPAD, .LEFT_Y);
        if abs(x) > DEAD_ZONE position.x += x * 5;
        if abs(y) > DEAD_ZONE position.y += y * 5;
        if is_gamepad_button_pressed(GAMEPAD, .RIGHT_FACE_DOWN) {
            color = ifx color.r == MAROON.r then DARKGREEN else MAROON;
        }

        begin_drawing();
        clear_background(RAYWHITE);
        if is_gamepad_available(GAMEPAD) draw_text(get_gamepad_name(GAMEPAD), 20, 20, 20, DARKGRAY);
        else draw_text("Plug in a gamepad", 20, 20, 20, DARKGRAY);
        draw_circle(position, 30, color);
        end_drawing();
        reset_temporary_storage();
    }
}
```

| Call | What it returns |
| --- | --- |
| `is_gamepad_available(gamepad)` | Whether there is a gamepad with this number. |
| `get_gamepad_name(gamepad)` | Its name. It stays valid until the next `reset_temporary_storage()`. |
| `is_gamepad_button_pressed(gamepad, button)` | True for one pass when the button goes down. |
| `is_gamepad_button_down(gamepad, button)`, `is_gamepad_button_up(gamepad, button)` | Whether the button is held. Without a gamepad both are false. |
| `is_gamepad_button_released(gamepad, button)` | True for one pass when the button goes up. |
| `gamepad_button_state(gamepad, button)` | All of it at once, as [`key_state`](input.md#keys). |
| `button, gamepad := get_gamepad_button_pressed()` | The last button that went down in this pass, and on which gamepad. `.UNKNOWN` when there was none. |
| `get_gamepad_axis_movement(gamepad, axis)` | The position of a [stick or trigger](#sticks-and-triggers). |
| `get_gamepad_axis_count(gamepad)` | How many of the six axes it has. |
| `ok, error := set_gamepad_vibration(gamepad, left_motor, right_motor, duration)` | [Shakes the gamepad](#vibration). |
| `count, error := set_gamepad_mappings(mappings)` | [Teaches new gamepads](#gamepads-that-are-not-recognized). |

- A new gamepad takes the lowest free number. The others keep theirs when one is
  unplugged.
- A gamepad that is not there has no name and no pressed buttons. You do not have
  to ask first.
- When the player switches to another window, all held buttons are released.

`get_gamepad_button_pressed` is handy to let players join:

```jai
button, gamepad := get_gamepad_button_pressed();
if button == .MIDDLE_RIGHT join(gamepad);
```

`join` stands for your own code.

## Buttons

The names say where a button is. `.RIGHT_FACE_DOWN` is A on an Xbox gamepad and
the cross on a PlayStation gamepad.

| `GamepadButton` | Place |
| --- | --- |
| `.LEFT_FACE_UP`, `_RIGHT`, `_DOWN`, `_LEFT` | The direction pad |
| `.RIGHT_FACE_UP`, `_RIGHT`, `_DOWN`, `_LEFT` | The four buttons under the right thumb |
| `.LEFT_TRIGGER_1`, `.RIGHT_TRIGGER_1` | The shoulder buttons |
| `.LEFT_TRIGGER_2`, `.RIGHT_TRIGGER_2` | The triggers, when pulled more than half |
| `.MIDDLE_LEFT`, `.MIDDLE`, `.MIDDLE_RIGHT` | Back or Select, the button with the logo, Start |
| `.LEFT_THUMB`, `.RIGHT_THUMB` | A stick that is pressed down |

## Sticks and triggers

| `GamepadAxis` | Values |
| --- | --- |
| `.LEFT_X`, `.RIGHT_X` | -1 is left, 1 is right |
| `.LEFT_Y`, `.RIGHT_Y` | -1 is up, 1 is down |
| `.LEFT_TRIGGER`, `.RIGHT_TRIGGER` | -1 at rest, 1 when fully pulled |

- A stick that nobody touches is rarely exactly 0. Ignore small values, as the
  example does with `DEAD_ZONE`.
- A trigger is also -1 when there is no gamepad. For a value from 0 to 1, use
  `(value + 1) / 2`.

## Vibration

`set_gamepad_vibration(0, 0.5, 0.5, 0.2)` shakes the first gamepad for 0.2
seconds. The motors take values from 0 to 1. The left one is heavy and slow, the
right one light and fast. A duration of 0 stops both. The longest duration is
65.5 seconds. You get an error when the gamepad has no motors or is not there.

## Gamepads that are not recognized

Some gamepads need a line that explains their buttons. The
[SDL_GameControllerDB](https://github.com/mdqinc/SDL_GameControllerDB) collects
these lines in one file. Load it after `init_window`:

```jai
text, error := load_file_text("gamecontrollerdb.txt");
defer free(text);
count: s64;
if !error count, error = set_gamepad_mappings(text);
if error print("%\n", error);
```

`count` tells how many lines were taken. A line that is wrong does not stop the
others. The error names the first one.

## Differences from raylib

- There are eight gamepads. raylib has four.
- `get_gamepad_button_pressed` also tells you which gamepad it was.
- A button that goes down and up between two frames counts as pressed and as
  released. raylib reports nothing.
- raylib also reads gamepads while another window is in front.
- raylib returns 6 axes for every gamepad and leaves the vibration out on Windows.
- `set_gamepad_mappings` returns the number of lines. raylib returns 1 or 0.

See the [checks](../../verification/scenarios/gamepads.md) for the expected
results.
