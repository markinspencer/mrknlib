# Keyboard, mouse, clipboard and dropped files

`end_drawing` reads what the player did. After that, every call here gives the
same answer for one whole pass of your loop.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "Type your name");
    defer close_window();
    set_target_fps(60);

    typed: [..] u8;
    defer array_free(typed);
    while !window_should_close() {
        letter := get_char_pressed();
        while letter {
            for codepoint_to_utf8(xx letter) array_add(*typed, it);
            letter = get_char_pressed();
        }
        name := string.{typed.count, typed.data};
        erase := is_key_pressed(.BACKSPACE) || is_key_pressed_repeat(.BACKSPACE);
        if erase {
            _, size := get_codepoint_previous(name, name.count);
            name.count -= size;
            typed.count = name.count;
        }
        color := ifx is_mouse_button_down(.LEFT) then RED else BLUE;

        begin_drawing();
        clear_background(RAYWHITE);
        draw_text("Type your name", 20, 20, 20, DARKGRAY);
        draw_text(name, 20, 60, 40, MAROON);
        draw_rectangle(24 + measure_text(name, 40), 60, 3, 40, GRAY);
        draw_circle(get_mouse_position(), 10, color);
        end_drawing();
        reset_temporary_storage();
    }
}
```

The name is kept as UTF-8, so a letter can have more than one byte.
[`get_codepoint_previous`](strings.md#characters) says how many bytes the last letter
has. The bar behind the name is the cursor. The built-in font has the characters U+0020 to
U+00FF, so `é` and `ß` but no `œ`. [Load a font](fonts.md#choose-the-characters) for others.

[Frame loops](frames.md) · [Host events](events.md) · [Gamepads](gamepads.md) ·
[Touch and gestures](gestures.md)

## Rules for every call

- Presses, releases, repeats, typed characters, mouse movement and the wheel
  count for one pass. The next `end_drawing` starts again with none.
- Held keys and buttons, the mouse position and the settings below stay until
  something changes them.
- The settings need an open window. They start again when it closes: Escape
  closes the window, the mouse has no offset or scale, typed text is on, and the
  cursor is visible and free.
- Without a window, the calls return zero, an empty text or `false`.
- [`draw_frame`](frames.md) reads the events by itself too. With
  [`begin_frame`](frames.md#own-a-frame-explicitly), call `poll_input_events()`
  once in every pass. A program that reads SDL events itself uses
  [host events](events.md).

## Keys

| Call | What it returns |
| --- | --- |
| `is_key_pressed(key)` | True for one pass when the key goes down. |
| `is_key_down(key)`, `is_key_up(key)` | Whether the key is held. |
| `is_key_released(key)` | True for one pass when the key goes up. |
| `is_key_pressed_repeat(key)` | True when Windows repeats a key that is held. |
| `key_state(key)` | All of it at once: `pressed`, `held`, `released` and `press_count`. |
| `get_key_pressed()` | The next key that went down in this pass, in order. `.NULL` when there is none left. |
| `get_key_name(key)` | What the key is called on the player's keyboard. |
| `set_exit_key(key)` | Chooses the key that closes the window. `.NULL` turns it off. |

[KeyboardKey](platform/keys.jai) lists the keys. The names mean places on a US
keyboard, so `.W` is the same place on every keyboard. `get_key_name(.W)` gives
the letter that is printed there, `z` on a French keyboard. Other keys give a
name such as `Left` or `Keypad 1`.

- `.KB_MENU` is the menu key beside the right Ctrl key. `.BACK` is the Back key
  of a browser. `.MENU` is an Android key and never comes on Windows.
- A key that is not in the list is not reported.
- A key that was pressed twice in one pass comes twice from `get_key_pressed`,
  and `press_count` is 2.

`window_should_close()` stays true after the exit key was pressed.

## Typed text

`get_char_pressed()` returns the next typed character as a Unicode number, or 0
when there is none left. It follows the keyboard layout and accents, so use it
for text and use the keys for controls.

An input method, for example for Japanese, can open its own window and take key
presses. If your game has no text to type, turn that off after `init_window`
with `set_text_input(false)`. `set_text_input(true)` turns it on again.

## Mouse

| Call | What it returns |
| --- | --- |
| `get_mouse_position()` | Where the mouse is, as a `Vector2` in window units from the top left corner. |
| `get_mouse_x()`, `get_mouse_y()` | The same as whole numbers. |
| `get_mouse_delta()` | How far it moved since the last pass. |
| `get_mouse_wheel_move()` | Steps of the wheel. Up and right are positive. |
| `get_mouse_wheel_move_v()` | The steps to the side and up as a `Vector2`. |
| `is_mouse_button_pressed(button)`, `is_mouse_button_down(button)`, `is_mouse_button_released(button)`, `is_mouse_button_up(button)` | The same as for keys. |
| `mouse_button_state(button)` | All of it at once, as `key_state`. |
| `is_cursor_on_screen()` | Whether the mouse is over the window. False until it enters for the first time. |

The buttons are `.LEFT`, `.RIGHT`, `.MIDDLE`, `.SIDE` and `.EXTRA`. raylib's
`.FORWARD` and `.BACK` never come on Windows.

| Call | What it does |
| --- | --- |
| `set_mouse_position(x, y)` | Moves the mouse. This does not count as movement. |
| `set_mouse_offset(x, y)`, `set_mouse_scale(x, y)` | Change what `get_mouse_position` returns: `(position + offset) * scale`. The movement stays as it is. |

`get_mouse_wheel_move()` takes the direction with the larger movement. A wheel
can move by a part of a step.

A finger on a touch screen also moves the mouse and presses `.LEFT`. Read the
fingers themselves with [`get_touch_position`](gestures.md#fingers).

## Cursor

| Call | What it does |
| --- | --- |
| `hide_cursor()`, `show_cursor()` | Hides the cursor over the window or shows it again. |
| `disable_cursor()` | Hides the cursor and holds it in the window, for example to look around in 3D. |
| `enable_cursor()` | Frees the cursor and shows it. |
| `is_cursor_hidden()` | True when it is hidden or held. |
| `set_mouse_cursor(.POINTING_HAND)` | Changes its shape. |

Both `disable_cursor` and `enable_cursor` put the mouse in the middle of the
window. While it is held, read `get_mouse_delta()`, which goes on without end.
The position stops at the edge. When the player switches to another window, the
mouse is free there and held again when they come back.

The shapes are `.DEFAULT`, `.ARROW`, `.IBEAM`, `.CROSSHAIR`, `.POINTING_HAND`,
`.RESIZE_EW`, `.RESIZE_NS`, `.RESIZE_NWSE`, `.RESIZE_NESW`, `.RESIZE_ALL` and
`.NOT_ALLOWED`. The calls in this table return `ok, error`.

## Dropped files

`is_file_dropped()` is true when files were dropped on the window.
`load_dropped_files()` returns their paths, in order.

```jai
if is_file_dropped() {
    files := load_dropped_files();
    for files print("%\n", it);
    unload_dropped_files(files);
}
```

The files stay until you call `unload_dropped_files` or the next ones are
dropped. The library owns the paths and frees them then. Copy a path that you want
to keep. Dropped text is not listed.

## Clipboard and web addresses

| Call | What it does |
| --- | --- |
| `text, error := get_clipboard_text()` | Returns a copy of the text in the clipboard. Free it with `free(text)`. |
| `ok, error := set_clipboard_text(text)` | Puts a text into the clipboard. |
| `image, error := get_clipboard_image()` | Returns a [picture from the clipboard](image-files.md#clipboard). |
| `ok, error := open_url(url)` | Opens an address in the browser or the mail program. |

- The clipboard needs an open window. Without text in it you get an empty text
  and no error. The same happens while another program holds the clipboard.
- Windows writes a line break as two characters, CR and LF. A text with LF alone
  comes back with both.
- A text for the clipboard cannot contain a zero byte.
- `set_clipboard_text` returns `Another program is using the clipboard. Try again
  in a moment.` while another program holds it. Usually the next try works.
- An address must start with `http://`, `https://` or `mailto:`. Everything else
  is refused, because Windows would start a file or a program that is given as an
  address. Write spaces and double quotes as `%20` and `%22`.

## Differences from raylib

- A key or button that goes down and up between two frames counts as pressed and
  as released. raylib reports nothing.
- `get_key_pressed` and `get_char_pressed` lose nothing. raylib keeps at most 16
  of each.
- Several wheel movements in one frame are added up. raylib keeps the last one.
  Right is positive. raylib turns that direction around on Windows.
- `window_should_close()` stays true. raylib asks again in every frame.
- Caps Lock and Num Lock tell whether the key itself is held. raylib can report
  them as held while the light is on.
- When the window loses the focus, all held keys and buttons are released.
- `set_mouse_position` adds nothing to `get_mouse_delta`. In raylib it does.
- While the cursor is held, the position stops at the edge. In raylib it goes on.
- `load_dropped_files` returns an array of texts instead of a `FilePathList`. A
  new drop replaces files that you have not unloaded.
- `open_url` also accepts `mailto:` and single quotes.

See the [checks](../../verification/scenarios/dummy-input.md) for the expected
results.
