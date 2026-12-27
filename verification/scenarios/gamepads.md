# Verify gamepads without hardware

The [fixture](../fixtures/gamepads.jai) plugs in SDL virtual joysticks and reads them through
mrknlib. It uses SDL's `dummy` video driver, so it shows no window. It counts the
controllers SDL lists before it creates each one and stops if it finds any other. It
never opens, reads or vibrates a real controller.

## Run the program

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run this from the project
root in PowerShell. It turns off every SDL reader for real controllers in the process.
Vulkan cannot open a dummy window, so build for Vulkan without running the result.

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
    jaic verification/fixtures/gamepads.jai -import_dir modules -exe build/gamepads-vulkan.exe - mrkn_backend=vulkan
    if ($LASTEXITCODE) { throw 'Gamepad build failed for Vulkan' }
    jaic verification/fixtures/gamepads.jai -import_dir modules -exe build/gamepads.exe - mrkn_backend=d3d12
    if ($LASTEXITCODE) { throw 'Gamepad build failed for Direct3D 12' }
    .\build\gamepads.exe
    if ($LASTEXITCODE) { throw 'Gamepad check failed' }
} finally {
    foreach ($name in $settings.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
}
```

Expect `PASS gamepads, 15 buttons and 2 triggers` and exit code `0`. A mismatch prints
`FAIL`, the mode and the observed value, then exits with code `1`. The program runs its
whole list twice, first with `poll_input_events` and then from a host loop.

With another video driver, expect `Set SDL_VIDEO_DRIVER=dummy.` and exit code `1`.

## Buttons and axes

Virtual button numbers follow `SDL_GamepadButton`. The fixture holds a table that pairs each
of the 15 numbers with a position by hand. Each button must report one press, then only
`held`, then one release, then nothing. All 17 other names must stay at rest.

SDL gives sticks and triggers as integers. A virtual trigger runs from -32768 at rest to
32767, and SDL maps that to 0 to 32767.

| Axis | Virtual value | SDL gamepad value | Expected |
| --- | --- | --- | --- |
| Stick | -32768 | -32768 | -1 |
| Stick | -16384 | -16384 | -0.5 |
| Stick | 1 | 1 | 1 / 32767 = 0.0000305185 |
| Stick | 32767 | 32767 | 1 |
| Trigger | -32768 | 0 | -1 |
| Trigger | 0 | 16383 | 0, within 0.0002 |
| Trigger | 32767 | 32767 | 1 |

The press point 0.55 lies between 18021 and 18022 of 32767. SDL reaches those from the
virtual values 3276 and 3277. Expect no press at the first and one press at the second.

| Events in one poll | Expected |
| --- | --- |
| Trigger let go, pulled and let go again | 1 press, released, not held |
| Second pad B, first pad A, second pad left trigger, first pad A up and down | `get_gamepad_button_pressed` gives the last one, A in slot 0. A has 2 presses. |
| A press, then an empty poll | `.UNKNOWN` |

## Slots

| Step | Expected |
| --- | --- |
| Slots -1, 0, 7, 8 and 1000000 without a pad | Not available, no name, no button down or up, sticks 0 and triggers -1 |
| Unplug slot 0 with A held, a trigger pulled and a stick pushed | Released in that poll, stick 0, trigger -1, slot 1 unchanged |
| Plug in a third pad | Slot 0, at rest |
| A button and an axis event with gamepad id 0 | Slot 0 stays empty and at rest |
| Nine pads | Eight slots filled |
| Unplug slot 3 and plug in another | Slot 3 |
| A pad already present at open, with and without its added event waiting | Slot 0 before the first poll, slot 1 empty |
| Close with a button held | No subsystem left running, the pad closed, slots empty after reopening |

The program counts live allocations before opening and after closing. They must match.

## Focus

Hiding the dummy window drops its keyboard focus. A held button and a pulled trigger must
report a release. A new press must do nothing. Letting the trigger back to a virtual 30000
must read 0.91552 and must not press the trigger button. After focus returns, the next
press must count once.

## Vibration

The virtual pad records what SDL sends to its motors. The strength is 65535 times the
argument without its fraction.

| Left, right, seconds | Low, high |
| --- | --- |
| 0.25, 1, 60 | 16383, 65535 |
| 1, 0.5, 60 | 65535, 32767 |
| 0, 0, 60 | 0, 0 |
| 3, 0, 1000000 | 65535, 0 |
| 1, 1, 0 | 0, 0 |
| 0.5, 0.5, 0.25 | 32767, 32767, then 0, 0 no sooner than 250 ms |

Expect an error and no call to the pad for -0.1, NaN and both infinities in each argument.
Expect an error for an empty slot and for a pad without motors.

## Mappings

The device is a plain joystick that SDL does not treat as a gamepad.

| Text | Count | Error |
| --- | --- | --- |
| Empty text, blank lines, a comment | 0 | None |
| A line for Linux | 0 | None |
| `nonsense`, or an id without a name | 0 | Line 1 |
| A comment, then the id `xyz` | 0 | Line 2 |
| Text with a null byte | 0 | Refused |
| A comment, a good line, `broken`, a good line for this device | 2 | Line 3 |
| A replacement for this device | 1 | None |

The device must take slot 0 at the poll after its mapping, with 1 axis. After the
replacement the held button must report a release and the old stick axis must read 0.

## Not covered

No fixture makes SDL refuse to start gamepad support, because SDL has no setting for that.
To check it by hand, replace the `SDL_InitSubSystem` call in `start_gamepads` with `false`.
Expect the window to open, one log line, empty slots and an error from
`set_gamepad_mappings`. Restore the call.

## Check by hand on a desktop

Virtual joysticks replace the controller, its driver and Windows. Record each result with
the controller, its connection and the revision.

1. Plug in a controller before opening the window, and another afterwards. Expect slots 0
   and 1 and the right names.
2. Press every button in the [position table](../../modules/mrknlib/gamepads.md#buttons).
   Push each stick to its four ends and pull each trigger. Expect positive values to the
   right and down, -1 to 1 for the triggers, and the sticks near 0 at rest.
3. Hold a button and unplug the first controller. Expect a release and an unchanged second
   controller. Plug it in again. Expect slot 0.
4. Vibrate with left at 1, then with right at 1. Expect the low rumble and then the high
   buzz, both for the time you asked for. Stop one early with 0 and 0.
5. Hold a button and switch to another window. Expect a release, and no new presses until
   focus returns.
6. Pass the text of SDL_GameControllerDB to `set_gamepad_mappings`. Expect a count above 0
   and no error. Use a controller that SDL does not know. Expect it to work after its line is added.
7. Compare the time of `init_window` with and without a controller plugged in.
8. Repeat steps 1 to 3 over Bluetooth.
