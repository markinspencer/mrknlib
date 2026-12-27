# Keyboard, mouse, clipboard and dropped files

Every query reads the state of the latest poll and of the [recorded events](recording.md)
played after it. `draw_frame` polls once per iteration after `open_window`.
Otherwise call `poll_events()`. A host that owns the SDL queue polls with `sdl_events.begin_poll`, `forward_event` and `end_poll`.
All the calls below work the same in both modes.
[Frame loops](frames.md) · [Host events](events.md) · [Gamepads](gamepads.md) ·
[Touch and gestures](gestures.md) · [Declarations](input.jai)

```jai
import_dropped_images :: () {
    for path: mrknlib.dropped_files() load_image(path);
}

edit_name :: (name: *String_Builder) {
    while true {
        code, ok := mrknlib.next_character();
        if !ok break;
        append(name, character_utf32_to_utf8(code,, temp));
    }
}
```

Import `Unicode` for `character_utf32_to_utf8`. `load_image` stands for your own
procedure.

## Rules for every call

- A value for the current poll goes back to zero or empty at the next poll. That
  covers presses, releases, repeats, both queues, motion, the wheel and dropped files.
- A held value stays until a live or played event or a call changes it. That covers held keys and
  buttons, the pointer position and the settings below.
- Settings need an open window and return to their defaults when it closes. The
  defaults are no exit key, no pointer transform, text input off and a visible, free
  cursor with the default shape.
- Without a window, queries return zero, empty or `false`. `set_exit_key`,
  `set_pointer_transform` and `set_pointer_position` do nothing. Calls that
  return a diagnostic fail with one, except `open_url`, which needs no window.
  Diagnostics last until the next temporary storage reset.
- Events for another window change nothing. Text, wheel and drop events that name no
  window count for this window. Key, button and motion events must name it.

## Keys

`key_state(key)` returns `pressed`, `held`, `released` and `press_count` for one key.
`key_repeat_count(key) -> u32` counts the repeats the system sent while the key was
held. A repeat never adds a press.

`next_pressed_key() -> Key, bool` reads the presses of the poll one at a time, in
order. A key pressed twice appears twice. The second value is `false` and the key is
`.NONE` when the queue is empty. The next poll drops what you did not read. There is
no limit on the number of presses.

`Key` names positions on a US keyboard. It covers every raylib key that Windows can
send. `.KB_MENU` is the menu key beside the right Ctrl key. `.BACK` is the browser
Back key, which SDL also uses for the Android back button. A key with no name in `Key`
still reaches the queue as its SDL scancode number, and `key_state` accepts that value.

`key_name(key) -> string` returns the name of the key on the active keyboard layout.
A printable key gives its unshifted character, so `.A` gives `a` on a US layout. Other
keys give SDL's name, such as `Left` or `Keypad 1`. The result is empty for a key
without a name. It lasts until the next temporary storage reset.

`set_exit_key(key)` marks the window for closing when that key is pressed.
`window_should_close()` then returns `true` and stays `true`. `.NONE` turns it off.

### Update a complete key switch

An `if #complete key ==` switch over the old 71 members of `Key` needs
38 more cases to compile. Add the following names.

- `.NONE` is zero. A zero-initialized key now prints as `NONE`.
- `.MINUS`, `.EQUAL`, `.LEFT_BRACKET`, `.RIGHT_BRACKET`, `.BACKSLASH`,
  `.SEMICOLON`, `.APOSTROPHE`, `.GRAVE`, `.COMMA`, `.PERIOD`, `.SLASH`
- `.CAPS_LOCK`, `.PRINT_SCREEN`, `.SCROLL_LOCK`, `.PAUSE`, `.NUM_LOCK`
- `.KP_DIVIDE`, `.KP_MULTIPLY`, `.KP_SUBTRACT`, `.KP_ADD`, `.KP_ENTER`,
  `.KP_1`, `.KP_2`, `.KP_3`, `.KP_4`, `.KP_5`, `.KP_6`, `.KP_7`, `.KP_8`,
  `.KP_9`, `.KP_0`, `.KP_DECIMAL`, `.KP_EQUAL`
- `.KB_MENU`, `.VOLUME_UP`, `.VOLUME_DOWN`, `.BACK`

These names bring the total to 109. Physical keys
can still have unnamed scancodes. When reading `next_pressed_key()`, check
its boolean result first. Use a switch without `#complete` to ignore
unbound keys, or keep `cast(u32) key` for a custom binding.

## Text

`next_character() -> u32, bool` reads committed text one Unicode code point at a time.
It follows the keyboard layout, dead keys and input methods. Use it for typed text and
use `Key` for controls.

Text input is off until you call `set_text_input(true) -> bool, string`. This is the one
extra step compared with raylib. While text input is on, an input method can open its
own window and hold back key presses. Turn it on for a text field and off for play.

## Mouse

Positions and motion use logical window units. X grows to the right and Y grows
downward.

`pointer_position()` returns `(raw + offset) * scale` for each axis. Set both parts with
`set_pointer_transform(offset, scale)`. A part you leave out returns to its default, so a
call without arguments removes the transform. The change applies at once.

`pointer_delta()` returns the summed motion of the poll times the scale. The offset has
no effect on it. Read the delta while the cursor is locked, because the position then
stops at the window edge.

`set_pointer_position(x, y)` moves the pointer to raw window units, before the
transform. The move adds nothing to the delta. A position that is not finite is ignored.

`wheel_movement()` returns the summed horizontal and vertical wheel steps of the poll.
Right and up are positive. Fractions are possible. The library undoes the reversed
direction some systems report. `dominant_wheel_movement()` returns the axis with the
larger magnitude and its sign. Equal magnitudes return the vertical axis.

`pointer_in_window()` is `true` between the enter and leave events of the window. It is
`false` until the first enter event.

Mouse buttons are `.LEFT`, `.MIDDLE`, `.RIGHT`, `.X1` and `.X2`.

A touch on a touch screen also moves the pointer and presses `.LEFT`. Read the fingers
themselves with [`touch_contacts`](gestures.md#contacts).

## Cursor

Visibility and the lock are separate settings. Both calls return `bool, string`.

- `set_cursor_visible(false)` hides the cursor over the window. The pointer can still
  leave the window.
- `set_cursor_locked(true)` hides the cursor, keeps the pointer in the window and
  reports relative motion without end. It drops motion events still in the SDL queue.
  SDL frees the pointer while another window has focus and locks it again when focus
  returns.
- `set_cursor_locked(false)` returns to the visibility you last chose.

`cursor_hidden()` is `true` for either setting.

`set_cursor_shape(shape) -> bool, string` changes the system cursor to a `Cursor_Shape`.
The library creates each shape on first use. Closing the window releases the shapes and
restores the default cursor.

## Dropped files

`dropped_files() -> [] string` lists the paths dropped on the window during the poll, in
order, as UTF-8. Several drops in one poll join into one list. The library owns the list
and the paths. Copy a path if you need it after the next poll or `close_window()`.
Dropped text is not listed.

## Clipboard and URLs

`set_clipboard_text(text) -> bool, string` copies UTF-8 text and rejects a null byte.

`clipboard_text() -> string, string` returns a copy and a diagnostic. The copy uses
`context.allocator`. Release it with `free(text)` under the same allocator. A clipboard
without text gives an empty string and no diagnostic. SDL also reports an empty string
without an error if another program holds the clipboard open. Windows stores line breaks
as CR LF, so text with LF comes back with CR LF.

`open_url(url) -> bool, string` asks the system to open an address in its default
program. It needs no window. The address must start with `http://`, `https://` or
`mailto:` in any letter case. Everything else is refused, because Windows would run a
local file or program given as a URL. Spaces, control characters and double quotes are
refused too. Write them as `%20`, `%22` and so on.

## raylib names

| raylib | mrknlib |
| --- | --- |
| `IsKeyPressed`, `IsKeyDown`, `IsKeyReleased` | `key_state(key).pressed`, `.held`, `.released` |
| `IsKeyUp` | `!key_state(key).held` |
| `IsKeyPressedRepeat` | `key_repeat_count(key) > 0` |
| `GetKeyPressed` | `key, ok := next_pressed_key()` |
| `GetCharPressed` | `code, ok := next_character()` after `set_text_input(true)` |
| `GetKeyName` | `key_name(key)` |
| `SetExitKey` | `set_exit_key(key)` |
| `IsMouseButtonPressed`, `IsMouseButtonDown`, `IsMouseButtonReleased` | `mouse_button_state(button).pressed`, `.held`, `.released` |
| `IsMouseButtonUp` | `!mouse_button_state(button).held` |
| `GetMousePosition` | `x, y := pointer_position()` |
| `GetMouseX`, `GetMouseY` | `cast(s32) x`, `cast(s32) y` |
| `GetMouseDelta` | `pointer_delta()` |
| `SetMousePosition` | `set_pointer_position(x, y)` |
| `SetMouseOffset`, `SetMouseScale` | `set_pointer_transform(offset, scale)` |
| `GetMouseWheelMoveV` | `wheel_movement()` |
| `GetMouseWheelMove` | `dominant_wheel_movement()` |
| `SetMouseCursor` | `set_cursor_shape(shape)` |
| `ShowCursor`, `HideCursor` | `set_cursor_visible(true)`, `set_cursor_visible(false)` |
| `EnableCursor`, `DisableCursor` | `set_cursor_locked(false)`, `set_cursor_locked(true)` |
| `IsCursorHidden` | `cursor_hidden()` |
| `IsCursorOnScreen` | `pointer_in_window()` |
| `IsFileDropped` | `dropped_files().count > 0` |
| `LoadDroppedFiles` | `dropped_files()` |
| `UnloadDroppedFiles` | Nothing to call |
| `SetClipboardText`, `GetClipboardText` | `set_clipboard_text(text)`, `clipboard_text()` |
| `OpenURL` | `open_url(url)` |

`KEY_NULL` is `.NONE`. The Android key `KEY_MENU` has no Windows source and no member.
`MOUSE_BUTTON_SIDE` is `.X1` and `MOUSE_BUTTON_EXTRA` is `.X2`. `MOUSE_BUTTON_FORWARD`
and `MOUSE_BUTTON_BACK` have no Windows source in SDL or in raylib, so they have no
member either. `MOUSE_CURSOR_ARROW` is `.DEFAULT`, which looks the same.

## Differences from raylib

- There is no default exit key. raylib uses Escape.
- An exit key press or a close request stays set. raylib clears it at the next poll.
- The key and character queues hold every entry. raylib drops entries past 16.
- Wheel events in one poll add up. raylib keeps the last event.
- Positive horizontal wheel movement means right. raylib negates that axis on Windows.
- `pressed` and `released` both show for a tap within one poll. raylib compares the
  state at two polls and misses the tap in `IsKeyPressed`.
- Caps Lock and Num Lock report the physical key. raylib can report them down while the
  lock is on.
- Losing focus releases every held key and button.
- Freeing the cursor keeps it hidden if you hid it. raylib shows it. Locking and freeing
  do not move the pointer to the center of the window. Call `set_pointer_position` for that.
- raylib counts a pointer move made by the program in the delta of that frame.
- The position stops at the window edge while the cursor is locked. raylib lets it grow.
- Dropped paths last for one poll. raylib keeps them until you unload them.
- `open_url` also accepts `mailto:`, any letter case and a single quote.

See the [checks](../../verification/scenarios/dummy-input.md) for the expected results.
