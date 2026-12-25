# Gamepads

Up to eight gamepads fill slots 0 to 7. Every query reads the state of the latest poll,
as [keys and the mouse](input.md) do. `open_window` finds the pads already plugged in.
Later polls add and remove pads. A host that [owns the SDL queue](events.md) forwards
its events and gets the same results.
[Declarations](gamepads.jai) · [Touch and gestures](gestures.md)

```jai
steer :: (player: *Player, slot: s64) {
    DEAD_ZONE :: 0.2;
    x := mrknlib.gamepad_axis(slot, .LEFT_X);
    if abs(x) > DEAD_ZONE player.x += x * player.speed * cast(float32) mrknlib.frame_time();

    if mrknlib.gamepad_button_state(slot, .RIGHT_FACE_DOWN).pressed jump(player);
}

join_players :: () {
    while true {
        slot, button, ok := mrknlib.next_pressed_gamepad_button();
        if !ok break;
        if button == .MIDDLE_RIGHT join(slot);
    }
}
```

`Player`, `jump` and `join` stand for your own code.

## Slots

- A new pad takes the lowest free slot. Unplugging a pad leaves the others where they are.
- An empty slot, and a number outside 0 to 7, reads as not connected with an empty name,
  no buttons and every axis at 0. Nothing needs a range check first.
- A [played connection](recording.md#gamepads) fills its slot without a device. `gamepad_name`
  then returns `Played gamepad`.
- A ninth pad is ignored. Unplug it and plug it in again once a slot is free.
- The slots start empty after `open_window` if gamepad support cannot start. The window
  still opens, and the reason goes to Jai's `log_error`.

`gamepad_connected(slot) -> bool` tells you whether a pad is in the slot.
`gamepad_name(slot) -> string` returns its name. The name lasts until the next temporary
storage reset. `MAX_GAMEPADS` is 8.

SDL must know the layout of a device to treat it as a gamepad. A flight stick or an
unknown pad takes no slot until you [add a mapping](#mappings) for it.

## Buttons

`gamepad_button_state(slot, button) -> Button_State` returns `pressed`, `held`, `released`
and `press_count`, with the same meaning as for a key.

`next_pressed_gamepad_button() -> s64, Gamepad_Button, bool` reads the presses of the poll
one at a time, in order, for every pad. The first value is the slot. The last value is
`false` when nothing is left. The next poll drops what you did not read.

Names say where a button is, so `.RIGHT_FACE_DOWN` is A on an Xbox pad and Cross on a
PlayStation pad.

| `Gamepad_Button` | Position |
| --- | --- |
| `.LEFT_FACE_UP`, `_RIGHT`, `_DOWN`, `_LEFT` | Directional pad |
| `.RIGHT_FACE_UP`, `_RIGHT`, `_DOWN`, `_LEFT` | The four buttons under the right thumb |
| `.LEFT_TRIGGER_1`, `.RIGHT_TRIGGER_1` | Shoulder buttons |
| `.LEFT_TRIGGER_2`, `.RIGHT_TRIGGER_2` | Triggers |
| `.MIDDLE_LEFT`, `.MIDDLE`, `.MIDDLE_RIGHT` | Back or Select, Guide, Start |
| `.LEFT_THUMB`, `.RIGHT_THUMB` | Pressing a stick |

- A trigger counts as a button while it is pulled past 0.55 of its travel.
- A button already held when its pad connects is not reported. Its next press is.
- Unplugging a pad reports its held buttons as released in that poll.
- SDL reports the release of `.MIDDLE` at least 250 ms after its press.
- Paddles, touchpad buttons and other extra buttons have no name here and are ignored.

## Axes

`gamepad_axis(slot, axis) -> float32` returns the position at the end of the poll.

| `Gamepad_Axis` | Range | At rest | Conversion from SDL's integer |
| --- | --- | --- | --- |
| `.LEFT_X`, `.RIGHT_X` | -1 left to 1 right | 0 | Divided by 32768 below 0 and by 32767 above 0 |
| `.LEFT_Y`, `.RIGHT_Y` | -1 up to 1 down | 0 | The same |
| `.LEFT_TRIGGER`, `.RIGHT_TRIGGER` | 0 to 1 | 0 | Divided by 32767 |

Both ends are exact. There is no dead zone. A real stick rarely rests at exactly 0, so
ignore small values yourself, as `steer` does.

`gamepad_axis_count(slot) -> s64` counts how many of the six axes the pad has. An axis
the pad lacks reads 0.

## Focus

SDL ignores new gamepad input while no window of the program has keyboard focus. Losing
focus releases every held button. Sticks and triggers keep their last position and can
only move back toward rest until focus returns. Hold a button through the change and it
stays released until you press it again.

## Vibration

`vibrate_gamepad(slot, left, right, seconds) -> bool, string` replaces the vibration of
one pad.

- `left` drives the low frequency motor and `right` the high frequency motor. Both take
  0 to 1. A larger value counts as 1.
- SDL stops the motors after `seconds`. The longest time is 65.535 seconds, and a larger
  value counts as that. Call again to go on longer.
- Two strengths of 0, or 0 seconds, stop the motors. This also succeeds for a pad without
  motors.
- NaN, infinity and negative values are refused. So are an empty slot and any other call
  for a pad without motors. A refused call changes nothing.

## Mappings

`add_gamepad_mappings(text) -> s64, string` takes lines in the format of
[SDL_GameControllerDB](https://github.com/mdqinc/SDL_GameControllerDB). Read the file
with [`read_text`](files.md) first. The call needs an open window.

- The count is the number of lines SDL accepted. A line that replaces a known mapping
  counts too.
- Blank lines, lines that start with `#` and lines for another platform are skipped. A
  line without a `platform:` field applies to every platform.
- A bad line does not stop the rest. The error then names the first bad line, so a count
  above 0 and an error can come back together.
- A line starts with an id of 32 hexadecimal digits, or `xinput`, and a comma.
- A plugged-in device that gains its first mapping takes a slot at the next poll. A pad
  whose mapping changes releases its held buttons at the next poll.
- Add the mappings again after you close and reopen the window. SDL forgets them when the
  last user of its gamepad support stops.

Diagnostics last until the next temporary storage reset.

## raylib names

| raylib | mrknlib |
| --- | --- |
| `IsGamepadAvailable` | `gamepad_connected(slot)` |
| `GetGamepadName` | `gamepad_name(slot)` |
| `IsGamepadButtonPressed`, `IsGamepadButtonDown`, `IsGamepadButtonReleased` | `gamepad_button_state(slot, button).pressed`, `.held`, `.released` |
| `IsGamepadButtonUp` | `!gamepad_button_state(slot, button).held` |
| `GetGamepadButtonPressed` | `slot, button, ok := next_pressed_gamepad_button()` |
| `GetGamepadAxisCount` | `gamepad_axis_count(slot)` |
| `GetGamepadAxisMovement` | `gamepad_axis(slot, axis)` |
| `SetGamepadMappings` | `add_gamepad_mappings(text)` |
| `SetGamepadVibration` | `vibrate_gamepad(slot, left, right, seconds)` |

`GAMEPAD_BUTTON_UNKNOWN` is `.NONE`. The other button and axis names match without their
prefix.

## Differences from raylib

- A trigger reads 0 at rest and 1 when fully pulled. raylib returns -1 to 1. The press
  point is the same: raylib's 0.1 is 0.55 of the travel.
- There are eight slots. raylib has four.
- The press queue names the pad and holds every press. raylib keeps only the last button
  and does not say which pad it came from.
- `pressed` and `released` both show for a tap within one poll.
- raylib's default Windows backend reads pads without focus. SDL does not.
- raylib's default Windows backend cannot vibrate. Its SDL backend stops after 2 seconds.
- `SetGamepadMappings` returns 1 or 0 on the default backend. This call returns a count.
- `GetGamepadAxisCount` returns 6 on the default backend for every pad.
- raylib's default backend also fills a slot for a device whose layout it does not know.
- An unplugged pad has no name and its buttons and axes return to rest.

See the [checks](../../verification/scenarios/gamepads.md) for the expected results.
