# Windows, fullscreen and monitors

These calls change the window while your game runs: its size, its place, its
title and how it covers the screen. They work with both renderers. The names are
raylib's, written in lower case with underscores.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    set_config_flags(.WINDOW_RESIZABLE);
    init_window(800, 450, "Press F11 for fullscreen");
    defer close_window();
    set_target_fps(60);

    while !window_should_close() {
        if is_key_pressed(.F11) toggle_fullscreen();

        begin_drawing();
        clear_background(RAYWHITE);
        draw_text("F11 switches to fullscreen and back", 20, 20, 20, DARKGRAY);
        draw_rectangle(get_screen_width() - 110, get_screen_height() - 60, 100, 50, MAROON);
        end_drawing();
        reset_temporary_storage();
    }
}
```

F11 covers the whole screen, and F11 again brings the window back to its old
place and size. The red box stays in the bottom right corner, because the program
asks for the size of the window in every pass.

## Fullscreen

| Call | What it does |
| --- | --- |
| `toggle_fullscreen()` | Covers the monitor the window is on, or goes back. |
| `toggle_borderless_windowed()` | The same picture. `is_window_fullscreen()` stays false. |
| `is_window_fullscreen()` | True in fullscreen. |

Both keep the resolution of the monitor, so switching to another program is
quick. Only one of them is on at a time, and each call switches over from the
other. Fullscreen that you started from borderless goes back to borderless.

The window has more pixels then, and nothing grows by itself. To show the same
picture larger, draw your game for one size and let a camera scale it:

```jai
scale := min(get_screen_width() / 800.0, get_screen_height() / 450.0);
begin_mode_2d(.{zoom = scale});
draw_text("As large as the window allows", 20, 20, 20, DARKGRAY);
end_mode_2d();
```

## Size and place

| Call | What it does |
| --- | --- |
| `set_window_size(width, height)` | Changes the size of the picture. The top left corner stays. |
| `set_window_min_size(width, height)`, `set_window_max_size(width, height)` | Limits for the player who drags the edge. 0 removes a limit. |
| `is_window_resized()` | True for one pass after the size changed. |
| `set_window_position(x, y)` | Moves the picture's top left corner to this point of the desktop. |
| `get_window_position()` | That point as a `Vector2`. |
| `maximize_window()` | Fills the monitor except for the taskbar. Needs `.WINDOW_RESIZABLE`. |
| `minimize_window()` | Puts the window into the taskbar. |
| `restore_window()` | Goes back to the state before. |
| `is_window_maximized()`, `is_window_minimized()` | Whether the window is in that state. |

- `get_screen_width()` and `get_screen_height()` are right as soon as a call
  returns. While the window is minimized, they and `get_render_width()` keep the
  size from before, so you can always divide by them.
- A new size or place ends maximized and minimized. In fullscreen it counts for
  the time after it, and so does `maximize_window`.
- Change the size before `begin_drawing`. If it changes while you draw, the next
  drawings use the new size and the earlier ones are stretched for that one picture.
- While the window is minimized, `end_drawing` waits until something happens. Set
  `.WINDOW_ALWAYS_RUN` if your game must go on.

While the player moves the window or drags its edge, Windows stops your loop. The
next frame time is then the whole pause, as in raylib. Limit it, so that nothing
jumps:

```jai
dt := min(get_frame_time(), 0.05);
```

## Window flags

A flag turns on one property of the window. Choose them before `init_window`, and
join several with `|`:

```jai
set_config_flags(.WINDOW_RESIZABLE | .WINDOW_TOPMOST);
init_window(800, 450, "Always in front");
```

| Flag | Effect |
| --- | --- |
| `.WINDOW_RESIZABLE` | The player can drag the edge and maximize. |
| `.FULLSCREEN_MODE`, `.BORDERLESS_WINDOWED_MODE` | Covers the monitor. |
| `.WINDOW_UNDECORATED` | No title bar and no edge. |
| `.WINDOW_TOPMOST` | Stays in front of other windows. |
| `.WINDOW_HIDDEN` | Not visible. Drawing goes on. |
| `.WINDOW_MAXIMIZED`, `.WINDOW_MINIMIZED` | Opens in that state. |
| `.WINDOW_UNFOCUSED` | Does not take the keyboard when it appears. |
| `.WINDOW_ALWAYS_RUN` | Runs on while it is minimized. |
| `.WINDOW_MOUSE_PASSTHROUGH` | Clicks reach the window behind it. |
| `.VSYNC_HINT`, `.WINDOW_HIGHDPI` | Always on. |
| `.MSAA_4X_HINT`, `.WINDOW_TRANSPARENT`, `.INTERLACED_HINT` | Not there yet. The window opens without them and the log names them. |

| Call | What it does |
| --- | --- |
| `set_window_state(flags)` | Turns flags on while the window is open. |
| `clear_window_state(flags)` | Turns them off. `clear_window_state(.WINDOW_HIDDEN)` shows the window. |
| `is_window_state(flags)` | True when all of these flags are on now. |
| `is_window_hidden()`, `is_window_ready()` | Whether the window is hidden, and whether it is open. |

A window that you open later starts with the same flags, also with fullscreen if
the last one ended there. `.WINDOW_MINIMIZED` and `.WINDOW_MAXIMIZED` count for one
window only.

`is_window_state(.WINDOW_HIGHDPI)` tells whether you asked for the flag, although its
effect is always on. `is_window_state(.WINDOW_UNDECORATED)` is also true while the
window is borderless.

## Title, icon and opacity

| Call | What it does |
| --- | --- |
| `set_window_title(title)` | Changes the title. |
| `set_window_icon(image)` | The icon in the title bar and the taskbar. `.{}` brings the usual one back. |
| `set_window_icons(images)` | Several sizes. Windows gets the closest one for each place, 16 and 32 pixels on most screens. |
| `set_window_opacity(opacity)` | From 0, invisible, to 1, solid. |
| `set_window_focused()` | Brings the window to the front and gives it the keyboard. |
| `is_window_focused()` | Whether it has the keyboard. |
| `get_window_handle()` | The `HWND` for Windows calls. It belongs to the window, so do not close it. |

```jai
icon, error := load_image("icon.png");
if !error set_window_icon(icon);
unload_image(icon);
```

The call copies the picture, so you can free it at once. An icon needs the format
`.UNCOMPRESSED_R8G8B8A8`. `image_format` changes an image to it.

## Monitors

Monitors have numbers. 0 is the main one.

```jai
if is_key_pressed(.M) set_window_monitor((get_current_monitor() + 1) % get_monitor_count());
```

| Call | Result |
| --- | --- |
| `get_monitor_count()` | How many there are. |
| `get_current_monitor()` | The one with the window. |
| `set_window_monitor(monitor)` | Centers the window there. In fullscreen it covers that monitor, and later returns to its old place. |
| `get_monitor_width(monitor)`, `get_monitor_height(monitor)` | Size in pixels. |
| `get_monitor_position(monitor)` | Its top left corner on the desktop. |
| `get_monitor_physical_width(monitor)`, `get_monitor_physical_height(monitor)` | Size in millimeters. |
| `get_monitor_refresh_rate(monitor)` | Pictures per second. |
| `get_monitor_name(monitor)` | Its name, in temporary storage. |
| `get_window_scale_dpi()` | How much Windows enlarges things on this monitor. 1.5 means 150 %. |

A number without a monitor gives 0 or an empty text.

## Wait for the player

A tool or a board game that only changes after a key or a click can sleep in
between:

```jai
enable_event_waiting();
```

From then on `end_drawing` waits until something happens, for example a key, the
mouse or the close button. The first one still returns at once, so that your
program draws once more. `get_frame_time` does not count the wait.
`disable_event_waiting()` ends it. Do not use this for a game that moves by
itself.

## Errors

Calls that change the window return `ok, error`. After an error the window stays
as it was.

| Error | What to do |
| --- | --- |
| `Call init_window() first.` | There is no open window. |
| `Only a window with WINDOW_RESIZABLE can be maximized.` | Add `.WINDOW_RESIZABLE`. In `init_window` this is only a line in the log. |
| `MSAA_4X_HINT, WINDOW_TRANSPARENT, INTERLACED_HINT and turning VSYNC_HINT off are not supported yet.` | Leave these flags out of `set_window_state` and `clear_window_state`. |
| `Window width and height must be positive.` | The size is 0 or negative. |
| `The smallest window size cannot exceed the largest.` | Change the other limit first. |
| `The window was hidden while it was maximized or minimized. Show it before moving or resizing it.` | Call `clear_window_state(.WINDOW_HIDDEN)` first. |
| `A window icon needs the format UNCOMPRESSED_R8G8B8A8.` | Convert the image. With several images none is used. |
| `No monitor has this number. Count them with get_monitor_count(), the first is 0.` | Check the number. |
| `Windows did not give the focus to the window.` | The player works in another program. Windows does not allow every program to come to the front. |

## Differences from raylib

- Fullscreen keeps the resolution of the monitor.
- `set_window_size` in fullscreen counts for the time after it.
- `maximize_window` without `.WINDOW_RESIZABLE` returns an error instead of doing
  nothing.
- One wrong image refuses the whole call to `set_window_icons`. raylib skips it.
- `.WINDOW_HIGHDPI` changes nothing. `get_window_scale_dpi` gives the scale of the
  monitor with and without it.
- `enable_event_waiting` needs an open window and lets the first pass run.

See the [window scenario](../../verification/scenarios/window-modes.md) and the
[event waiting scenario](../../verification/scenarios/event-waiting.md) for the
checks.
