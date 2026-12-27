# mrknlib

mrknlib is a library for games in Jai on Windows. Its calls follow
[raylib](https://www.raylib.com/cheatsheet/cheatsheet.html). `DrawText` becomes
`draw_text`, `KEY_SPACE` becomes `.SPACE` and `Vector2` stays `Vector2`. It
draws with Vulkan or Direct3D 12.

## Your first program

You need the [compiler, MSVC and the Vulkan SDK](../../README.md#dependencies-and-downloads)
once. After that, every program takes four steps.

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
and type `powershell`. With a portable MSVC folder, type this in any PowerShell
window. Put in the path of your folder.

```powershell
cmd /k "C:\path\to\msvc\setup_x64.bat && powershell"
```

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
| Window and loop | [Timing](timing.md), [other frame loops](frames.md), [host events](events.md), [waiting](wait.md) |
| Input | [Keyboard, mouse and clipboard](input.md), [gamepads](gamepads.md), [touch and gestures](gestures.md), [recording and playback](recording.md) |
| Drawing | [Textures, render textures and effects](textures.md), [text and fonts](fonts.md), [colors](colors.md), [cameras](cameras.md) |
| 3D | [Views, meshes and models](3d.md), [directional light](lighting.md) |
| Math | [Vectors and numbers](vectors.md), [matrices and quaternions](matrices.md), [collisions](collisions.md), [splines](splines.md), [random values](random.md) |
| Images | [Images in memory](pixels.md), [image files](image-files.md), [generating and editing](image-editing.md), [painting](image-painting.md), [textures from files](images.md) |
| Files and data | [File contents](files.md), [paths and directories](paths.md), [compression and checksums](codecs.md), [trace messages](trace.md) |
| Renderers | [Vulkan, Direct3D 12 and shaders](renderers.md) |

## Rules for all calls

- Call mrknlib from one thread, the one that opened the window.
- A call that can fail returns `ok, error`. You can ignore both. `init_window`
  and the `load_` calls also write their error to the log.
- Texts that the library returns are in temporary storage. Call
  `reset_temporary_storage()` once per pass of your loop, as above. Copy a text
  that you want to keep.
- Positions and sizes are window units from the top left corner. X grows to the
  right and Y grows down. Whole numbers and `Vector2` both work.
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
| `get_screen_width()`, `get_screen_height()` | Size in window units. |
| `get_render_width()`, `get_render_height()` | Size in pixels, or the size of the render texture you draw into. |
| `set_target_fps(60)` | Limits the frame rate. 0 removes the limit. |
| `get_frame_time()` | Seconds between the last two frames. |
| `get_time()`, `get_fps()` | Seconds since `init_window` and the frame rate. |

The window keeps its size unless you set `.WINDOW_RESIZABLE`. `.VSYNC_HINT`,
`.WINDOW_ALWAYS_RUN` and `.WINDOW_HIGHDPI` are accepted too. Other flags return
an error for now.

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
the number row is `.ZERO` to `.NINE`. The [input guide](input.md) has the rest.

## Draw a frame

Draw between `begin_drawing()` and `end_drawing()`. Start with
`clear_background(color)`. Later drawings cover earlier ones, and a color with
`a` below 255 lets them show through.

`end_drawing` shows the frame and waits for the target frame rate. A minimized
window shows nothing, but the loop goes on. `frame_stats()` tells how many draw
commands the last frame needed.

[Other frame loops](frames.md) shows `draw_frame` and the explicit
`begin_frame`, for programs that must decide themselves when to present.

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
| `draw_circle_lines(center, radius, color)`, `draw_circle_lines(center, radius, thick, color)` | The edge of a circle. `thick` grows inward. |

The other shapes of raylib follow. The [shapes example](../../examples/shapes.jai)
draws lines and circles.

## Drawing textures

```jai
player := load_texture("assets/player.png");
defer unload_texture(player);

draw_texture(player, 40, 60);
```

| Call | What it does |
| --- | --- |
| `load_texture(file_name)` | Loads a PNG, JPEG or BMP file. |
| `draw_texture(texture, x, y, tint)` | Draws the texture. `tint` is `WHITE` if you leave it out. |
| `draw_texture(texture, position, rotation, scale, tint)` | Turned and scaled. |
| `draw_texture(texture, source, position, tint)` | One part of it, such as a frame of an animation. |
| `draw_texture(texture, source, dest, origin, rotation, tint)` | A part, stretched to `dest` and turned around `origin`. A negative width or height in `source` mirrors it. |
| `unload_texture(texture)` | Frees it. |
| `load_render_texture(width, height)`, `begin_texture_mode(target)`, `end_texture_mode()` | A texture you can draw into. Draw it with `target.texture`. |

Load textures after `init_window`. `texture.width` and `texture.height` are the
size in pixels. The [texture guide](textures.md) covers pixels from memory,
mipmaps, render textures and color effects.

A path starts at the folder you run the program from. The build copies an
`assets` folder beside `main.jai` into `build`. To find it from everywhere, use
`load_texture(package_asset_path("player.png"))`.

## Drawing text

```jai
draw_text("Score 120", 20, 20, 20, DARKBLUE);

font := load_font("assets/title.ttf", 48);
defer unload_font(font);
draw_text(font, "Title", .{20, 60}, 48, 1, MAROON);
```

`measure_text("Score 120", 20)` returns the width, for example to center a text.
`draw_fps(10, 10)` draws the frame rate. The [font guide](fonts.md) has all calls.

## 2D camera

`Camera2D` has raylib's fields `offset`, `target`, `rotation` and `zoom`. The
point `target` of your world appears at `offset` in the window.

```jai
camera := Camera2D.{offset = .{400, 225}, target = player_position, zoom = 2};
screen := get_world_to_screen_2d(enemy_position, camera);
draw_circle(screen, 10 * camera.zoom, RED);
```

`get_screen_to_world_2d(get_mouse_position(), camera)` gives the point of the
world under the mouse. There is no `begin_mode_2d` yet. Move each point yourself
as above. The [camera guide](cameras.md) has the 3D camera too.

## Sound

Sound starts only when you call `init_audio_device()`. The window and audio are
independent, and either can close first. Call all audio procedures on the main
thread.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    if !init_window(320, 180, "Space plays a sound") exit(1);
    defer close_window();
    if !init_audio_device() exit(1);
    defer close_audio_device();
    ping, error := load_sound("ping.wav");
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
| `close_audio_device()` | Stops and frees every sound and closes the output |
| `is_audio_device_ready()` | Whether the output is open |
| `ok, error := set_master_volume(volume)`, `get_master_volume()` | The volume of everything |
| `sound, error := load_sound(file_name)` | Loads a WAV file |
| `alias, error := load_sound_alias(sound)` | A second sound that shares the samples |
| `ok, error := play_sound(sound)` | Plays the sound from its start |
| `ok, error := stop_sound(sound)` | Stops the sound |
| `is_sound_playing(sound)` | Whether samples are still waiting to be mixed |
| `ok, error := set_sound_volume(sound, volume)` | The volume of one sound |
| `is_sound_valid(sound)` | Whether the sound is loaded |
| `ok, error := unload_sound(sound)`, `unload_sound_alias(alias)` | Stops the sound and frees it |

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

The samples stay in memory until the original and all its aliases are
unloaded, in any order. `close_audio_device()` unloads what is left. A sound
from before that stays invalid when you open the device again.

Volumes run from 0 to 1 and start at 1. A volume stays with its sound for later
plays, and an alias has its own. Other numbers return an error and change
nothing. Lower the volumes if sounds that overlap distort.

`sound.frame_count` is the length in samples per channel.
`sound.stream.sample_rate` and `sound.stream.channels` describe the file. The
length in seconds is
`cast(float32) sound.frame_count / sound.stream.sample_rate`.

`init_audio_device`, `load_sound` and `load_sound_alias` also write their error
to the log. Without an output you can keep drawing and try again later. Errors
that contain a file name or a reason from the system are in temporary storage.
Copy them before you reset it.

### WAV files and sample format

Use a little-endian RIFF/WAVE file up to 64 MiB including headers. The
RIFF size must match the file. Supply one PCM `fmt ` chunk of 16 bytes,
or 18 bytes with a zero extension length, before one nonempty `data`
chunk. The decoder skips other chunks. Pad odd-sized chunks by one byte.

Samples must be signed 16-bit PCM at 8,000 to 192,000 Hz, in complete
mono or stereo frames. The decoder divides each sample by 32,768 and
stores it as `float32` at the original rate. Stereo samples alternate
left and right, starting with the left channel.
