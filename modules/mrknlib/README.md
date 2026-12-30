# mrknlib

mrknlib is a library for games in Jai on Windows. Its calls follow
[raylib](https://www.raylib.com/cheatsheet/cheatsheet.html). `DrawText` becomes
`draw_text`, `KEY_SPACE` becomes `.SPACE` and `Vector2` stays `Vector2`. It
draws with Vulkan or Direct3D 12. One table shows
[what is still missing](#what-is-still-missing).

**[Every call on one page](calls.md)** lists the exact signatures, what each call does,
when it fails, what you free and which raylib function it covers.

## Your first program

You need the [compiler, MSVC and the Vulkan SDK](../../README.md#dependencies-and-downloads)
once. Add the folder of `jaic.exe` to `Path` in the environment variables of Windows and save
the folder of the Vulkan SDK there as `VULKAN_SDK`. Then every new window knows them, and every
program takes four steps. You can skip the SDL package and the copy of `vulkan.lib` in that
setup. Only programs that you build with `jaic` itself need them.

**1.** Make a new folder and save this as `main.jai` in it.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "My first window");
    defer close_window();
    set_target_fps(60);

    player := Rectangle.{375, 200, 50, 50};
    while !window_should_close() {
        step := 300 * get_frame_time();
        if is_key_down(.RIGHT) player.x += step;
        if is_key_down(.LEFT)  player.x -= step;
        if is_key_down(.DOWN)  player.y += step;
        if is_key_down(.UP)    player.y -= step;

        begin_drawing();
        clear_background(RAYWHITE);
        draw_text("Move the square with the arrow keys", 20, 20, 20, DARKGRAY);
        draw_rectangle(player, MAROON);
        end_drawing();
        reset_temporary_storage();
    }
}
```

**2.** Open a PowerShell window that knows the MSVC linker. With Visual Studio
or its Build Tools, open **x64 Native Tools Command Prompt** from the Start menu
and type `powershell -ExecutionPolicy Bypass`. With a portable MSVC folder, type this in
any PowerShell window. Put in the path of your folder. Without this step the build stops
with `no linker for x86_64-pc-windows-msvc`.

```powershell
cmd /k "C:\path\to\msvc\setup_x64.bat && powershell -ExecutionPolicy Bypass"
```

`-ExecutionPolicy Bypass` lets this one window run the scripts of the library. If Windows blocks
scripts, it answers `running scripts is disabled on this system` without it.

**3.** Go to your folder and build. Put in the path of your mrknlib folder.

```powershell
cd C:\path\to\your\folder
$library = 'C:\path\to\mrknlib'
& "$library\tools\build-project.ps1" -Source .\main.jai
```

**4.** Run it.

```powershell
.\build\main.exe
```

The build prints many lines. The last one starts with `vulkan package` and names
the finished program. After a change, repeat steps 3 and 4 in the same window.
**Escape** or the close button ends the program.

The `build` folder holds everything the program needs. You can move or copy it.

### Pictures and fonts

Make a folder `assets` beside `main.jai` and put your files in it. Load them
after `init_window`.

```jai
hero := load_texture("assets/hero.png");
font := load_font("assets/title.ttf", 40);
```

Draw them between `clear_background` and `end_drawing`.

```jai
draw_texture(hero, 40, 110);
draw_text(font, "My game", .{40, 55}, 40, 1, DARKBLUE);
```

Run the program from the folder that contains `assets`, as in step 4. If a file
is missing, the program prints the reason and goes on without it. The build also
copies `assets` into `build`. [Text and fonts](fonts.md) · [Textures](textures.md)

### Two games to read and play

[Snake](../../examples/snake.jai) is raylib's Snake in Jai.
[Bricks](../../examples/bricks.jai) is a small Breakout with the mouse, a pause
and three lives. Build them from a folder of your own.

```powershell
& "$library\tools\build-project.ps1" -Source "$library\examples\snake.jai" -OutputDirectory .\snake
.\snake\snake.exe
```

### Direct3D 12

The same program runs on Direct3D 12. Build it into a second folder.

```powershell
& "$library\tools\build-project.ps1" -Source .\main.jai -Backend d3d12 -OutputDirectory .\build-d3d12
.\build-d3d12\main.exe
```

## Guides

| Topic | Guides |
| --- | --- |
| Coming from an older version | [Old and new names](names.md) |
| Window and loop | [Windows, fullscreen and monitors](windows.md), [Timing](timing.md), [other frame loops](frames.md), [host events](events.md), [waiting](wait.md) |
| Input | [Keyboard, mouse and clipboard](input.md), [gamepads](gamepads.md), [touch and gestures](gestures.md), [recording and playback](recording.md) |
| Drawing | [Shapes, outlines and curves](shapes.md), [textures and render textures](textures.md), [text and fonts](fonts.md), [colors](colors.md), [cameras](cameras.md), [clip and blend modes](drawing-modes.md), [own shaders](shaders.md) |
| 3D | [Cubes, balls and other shapes](shapes-3d.md), [views and meshes](3d.md), [models, boxes and billboards](models.md), [playing animations](animation.md), [generated meshes](generated-meshes.md), [light](lighting.md), [skies and reflections](cubemaps.md), [pictures for a headset](stereo.md) |
| Math | [Vectors and numbers](vectors.md), [matrices and quaternions](matrices.md), [collisions](collisions.md), [splines](splines.md), [random values](random.md) |
| Images | [Images in memory](pixels.md), [image files](image-files.md), [generating and editing](image-editing.md), [painting](image-painting.md), [textures from files](images.md) |
| Sound | [Sound](#sound), [music](music.md), [streams, callbacks and effects](audio-streams.md), [waves](waves.md) |
| Files and data | [Characters and strings](strings.md), [file contents](files.md), [paths and directories](paths.md), [compression and checksums](codecs.md), [trace messages](trace.md) |
| Renderers | [Vulkan, Direct3D 12 and shaders](renderers.md) |

## Rules for all calls

- Call mrknlib from one thread, the one that opened the window.
- A call that can fail returns `ok, error`. You can ignore both. `init_window`
  and the calls that load or save a file also
  [print their error](trace.md#messages-of-the-library).
- Texts that the library returns are in temporary storage. Call
  `reset_temporary_storage()` once per pass of your loop, as above. Copy a text
  that you want to keep. [Some calls](strings.md#who-frees-what) return memory that
  you free yourself or parts of your own text.
- Positions and sizes are window units from the top left corner. X grows to the
  right and Y grows down. Whole numbers and `Vector2` both work.
- Whole numbers are `int`, so you can calculate them, as in `column * 32` or
  `it * 40` in a loop. Some results, such as `get_mouse_x()`, are `s32`, which fits
  into an `int`. For fractions take the `Vector2` form, as in
  `draw_rectangle(.{x, y}, .{10, 10}, RED)`, or cut the fraction off with `xx x`.
  A radius is a `float32`. A whole number needs `xx` there, as in `xx (cell / 2)`, and in your own
  `float32` too, as in `pitch = xx get_mouse_x()`.
- Positions and sizes up to 16,777,216 are exact. Larger ones are rounded to
  `float32` while drawing, as in raylib, so an edge can be off. In images lines
  and rectangles take exact numbers up to 32 bits. A pixel of a very long line can
  still be rounded to its neighbor.
- Angles of 2D calls are degrees. Positive angles turn clockwise.
- Colors are `Color.{r, g, b, a}` with values from 0 to 255. Without `a` the
  color is solid. raylib's color names such as `GOLD` and `SKYBLUE` are there.

## Window

| Call | What it does |
| --- | --- |
| `set_config_flags(.WINDOW_RESIZABLE)` | Chooses options before `init_window`. Join several with `\|`. |
| `init_window(width, height, title)` | Opens the window. |
| `window_should_close()` | True after Escape, the close button or a failed `init_window`. |
| `set_exit_key(.NULL)` | Changes the key that closes, here to none. |
| `close_window()` | Closes the window and frees what the library loaded for it. |
| `toggle_fullscreen()` | Covers the monitor, or goes back. |
| `set_window_size(width, height)`, `set_window_title(title)` | Changes the open window. |
| `set_window_monitor(monitor)` | Moves the window to another monitor. The first one is 0. |
| `get_screen_width()`, `get_screen_height()` | Size in window units. |
| `get_render_width()`, `get_render_height()` | Size in pixels, or the size of the render texture you draw into. |
| `set_target_fps(60)` | Limits the frame rate. 0 removes the limit. |
| `get_frame_time()` | Seconds between the last two frames. |
| `get_time()`, `get_fps()` | Seconds on [a clock that keeps running](timing.md#long-times) and the frame rate. |

The window keeps its size unless you set `.WINDOW_RESIZABLE`. The
[window guide](windows.md) lists the other flags and the calls for fullscreen,
monitors and the icon.

## Input

`end_drawing` reads the events. The input then stays the same for one whole pass
of the loop.

| Call | What it does |
| --- | --- |
| `is_key_pressed(.SPACE)` | True for one pass when the key goes down. |
| `is_key_down(.LEFT)`, `is_key_up(.LEFT)` | Whether the key is held. |
| `is_key_released(.SPACE)` | True for one pass when the key goes up. |
| `is_key_pressed_repeat(.BACKSPACE)` | True when a held key repeats. |
| `get_key_pressed()`, `get_char_pressed()` | The next key or typed character. `.NULL` or 0 when there is none left. |
| `is_mouse_button_pressed(.LEFT)`, `is_mouse_button_down(.LEFT)`, `is_mouse_button_released(.LEFT)` | The same for a mouse button. |
| `get_mouse_position()`, `get_mouse_x()`, `get_mouse_y()` | Where the mouse is. |
| `get_mouse_delta()`, `get_mouse_wheel_move()` | Movement since the last pass. |
| `hide_cursor()`, `show_cursor()` | Hides or shows the cursor. |
| `disable_cursor()`, `enable_cursor()` | Locks the mouse for a 3D camera and frees it. |

[KeyboardKey](platform/keys.jai) lists every key. Letters are `.A` to `.Z` and
the number row is `.ZERO` to `.NINE`. The [input guide](input.md) has the rest,
also the clipboard and files that are dropped on the window.

| Call | What it does |
| --- | --- |
| `is_gamepad_button_pressed(0, .RIGHT_FACE_DOWN)` | True for one pass when the lower button of the first gamepad goes down. |
| `get_gamepad_axis_movement(0, .LEFT_X)` | The left stick, from -1 to 1. |
| `get_touch_point_count()`, `get_touch_position(index)` | The fingers on a touch screen. |
| `is_gesture_detected(.TAP)` | Taps, swipes, drags and pinches, also with the mouse. |

[Gamepads](gamepads.md) · [Touch and gestures](gestures.md)

## Draw a frame

Draw between `begin_drawing()` and `end_drawing()`. Start with
`clear_background(color)`. Later drawings cover earlier ones, and a color with
`a` below 255 lets them show through.

`end_drawing` shows the frame and waits for the target frame rate. While the
window is minimized, `end_drawing` waits until something happens. Set
`.WINDOW_ALWAYS_RUN` if your game must go on. `frame_stats()` tells how many draw
commands the last frame needed.

Every begin call needs its end call. If one is missing, for example
`end_mode_2d()`, the frame is not shown and the program prints the reason once.

[Other frame loops](frames.md) shows `draw_frame` and the explicit
`begin_frame`, for programs that must decide themselves when to present,
and `swap_screen_buffer` for a picture in the middle of a frame.

## Drawing shapes

| Call | What it draws |
| --- | --- |
| `draw_pixel(x, y, color)` | One pixel. |
| `draw_line(start_x, start_y, end_x, end_y, color)` | A line one pixel wide. |
| `draw_line(start, end, thick, color)` | A line of any width. |
| `draw_rectangle(x, y, width, height, color)` | A filled rectangle. |
| `draw_rectangle(position, size, color)` | The same with two `Vector2`. |
| `draw_rectangle(rec, color)` | A `Rectangle.{x, y, width, height}`. |
| `draw_rectangle(rec, origin, rotation, color)` | A rectangle turned around `origin`. The point `origin` of the rectangle lands on `rec.x, rec.y`. |
| `draw_circle(center_x, center_y, radius, color)`, `draw_circle(center, radius, color)` | A filled circle. |
| `draw_circle_lines(center, radius, color)`, `draw_circle_lines(center, radius, thick, color)` | The edge of a circle. `thick` grows inward, a negative one outward. |

A rectangle with a negative width and a negative height goes to the left and up from
its position. This one covers the pixels 16 to 39 in both directions:

```jai
draw_rectangle(40, 40, -24, -24, GOLD);
```

If only one of the two is negative, or one is 0, nothing appears.

### More filled shapes

| Call | What it draws |
| --- | --- |
| `draw_triangle(v1, v2, v3, color)` | A triangle. The order of the points does not matter. |
| `draw_triangle_fan(points, color)` | Triangles that all share the first point. |
| `draw_triangle_strip(points, color)` | A band of triangles. Each shares two points with the one before. |
| `draw_poly(center, sides, radius, rotation, color)` | A shape with equal sides, such as a hexagon. |
| `draw_rectangle_rounded(rec, roundness, segments, color)` | A rectangle with round corners. `roundness` runs from 0 to 1. |
| `draw_circle_sector(center, radius, start_angle, end_angle, segments, color)` | A piece of a circle, like a slice of pie. |
| `draw_ring(center, inner_radius, outer_radius, start_angle, end_angle, segments, color)` | A ring or a part of one. |
| `draw_ellipse(center_x, center_y, radius_h, radius_v, color)`, `draw_ellipse(center, radius_h, radius_v, color)` | An ellipse. `radius_h` is half its width, `radius_v` half its height. |
| `draw_triangle_gradient(v1, v2, v3, c1, c2, c3)` | A triangle with a color for each corner. |
| `draw_rectangle_gradient_v(x, y, width, height, top, bottom)` | A rectangle that changes from `top` to `bottom`. |
| `draw_rectangle_gradient_h(x, y, width, height, left, right)` | A rectangle that changes from `left` to `right`. |
| `draw_rectangle_gradient(rec, top_left, bottom_left, bottom_right, top_right)` | A rectangle with a color for each corner. |
| `draw_circle_gradient(center, radius, inner, outer)` | A circle that changes from the middle to the edge. |

Angle 0 points right and angles turn clockwise. `segments` is the number of
straight pieces of a curve. With 0 the curve looks smooth. `points` is an array.

```jai
draw_triangle(.{100, 40}, .{60, 110}, .{140, 110}, MAROON);
draw_circle_sector(.{220, 80}, 40, 30, 330, 0, GOLD);
draw_triangle_fan(.[.{300, 40}, .{340, 80}, .{300, 120}, .{260, 80}], DARKGREEN);
```

### Outlines

Without `thick` a line is one pixel wide. `thick` goes before the color and grows
inward, for example `draw_rectangle_lines(rec, 4, RED)`.

| Call | What it draws |
| --- | --- |
| `draw_rectangle_lines(x, y, width, height, color)`, `draw_rectangle_lines(rec, thick, color)` | The edge of a rectangle. |
| `draw_rectangle_rounded_lines(rec, roundness, segments, color)` | The edge of a rectangle with round corners. |
| `draw_triangle_lines(v1, v2, v3, color)` | The edge of a triangle. |
| `draw_poly_lines(center, sides, radius, rotation, color)` | The edge of a shape with equal sides. |
| `draw_circle_sector_lines(center, radius, start_angle, end_angle, segments, color)` | The edge of a piece of a circle. |
| `draw_ring_lines(center, inner_radius, outer_radius, start_angle, end_angle, segments, color)` | The edges of a ring or of a part of one. |
| `draw_ellipse_lines(center, radius_h, radius_v, color)` | The edge of an ellipse. |

### Curves and dashed lines

| Call | What it draws |
| --- | --- |
| `draw_line_strip(points, color)` | Lines from point to point. |
| `draw_line_dashed(start, end, dash_size, space_size, color)` | A dashed line. |
| `draw_line_bezier(start, end, thick, color)` | A soft curve between two points. |
| `draw_spline_catmull_rom(points, thick, color)` | A curve through many points. There are four more kinds of splines. |

The [shape guide](shapes.md) has every form of these calls, and the
[shape gallery](../../examples/shape_gallery.jai) shows them. You can also
[fill shapes with a texture](drawing-modes.md#fill-shapes-with-a-texture).

## Drawing textures

```jai
player := load_texture("assets/player.png");
defer unload_texture(player);

draw_texture(player, 40, 60);
```

| Call | What it does |
| --- | --- |
| `load_texture(file_name)` | Loads a PNG, JPEG, BMP, GIF, TGA, QOI or another [supported file](images.md). |
| `draw_texture(texture, x, y, tint)` | Draws the texture. `tint` is `WHITE` if you leave it out. |
| `draw_texture(texture, position, rotation, scale, tint)` | Scaled and turned around its top left corner, which stays at `position`. |
| `draw_texture(texture, source, position, tint)` | One part of it, such as a frame of an animation. |
| `draw_texture(texture, source, dest, origin, rotation, tint)` | A part, stretched to `dest` and turned around `origin`. A negative width or height in `source` mirrors it. |
| `unload_texture(texture)` | Frees it. |
| `load_render_texture(width, height)`, `begin_texture_mode(target)`, `end_texture_mode()` | A texture you can draw into. Draw it with `target.texture`. |
| `load_texture_from_image(image)` | Makes a texture [from an image](textures.md#from-an-image) in memory. |
| `load_image_from_texture(texture)` | [Reads the pixels](textures.md#read-a-texture-back) of a texture. |
| `update_texture(texture, pixels)` | [New pixels](textures.md#change-the-pixels) for a loaded texture. |
| `set_texture_filter(texture, .BILINEAR)` | [Smooth](textures.md#filter) instead of sharp pixels. |
| `set_texture_wrap(texture, .REPEAT)` | What appears [beyond the edges](textures.md#wrap). |
| `draw_texture_npatch(texture, info, dest, origin, rotation, tint)` | A button or a frame of any size [with sharp borders](textures.md#frames-and-buttons-of-any-size). |
| `take_screenshot("screenshot.png")`, `load_image_from_screen()` | [Saves or reads](textures.md#take-a-screenshot) what the window shows. |

Load textures after `init_window`. `texture.width` and `texture.height` are the
size in pixels. A render texture keeps its picture, so you can
[paint a little more in every frame](textures.md#render-textures). The
[texture guide](textures.md) has the rest.

A path starts at the folder you run the program from. The build copies an
`assets` folder beside `main.jai` into `build`. To find it from everywhere, use
`load_texture(package_asset_path("player.png"))`.

### Images

An image is a picture in memory that you can change pixel by pixel. It needs no
window until you make a texture from it.

```jai
image, error := gen_image_gradient_linear(256, 256, 0, SKYBLUE, DARKBLUE);
image_draw_circle(*image, 180, 70, 30, GOLD);
sky := load_texture_from_image(image);
unload_image(image);
```

`load_image` reads a picture from a file and `export_image` saves one. Guides:
[images in memory](pixels.md), [files](image-files.md),
[editing](image-editing.md), [painting](image-painting.md).

## Drawing text

```jai
draw_text("Score 120", 20, 20, 20, DARKBLUE);

font := load_font("assets/title.ttf", 48);
defer unload_font(font);
draw_text(font, "Title", .{20, 60}, 48, 1, MAROON);
```

`measure_text("Score 120", 20)` returns the width, for example to center a text.
`draw_fps(10, 10)` draws the frame rate. `set_texture_filter(font.texture, .BILINEAR)`
makes enlarged text smooth. The [font guide](fonts.md) has all calls. It also shows
fonts from pictures and FNT files, and how to load only some characters.

## 2D camera

A camera shows a part of a larger world. Everything between `begin_mode_2d` and
`end_mode_2d` is drawn in the coordinates of that world.

```jai
camera := Camera2D.{offset = .{400, 225}, target = player, zoom = 2};

begin_mode_2d(camera);
draw_rectangle(0, 120, 1000, 20, DARKGREEN);
draw_circle(player, 20, MAROON);
end_mode_2d();
draw_text("Score 0", 10, 10, 20, BLACK);
```

The point `target` of the world appears at `offset` in the window, here in the
middle of 800 by 450. Set `target` to your player in every pass and the world
moves past. `zoom` 2 draws everything twice as large, and `rotation` turns it
clockwise in degrees. The score is drawn after `end_mode_2d`, so it stays in its
corner.

`get_screen_to_world_2d(get_mouse_position(), camera)` gives the point of the
world under the mouse. The [camera guide](cameras.md) has a complete program and
the 3D camera. The [camera example](../../examples/camera.jai) moves and zooms.

## Clip and blend modes

`begin_scissor_mode(x, y, width, height)` draws only inside a rectangle, for
example in a list that scrolls. `begin_blend_mode(.ADDITIVE)` lets lights and
sparks shine through each other. The [drawing modes](drawing-modes.md) guide
shows them.

## Sound

Sound starts only when you call `init_audio_device()`. The window and audio are
independent, and either can close first.

Put a sound `ping.wav` into the folder `assets` beside `main.jai`. You can also
[make a sound](waves.md#make-a-wave) in your program.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    if !init_window(320, 180, "Space plays a sound") exit(1);
    defer close_window();
    if !init_audio_device() exit(1);
    defer close_audio_device();
    ping, error := load_sound("assets/ping.wav");
    if error exit(1);
    set_sound_volume(ping, 0.5);

    while !window_should_close() {
        if is_key_pressed(.SPACE) play_sound(ping);
        begin_drawing();
        clear_background(RAYWHITE);
        end_drawing();
        reset_temporary_storage();
    }
}
```

| Call | What it does |
| --- | --- |
| `ok, error := init_audio_device()` | Opens the default output |
| `close_audio_device()` | Stops and frees every sound, music and stream and closes the output |
| `is_audio_device_ready()` | Whether the output is open |
| `ok, error := set_master_volume(volume)`, `get_master_volume()` | The volume of everything |
| `sound, error := load_sound(file_name)` | Loads a WAV, OGG, MP3, QOA or FLAC file |
| `sound, error := load_sound_from_wave(wave)` | Makes a sound of a [wave](waves.md) |
| `ok, error := update_sound(sound, data, frame_count)` | [Replaces the samples](waves.md#play-a-wave) |
| `alias, error := load_sound_alias(sound)` | A second sound that shares the samples |
| `ok, error := play_sound(sound)` | Plays the sound from its start |
| `ok, error := stop_sound(sound)` | Stops the sound |
| `ok, error := pause_sound(sound)`, `resume_sound(sound)` | [Pauses the sound](audio-streams.md#pause-pitch-and-pan) and goes on from the same place |
| `is_sound_playing(sound)` | Whether the sound plays. It does not during a pause. |
| `ok, error := set_sound_volume(sound, volume)` | The volume of one sound |
| `ok, error := set_sound_pitch(sound, pitch)` | 2 is an octave higher and twice as fast, 0.5 an octave lower |
| `ok, error := set_sound_pan(sound, pan)` | -1 is left, 0 the middle and 1 right |
| `is_sound_valid(sound)` | Whether the sound is loaded |
| `ok, error := unload_sound(sound)`, `unload_sound_alias(alias)` | Stops the sound and frees it |

For long pieces use [music](music.md). It is decoded while it plays, from WAV, OGG, MP3, QOA, FLAC,
XM or MOD files.

The guide to [streams, callbacks and effects](audio-streams.md) shows how to play samples that your
program computes, and how to change a sound with your own code.

### Playback and volume

Playing a sound that is still running starts it over, as in raylib. For
shots that overlap, load a few aliases once and play them in turn.

```jai
shots: [4] Sound;
for * shots it.* = load_sound_alias(shot);
next: s64;

play_sound(shots[next]);
next = (next + 1) % shots.count;
```

You can stop a loaded sound or give it a valid volume even while it is silent.
`stop_sound` and `set_sound_volume` return `true` then too. To switch a sound on and off
with one key, ask whether it plays:

```jai
if is_key_pressed(.M) {
    if is_sound_playing(alarm) stop_sound(alarm);
    else play_sound(alarm);
}
```

The samples stay in memory until the original and all its aliases are
unloaded, in any order. `close_audio_device()` unloads what is left. A sound
from before that stays invalid when you open the device again.

Volumes run from 0 to 1 and start at 1. A volume stays with its sound for later
plays, and an alias has its own. Other numbers return an error and change
nothing. If many sounds overlap, [the sum can get too loud](audio-streams.md#when-it-gets-too-loud).

`sound.frame_count` is the length in samples per channel.
`sound.stream.sample_rate` and `sound.stream.channels` describe the file. The
length in seconds is
`cast(float32) sound.frame_count / sound.stream.sample_rate`. All three numbers are
`u32`. Make them `s64` before you subtract, as in
`cast(s64) long.frame_count - short.frame_count`, because a `u32` cannot be negative.

`init_audio_device` and the calls that load a sound also print their error.
Without an output you can keep drawing and try again later. Errors
that contain a file name or a reason from the system are in temporary storage.
Copy them before you reset it.

### Sound files

`load_sound` reads [WAV, OGG, MP3, QOA and FLAC files](waves.md#load-a-file) with up
to 8 channels and any rate. A sound keeps its samples as `float32` with the rate and the
channels of the file. A damaged file gives an error
[if the damage can be found](waves.md#damaged-and-cut-files).

To change, save or make a sound, use a [wave](waves.md). It needs no open device.

## What is still missing

| Part | Not there yet |
| --- | --- |
| Shaders | Textures of other kinds than `sampler2D` and `samplerCube` |
