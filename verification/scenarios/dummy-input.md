# Verify input state without a desktop

Four console programs check keys, the pointer, dropped files, the clipboard and URL
refusals. They use SDL's `dummy` video driver, which has no window on screen, keeps its
clipboard inside the process and never moves the real cursor. Each program stops before
opening a window if SDL picks another driver.

The [input scenario](input.md) covers a real desktop. Run both.

## Run the programs

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and
[SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run this from the project
root in PowerShell. Vulkan cannot open a dummy window, so build for Vulkan without
running the result.

```powershell
$previous = $env:SDL_VIDEO_DRIVER
$env:SDL_VIDEO_DRIVER = 'dummy'
try {
    foreach ($name in 'keyboard', 'pointer', 'drops', 'clipboard') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name-vulkan.exe" - mrkn_backend=vulkan
        if ($LASTEXITCODE) { throw "$name build failed for Vulkan" }
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - mrkn_backend=d3d12
        if ($LASTEXITCODE) { throw "$name build failed for Direct3D 12" }
        & "./build/$name.exe"
        if ($LASTEXITCODE) { throw "$name check failed" }
    }
} finally {
    $env:SDL_VIDEO_DRIVER = $previous
}
```

Expect these lines and exit code `0` from each program.

```text
PASS keyboard, 109 keys
2 of 11 cursor shapes available from this driver
PASS pointer
PASS drops
PASS clipboard and URL refusals
```

A mismatch prints `FAIL`, the mode and the observed value, then exits with code `1`.
Each program runs its whole event list twice. The first run uses `poll_input_events`. The
second forwards the same events from a host loop. Both must agree.

Run one program with `SDL_VIDEO_DRIVER` set to `offscreen`. Expect
`Set SDL_VIDEO_DRIVER=dummy.` and exit code `1`.

## Keyboard

[Keyboard fixture](../fixtures/keyboard.jai)

The key table lists the usage IDs of the USB keyboard page, which SDL uses as
scancodes, and pairs each with the raylib name it must arrive as. `.BACK` is SDL's own
number 282. Each key must report one press, appear once in the queue and report one release.

| Events in one poll | Expected |
| --- | --- |
| A down, A up, B down, A down, A up | Queue A, B, A. A has 2 presses. B is held. |
| Three repeats of a held B | `is_key_pressed_repeat` is `true` for this poll, no press, empty queue |
| Focus lost, then a repeat of B | B released, no repeat |
| Twenty taps | Twenty entries in order |
| Two taps, one read, then an empty poll | Empty queue |
| A for another window | No change |
| Text while input is off | No characters |
| `aé€😀`, `z` and `w` for no window | 61, E9, 20AC, 1F600, 7A, 77 in hexadecimal |
| Bytes `61 FF 62` | 61, FFFD, 62 |
| Exit key turned off with `.NULL` | Window stays open |
| Exit key Q as a repeat, a release and for another window | Window stays open |
| Exit key Q pressed | `window_should_close()` stays `true` |

## Pointer

[Pointer fixture](../fixtures/pointer.jai)

Two motions of (3, -2) and (4, 5) end at (17, 23), so the delta is (7, 3). The position is
`(window position + offset) * scale`. The offset and the scale do not change the delta.

| Offset | Scale | Position |
| --- | --- | --- |
| (0, 0) | (1, 1) | (17, 23) |
| (-5, 7) | (2, 0.5) | (24, 15) |
| (100, 100) | (1, 1) | (117, 123) |
| (0, 0) | (0, 0) | (0, 0) |
| (3, -3) | (-1, -2) | (-20, -40) |

`set_mouse_position(100, 50)` with offset (1, 1) and scale (2, 2) must give the position
(202, 102) and no delta.

| Wheel events in one poll | `get_mouse_wheel_move_v` | `get_mouse_wheel_move` |
| --- | --- | --- |
| (2, 1) and (-0.5, -4) | (1.5, -3) | -3 |
| (2, -3) | (2, -3) | -3 |
| (-3, 2) | (-3, 2) | -3 |
| (2, -2) | (2, -2) | -2 |
| (1, 2) flipped and (5, 0) | (4, -2) | 4 |

Two motions of (5, -7) and (3, 1) at one fixed position while locked must give (8, -6).
Hiding must leave SDL's relative mode off. `disable_cursor` must turn it on and hide the
cursor. `enable_cursor` must show the cursor, also if it was hidden before. After a close
while hidden and disabled, SDL must show the cursor again and a reopened window must start
with every default.

The dummy driver cannot create system cursors. Expect an error for nine shapes and
success for `.DEFAULT` and `.ARROW`.

## Dropped files

[Drop fixture](../fixtures/drops.jai)

One drop holds `C:\drop\plain.png` and `C:\drop\Übung 日本.txt`. The fixture overwrites
its own event text after the poll, so the paths must be copies. They must stay through a poll
without events until the next drop or `unload_dropped_files`. Two drops in one poll must
give the paths of the second. Dropped text and a drop for another window must change
nothing. Closing the window must remove the paths.

## Clipboard and URLs

[Clipboard fixture](../fixtures/clipboard.jai)

`café`, `日本 😀 "quoted"`, a single space and empty text must come back unchanged. Text with
a null byte must fail and leave the clipboard alone. A returned copy must keep its text
after another write.

The fixture tests only addresses that `open_url` must refuse. Never add an accepted
address, because it would open a program on the desktop. When you break the URL check to
see it fail, first replace the `SDL_OpenURL` call with a constant.

## Memory

The keyboard and drop programs poll with temporary storage as the caller's allocator, reset
that storage, overwrite it and then read the results. All four programs count live
allocations before opening and after closing. The counts must match.

## Check by hand on a desktop

The dummy driver replaces these parts of Windows. Record each result separately.

1. Copy `café` from this library to another program and back.
2. Hide the cursor and move the pointer out of the window. It must appear outside.
   `is_cursor_on_screen()` must be false there and true after returning. Show the cursor again.
   It must reappear over the window.
3. Call `disable_cursor()`. The cursor must stay in the window and `get_mouse_delta()` must
   keep changing. Switch to another window with Alt and Tab. The cursor must be free there
   and held again after returning. Call `enable_cursor()`. It must be able to leave the window.
4. Close the window while the cursor is hidden and disabled. The cursor must be normal.
5. Show each `MouseCursor`, then the default.
6. Move the cursor with `set_mouse_position`.
7. Drop two files from Explorer, one with a non-ASCII name.
8. Type an accented letter and an emoji with text input on. Try an input method.
9. Switch to a French layout. `get_key_name(.A)` must give `q`.
10. Scroll a horizontal wheel to the right. The value must be positive.
11. Press the keypad, lock, volume and browser Back keys.
12. Open an `https://` address and a `mailto:` address.
