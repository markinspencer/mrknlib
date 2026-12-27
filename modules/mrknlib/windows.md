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
offset := Vector2.{(get_screen_width() - 800*scale) / 2, (get_screen_height() - 450*scale) / 2};
begin_mode_2d(.{offset = offset, zoom = scale});
draw_text("As large as the window allows", 20, 20, 20, DARKGRAY);
end_mode_2d();
```

`offset` puts the picture in the middle, with the same space on both sides.

## Size and place

| Call | What it does |
| --- | --- |
| `set_window_size(width, height)` | Changes the size of the picture. The top left corner stays. |
| `set_window_min_size(width, height)`, `set_window_max_size(width, height)` | Limits for the player who drags the edge and for `set_window_size`. 0 removes a limit. |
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
- `set_window_size` with a size outside of the limits returns `true` and stops at the
  limit. A new limit changes a window that is too small or too large at once.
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
| `.VSYNC_HINT` | `end_drawing` waits for the monitor, so no picture tears. [On until you turn it off](#run-faster-than-the-monitor). |
| `.WINDOW_HIGHDPI` | Always on. |
| `.INTERLACED_HINT` | Does nothing, as in raylib on Windows. |
| `.MSAA_4X_HINT` | [Smooth edges](#smooth-edges). |
| `.WINDOW_TRANSPARENT` | [The desktop shows through](#see-through-windows). |

| Call | What it does |
| --- | --- |
| `set_window_state(flags)` | Turns flags on while the window is open. |
| `clear_window_state(flags)` | Turns them off. `clear_window_state(.WINDOW_HIDDEN)` shows the window. Without an open window it counts for the next one. |
| `is_window_state(flags)` | True when all of these flags are on now. |
| `is_window_hidden()`, `is_window_ready()` | Whether the window is hidden, and whether it is open. |

A window that you open later starts with the same flags, also with fullscreen if
the last one ended there. `.WINDOW_MINIMIZED` and `.WINDOW_MAXIMIZED` count for one
window only. To open the next window without a flag, take it back first:

```jai
close_window();
clear_window_state(.WINDOW_UNDECORATED);
init_window(800, 450, "With a frame");
```

`is_window_state(.WINDOW_HIGHDPI)` tells whether you asked for the flag, although its
effect is always on. `is_window_state(.WINDOW_UNDECORATED)` is also true while the
window is borderless.

You can take the title bar away and bring it back in any state. The picture has its
old size and place again as soon as the window is no longer maximized, minimized or
fullscreen.

## Smooth edges

Slanted edges look like small steps. With this flag the graphics card takes four samples for each
pixel, so that an edge blends into what is behind it:

```jai
set_config_flags(.MSAA_4X_HINT);
init_window(800, 450, "Smooth edges");
```

- It counts for everything you draw into the window, in 2D and in 3D, with circles, lines and your
  own shaders. The inside of a picture or a letter does not change.
- Render textures keep their steps, as in raylib.
- Whole coordinates lie between two pixels. A line of one pixel then covers half of two rows and
  looks wide and pale. Add 0.5 for one sharp row: `draw_line(Vector2.{10, 20.5}, .{90, 20.5}, WHITE)`.
- A window of 1920 by 1080 needs about 33 MB more graphics memory, and twice that with 3D.
- This needs Vulkan and a graphics card with four samples. Without them the window opens with steps,
  the log says so, and `is_window_state(.MSAA_4X_HINT)` is false.

## See-through windows

With this flag the desktop shows wherever the alpha of your picture is below 255. Together with
`.WINDOW_UNDECORATED` only your drawing is left on the screen:

```jai
set_config_flags(.WINDOW_TRANSPARENT | .WINDOW_UNDECORATED);
init_window(400, 400, "Only the ring");
defer close_window();

while !window_should_close() {
    begin_drawing();
    clear_background(BLANK);
    draw_circle(200, 200, 180, .{190, 33, 55, 128});
    draw_circle_lines(200, 200, 180, MAROON);
    end_drawing();
}
```

- `BLANK` shows only the desktop. An alpha of 128 shows half color and half desktop. Something drawn
  over an opaque shape does not bring the desktop back.
- The empty parts still get the clicks. Add `.WINDOW_MOUSE_PASSTHROUGH` to send all clicks to the
  windows behind.
- Screenshots and `load_image_from_screen` contain no desktop. The empty parts are black there.
- This needs Vulkan and a driver that offers it. Without them the window is solid, the log says so,
  and `is_window_state(.WINDOW_TRANSPARENT)` is false.

## Run faster than the monitor

A window waits for the monitor, usually 60 times per second. To draw as often as the
computer can, turn that off before or after `init_window`:

```jai
clear_window_state(.VSYNC_HINT);
```

`set_window_state(.VSYNC_HINT)` turns it on again. The change counts from the next picture.

- Use this to measure speed or for the shortest delay between a key and the picture. The
  graphics card then works all the time. `set_target_fps` still limits the rate.
- In fullscreen a picture can tear, so that its upper part is older than its lower part.
- This needs Vulkan. On Direct3D 12 the window always waits for the monitor.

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

Calls that change the window return `ok, error`. A wrong argument changes nothing.
If Windows refuses one step of a call, the steps before it stay. A minimized window can
then be restored already, or some of several flags can be on.

| Error | What to do |
| --- | --- |
| `Call init_window() first.` | There is no open window. |
| `Only a window with WINDOW_RESIZABLE can be maximized.` | Add `.WINDOW_RESIZABLE`. In `init_window` this is only a line in the log. |
| `MSAA_4X_HINT, WINDOW_TRANSPARENT and INTERLACED_HINT count for the next init_window() only. Close this window first.` | Call `set_config_flags` or `clear_window_state` between `close_window` and `init_window`. |
| `This graphics card always waits for the monitor. VSYNC_HINT stays on.` | Its driver cannot show pictures faster. |
| `clear_window_state() with VSYNC_HINT needs the Vulkan renderer. ...` | Build with Vulkan, or leave the flag on. |
| `Window width and height must be positive.` | The size is 0 or negative. |
| `The smallest window size cannot exceed the largest.` | Change the other limit first. |
| `The window was hidden while it was maximized or minimized. Show it before moving or resizing it.` | Call `clear_window_state(.WINDOW_HIDDEN)` first. |
| `A window icon needs the format UNCOMPRESSED_R8G8B8A8.` | Convert the image. With several images none is used. |
| `No monitor has this number. Count them with get_monitor_count(), the first is 0.` | Check the number. |
| `Windows did not give the focus to the window.` | The player works in another program. Windows does not allow every program to come to the front. |

## Differences from raylib

- `.VSYNC_HINT` is on until you turn it off. In raylib it is off until you turn it on.
- `clear_window_state` works without an open window, for the next one.
- In a see-through window a shape with alpha 128 shows half of the desktop, in raylib three quarters.
  Over an opaque shape it shows nothing of the desktop. In raylib the desktop shows through again there.
  `clear_background` with alpha 128 shows half of the color, in raylib all of it.
- With `.MSAA_4X_HINT` on an NVIDIA card, light edges and thin lines are a little brighter in raylib.
  Its OpenGL driver mixes the samples in another way.
- Fullscreen keeps the resolution of the monitor.
- `set_window_size` in fullscreen counts for the time after it.
- `maximize_window` without `.WINDOW_RESIZABLE` returns an error instead of doing
  nothing.
- One wrong image refuses the whole call to `set_window_icons`. raylib skips it.
- While a maximized window is minimized, `is_window_maximized()` is `false`, and `true`
  again when it comes back. In raylib it is the other way round.
- `.WINDOW_HIGHDPI` changes nothing. `get_window_scale_dpi` gives the scale of the
  monitor with and without it.
- `enable_event_waiting` needs an open window and lets the first pass run.

See the [window scenario](../../verification/scenarios/window-modes.md), the
[flags scenario](../../verification/scenarios/window-flags.md) and the
[event waiting scenario](../../verification/scenarios/event-waiting.md) for the
checks.
