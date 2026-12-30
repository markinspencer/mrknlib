# Every call on one page

This page lists every public call, type and constant of mrknlib, in the order of
[raylib's cheat sheet](https://www.raylib.com/cheatsheet/cheatsheet.html). The
[guides](README.md#guides) explain them with examples.

- You know the raylib function? Search this page for its name, such as `DrawTextEx`.
  If it is not here, it is still missing. The
  [feature tracker](../../brain/Plans/Parity.md) says for which release it is planned.
- You know the name from an older version? See [old and new names](names.md).

**Go to:** [Who frees what](#who-frees-what) · [Window](#window) · [Monitors](#monitors) ·
[Cursor](#cursor) · [Drawing](#drawing) · [Modes](#modes) · [Shaders](#shaders) · [Screen
space](#screen-space) · [Timing](#timing) · [Random numbers](#random-numbers) · [Log](#log)
· [Files](#files) · [Codecs](#codecs) · [Recordings](#recordings) · [Keyboard](#keyboard) ·
[Gamepad](#gamepad) · [Mouse](#mouse) · [Touch](#touch) · [Gestures](#gestures) ·
[Cameras](#cameras) · [Shapes](#shapes) · [2D collisions](#2d-collisions) ·
[Images](#images) · [Textures](#textures) · [Colors and pixels](#colors-and-pixels) ·
[Text](#text) · [Characters and strings](#characters-and-strings) · [3D
shapes](#3d-shapes) · [Meshes](#meshes) · [Materials](#materials) ·
[Models](#models) · [Animations](#animations) · [3D collisions](#3d-collisions) ·
[Sound](#sound) · [Music](#music) · [Audio streams](#audio-streams) · [Waves](#waves) · [Vectors and numbers](#vectors-and-numbers) · [Matrices](#matrices) ·
[Quaternions](#quaternions) · [2D transforms](#2d-transforms) · [From the Math module of
Jai](#from-the-math-module-of-jai) · [What Jai already has](#what-jai-already-has) · [Calls
in modules of their own](#calls-in-modules-of-their-own) · [Types](#types) ·
[Callbacks](#callbacks) · [Enums](#enums) · [Constants](#constants)

## How to read a row

The first column is the exact signature. A call with several signatures has one row for
each. You can leave out a parameter with `=` or `:=`. The last column names the raylib
functions that it covers.

These rules hold unless a row says something else.

- `-> bool, string` gives `true` and `""`, or `false` and the reason. You can ignore both
  results.
- **The reason decides.** If it is empty, the call worked. A `bool` can also be an answer:
  `is_file_hidden` gives `false` and an empty reason for a file that is not hidden.
- After an error, do not use or free the value beside the reason. Most of the time it is
  empty.
- A call that fails changes nothing and draws nothing. The frame goes on. A row says when
  a failed call changes something.
- After a serious error of the graphics card, such as a lost one, all textures, meshes and
  shaders are gone. [Load them again](textures.md#load-or-create).
- A shape that is outside of the picture or has the size 0 is no error.
- Calls that open the window or the sound, that load or save a file, or that make a
  texture or a shader also [print the reason](trace.md#messages-of-the-library).
- Call mrknlib from one thread, the one that opened the window.
- [Units, colors and whole numbers](README.md#rules-for-all-calls) are in the README.

A bold word at the end of a row names something that must be there first. Without it the
call fails.

| Word | The call needs |
| --- | --- |
| **Window** | An open window, from `init_window` |
| **Frame** | An open frame, from `begin_drawing`, or an open render texture, from `begin_texture_mode` |
| **2D** | The same as **Frame**, outside of `begin_mode_3d`. |
| **3D** | An open 3D view, from `begin_mode_3d` |
| **Sound** | The open output for sound, from `init_audio_device` |

## Who frees what

What you load, make or copy is yours if the call worked. Free it with the call in its row,
once. After an error there is nothing to free, unless the row says so.

| What you got | Free it with | `close_window` frees it too |
| --- | --- | --- |
| `Image` | `unload_image` | No |
| `Texture2D`, `TextureCubemap` | `unload_texture` | Yes |
| `RenderTexture2D` | `unload_render_texture` | Yes |
| `Shader` | `unload_shader` | Yes |
| `Mesh` | `unload_mesh` | Yes |
| `Material` | `unload_material` | Yes |
| `Model` | `unload_model` | Yes |
| `[] ModelAnimation` | `unload_model_animations` | Yes |
| `Font` | `unload_font` | No, but the texture of [a font of your own](fonts.md#fill-a-font-yourself) |
| `Sound` | `unload_sound`, `unload_sound_alias` | No, `close_audio_device` does |
| `Music` | `unload_music_stream` | No, `close_audio_device` does |
| `AudioStream` | `unload_audio_stream` | No, `close_audio_device` does |
| `Wave` | `unload_wave` | No |
| `AutomationEventList` | `unload_automation_event_list` | No |
| A list of paths | `unload_directory_files` | No |
| `[] GlyphInfo` | `unload_font_data` | No |
| Another list, such as `[] u8`, `[] Color` or `[] Rectangle` | `array_free` | No |
| A text, if the row says so | `free` | No |

- Every other text is in temporary storage, also the reason of an error. Copy it before
  `reset_temporary_storage()` if you want to keep it.
- What has an `id` can be freed only once. A second time gives `false` and does no harm.
  Free an image, a wave, a list and a text only once.
- A copy of a value is not a second picture or sound. When you free one, all copies are gone.

## Window

Guide: [Windows](windows.md), [renderers](renderers.md). Without a window every size and
place is 0, and every question about the window gives `false`. Only `window_should_close`
gives `true`.

| Call | What it does | raylib |
| --- | --- | --- |
| `init_window :: (width: int, height: int, title: string) -> bool, string` | Opens the window. Fails if a window is already open, a size is 0 or less, the title contains a zero byte, another SDL window is in use, or Windows or the renderer refuses the window. A window that is already open stays. The renderer can wait with the graphics card until the first call that needs it. If the card does not fit, that call gives the reason, often the first `end_drawing`. [`renderer_info().active`](renderers.md#renderer-information) tells whether the card is in use. | `InitWindow` |
| `close_window :: ()` | Closes the window and [frees what belongs to it](#who-frees-what). An open frame is thrown away. Without a window it only frees materials and animations. If the driver cannot confirm that its work is done, [the window stays](renderers.md#errors-while-closing) and you can call it again. | `CloseWindow` |
| `window_should_close :: () -> bool` | `true` after the close button or the exit key, and without a window. It stays `true`. | `WindowShouldClose` |
| `is_window_ready :: () -> bool` | Whether the window is open. | `IsWindowReady` |
| `is_window_fullscreen :: () -> bool` | Whether the window is in fullscreen mode. | `IsWindowFullscreen` |
| `is_window_hidden :: () -> bool` | Whether the window is hidden. | `IsWindowHidden` |
| `is_window_minimized :: () -> bool` | Whether the window is minimized. | `IsWindowMinimized` |
| `is_window_maximized :: () -> bool` | Whether the window is maximized. | `IsWindowMaximized` |
| `is_window_focused :: () -> bool` | Whether the window gets the keys. | `IsWindowFocused` |
| `is_window_resized :: () -> bool` | Whether the size of the window changed since the last frame. | `IsWindowResized` |
| `is_window_state :: (flag: ConfigFlags) -> bool` | Whether the window has all of these flags. `false` without a window. | `IsWindowState` |
| `set_config_flags :: (flags: ConfigFlags)` | Chooses flags for the next `init_window`. It adds to the flags that are on. `.WINDOW_MINIMIZED` and `.WINDOW_MAXIMIZED` count only once, so set them again if `init_window` fails. At the start only `.VSYNC_HINT` is on. | `SetConfigFlags` |
| `set_window_state :: (flags: ConfigFlags) -> bool, string` | Turns flags on in the open window. Fails for `.MSAA_4X_HINT`, `.WINDOW_TRANSPARENT` and `.INTERLACED_HINT`, which count only at the start, and for `.WINDOW_MAXIMIZED` without `.WINDOW_RESIZABLE`. If Windows refuses one flag, the others can be on already. **Window** | `SetWindowState` |
| `clear_window_state :: (flags: ConfigFlags) -> bool, string` | Turns flags off. Without a window it turns them off for the next one. The three flags that count only at the start cannot be turned off in an open window. `.VSYNC_HINT` cannot be turned off on every graphics card. If Windows refuses one flag, the others can be off already. | `ClearWindowState` |
| `toggle_fullscreen :: () -> bool, string` | Enters or leaves fullscreen mode. A minimized window is restored first. If Windows refuses, the window can have left the mode without its old size and place. **Window** | `ToggleFullscreen` |
| `toggle_borderless_windowed :: () -> bool, string` | Covers the monitor with a window without a frame, or goes back. A minimized window is restored first. If Windows refuses, the window can have left the mode without its old size and place. **Window** | `ToggleBorderlessWindowed` |
| `maximize_window :: () -> bool, string` | Maximizes the window. Needs `.WINDOW_RESIZABLE`. In fullscreen mode it counts for the time after it. **Window** | `MaximizeWindow` |
| `minimize_window :: () -> bool, string` | Minimizes the window. **Window** | `MinimizeWindow` |
| `restore_window :: () -> bool, string` | Ends the minimized or maximized state. **Window** | `RestoreWindow` |
| `set_window_icon :: (image: Image) -> bool, string` | Copies an image as the icon. It needs the format `.UNCOMPRESSED_R8G8B8A8`. `.{}` brings back the usual icon. **Window** | `SetWindowIcon` |
| `set_window_icons :: (images: [] Image) -> bool, string` | Copies images in several sizes. Windows gets the ones that fit best. One wrong image refuses all. An empty list brings back the usual icon. **Window** | `SetWindowIcons` |
| `set_window_title :: (title: string) -> bool, string` | Changes the title. Fails for a zero byte. **Window** | `SetWindowTitle` |
| `set_window_position :: (x: int, y: int) -> bool, string` | Moves the window on the desktop. In fullscreen mode the place counts for the time after it. A maximized or minimized window is restored first, also if Windows then refuses the place. If the window is hidden too, the call fails and changes nothing. Show it first. **Window** | `SetWindowPosition` |
| `set_window_monitor :: (monitor: int) -> bool, string` | Moves the window to a monitor. Fails for an unknown number. A maximized or minimized window is restored first, also if Windows then refuses the place. If the window is hidden too, the call fails and changes nothing. Show it first. **Window** | `SetWindowMonitor` |
| `set_window_min_size :: (width: int, height: int) -> bool, string` | Sets the smallest size. A smaller window grows at once. 0 removes the limit. Fails for a negative number and for more than the largest size. **Window** | `SetWindowMinSize` |
| `set_window_max_size :: (width: int, height: int) -> bool, string` | Sets the largest size. A larger window shrinks at once. 0 removes the limit. Fails for a negative number and for less than the smallest size. **Window** | `SetWindowMaxSize` |
| `set_window_size :: (width: int, height: int) -> bool, string` | Changes the size. Both numbers must be greater than 0. The window stays inside [its limits](windows.md#size-and-place), and that is no error. In fullscreen mode the size counts for the time after it. A maximized or minimized window is restored first, also if Windows then refuses the size. If it is hidden too, the call fails. **Window** | `SetWindowSize` |
| `set_window_opacity :: (opacity: float32) -> bool, string` | Makes the whole window see-through, from 0 to 1. Other numbers count as the nearest. **Window** | `SetWindowOpacity` |
| `set_window_focused :: () -> bool, string` | Asks for the focus. Fails if Windows does not give it. The window can still have come to the front. **Window** | `SetWindowFocused` |
| `get_window_handle :: () -> *void` | The `HWND` of Windows. `null` without a window. It belongs to the library. | `GetWindowHandle` |
| `get_screen_width :: () -> s32` | Width of the window. A minimized window keeps its last size. | `GetScreenWidth` |
| `get_screen_height :: () -> s32` | Height of the window. A minimized window keeps its last size. | `GetScreenHeight` |
| `get_render_width :: () -> s32` | Width in pixels of the window, or of the render texture that you draw into. | `GetRenderWidth` |
| `get_render_height :: () -> s32` | Height in pixels of the window, or of the render texture that you draw into. | `GetRenderHeight` |
| `get_window_position :: () -> Vector2` | Place of the window on the desktop. | `GetWindowPosition` |
| `get_window_scale_dpi :: () -> Vector2` | How much Windows enlarges the window, for example 1.5. `.{1, 1}` without a window. | `GetWindowScaleDPI` |
| `set_clipboard_text :: (text: string) -> bool, string` | Puts a text into the clipboard. Fails for a zero byte and while another program holds the clipboard. **Window** | `SetClipboardText` |
| `get_clipboard_text :: () -> string, string` | A copy of the text in the clipboard. Free it with `free`. Without text, or while another program holds the clipboard, you get an empty text and no error. **Window** | `GetClipboardText` |
| `get_clipboard_image :: () -> Image, error: string` | A copy of the picture in the clipboard. Free it with `unload_image`. Fails if there is no picture. **Window** | `GetClipboardImage` |
| `enable_event_waiting :: () -> bool, string` | `end_drawing` then waits for the next event, which saves power. Fails if your program [reads the events itself](events.md). **Window** | `EnableEventWaiting` |
| `disable_event_waiting :: ()` | `end_drawing` does not wait any more. | `DisableEventWaiting` |
| `open_url :: (url: string) -> bool, string` | Opens a web or mail address. It must start with `http://`, `https://` or `mailto:`. Fails for spaces and double quotes. Needs no window. | `OpenURL` |
| `init_window_for_host_events :: (width: int, height: int, title: string) -> bool, string` | As `init_window`, for a program that [reads the SDL events itself](events.md). | Not in raylib |
| `renderer_info :: () -> RendererInfo` | Names the renderer, the graphics card and the size of the picture. `active` is `false` until the first frame. | Not in raylib |
| `renderer_description :: (info: RendererInfo) -> string` | One line about the renderer, for a log or a title. The text is in temporary storage. | Not in raylib |

## Monitors

Guide: [Windows](windows.md). Monitors have the numbers from 0 up. An unknown number, and
every number without a window, gives 0 or an empty text.

| Call | What it does | raylib |
| --- | --- | --- |
| `get_monitor_count :: () -> s32` | How many monitors there are. 0 without a window. | `GetMonitorCount` |
| `get_current_monitor :: () -> s32` | Number of the monitor that shows the window. 0 without a window. | `GetCurrentMonitor` |
| `get_monitor_position :: (monitor: int) -> Vector2` | Place of a monitor on the desktop. | `GetMonitorPosition` |
| `get_monitor_width :: (monitor: int) -> s32` | Width of a monitor in pixels. | `GetMonitorWidth` |
| `get_monitor_height :: (monitor: int) -> s32` | Height of a monitor in pixels. | `GetMonitorHeight` |
| `get_monitor_physical_width :: (monitor: int) -> s32` | Width of a monitor in millimeters. | `GetMonitorPhysicalWidth` |
| `get_monitor_physical_height :: (monitor: int) -> s32` | Height of a monitor in millimeters. | `GetMonitorPhysicalHeight` |
| `get_monitor_refresh_rate :: (monitor: int) -> s32` | Pictures per second of a monitor. | `GetMonitorRefreshRate` |
| `get_monitor_name :: (monitor: int) -> string` | Name of a monitor. The text is in temporary storage. | `GetMonitorName` |

## Cursor

Guide: [Input](input.md#cursor).

| Call | What it does | raylib |
| --- | --- | --- |
| `show_cursor :: () -> bool, string` | Shows the cursor again after `hide_cursor`. After `disable_cursor` it stays hidden, so call `enable_cursor` then. **Window** | `ShowCursor` |
| `hide_cursor :: () -> bool, string` | Hides the cursor over the window. **Window** | `HideCursor` |
| `is_cursor_hidden :: () -> bool` | Whether the cursor is hidden or held. | `IsCursorHidden` |
| `enable_cursor :: () -> bool, string` | Frees the cursor, shows it and puts it in the middle of the window. If Windows refuses, the cursor is in the middle already and can be free but hidden. **Window** | `EnableCursor` |
| `disable_cursor :: () -> bool, string` | Hides the cursor and holds it in the window, for example to look around in 3D. Read `get_mouse_delta` then. If Windows refuses, the cursor is in the middle of the window already. **Window** | `DisableCursor` |
| `is_cursor_on_screen :: () -> bool` | Whether the mouse is over the window. | `IsCursorOnScreen` |

## Drawing

Guide: [Frame loops](frames.md).

| Call | What it does | raylib |
| --- | --- | --- |
| `clear_background :: (color: Color) -> bool, string` | Fills the window or the render texture with one color. A clip limits it. A camera, a blend mode and a shader do not change it. Fails in a 3D view. **Frame** | `ClearBackground` |
| `begin_drawing :: () -> bool, string` | Opens a frame. Fails while another frame or a render texture is open. **Window** | `BeginDrawing` |
| `end_drawing :: () -> bool, string` | Shows the frame, waits for `set_target_fps`, and reads the events. If a camera, a mode, a render texture or a 3D view is still open, or if the graphics card fails, you get the reason and the frame is thrown away, also what you drew into render textures. Drawings stay in a render texture if a [change or reading of a texture](textures.md#render-textures) carried them out before the error. Without `begin_drawing` it fails and still reads the events. A minimized window shows nothing and that is no error. **Window** | `EndDrawing` |
| `begin_frame :: (background: Color, rectangle_batch_limit: int = 0) -> FrameOwner, string` | Opens a frame that belongs to the variable you get. `status` is `.READY`, `.SKIPPED` while the window is minimized, or `.FAILED`. `rectangle_batch_limit` is the most rectangles in one draw call, 0 means no limit. This way does not read the events, call `poll_input_events`. If the graphics card fails while the window is minimized, what you drew into render textures is thrown away. **Window** | Not in raylib |
| `end_frame :: (owner: FrameOwner) -> bool, error: string, presented: bool` | Shows the frame of this owner. `presented` tells whether the window shows it. If a mode is still open or the graphics card fails, the frame is thrown away. An owner works once, also if the call fails. | Not in raylib |
| `cancel_frame :: (owner: FrameOwner) -> bool, string` | Throws the frame of this owner away. An owner works once, a second time fails. | Not in raylib |
| `draw_frame :: (background: Color, body: Code) -> LoopFrameStatus, string #expand` | Runs one pass of a loop: reads the events, opens a frame, runs your code and shows it. You get `.PRESENTED`, `.CLOSED` when the window should close, `.FAILED` with the reason, or `.SKIPPED` when the window showed nothing. While it is minimized your code does not run. If a mode is still open or the graphics card fails, the frame is thrown away. Fails between `begin_poll` and `end_poll`. **Window** | Not in raylib |
| `frame_stats :: () -> FrameStats` | Counts of the last frame: how often `draw_rectangle` was called and how many draw calls the graphics card got. | Not in raylib |

## Modes

Guide: [Cameras](cameras.md), [drawing modes](drawing-modes.md), [render
textures](textures.md#render-textures). Each mode ends with its own call. A call that ends a
mode fails if the mode is not open. The 3D view is in [3D shapes](#3d-shapes), and the calls for
[both eyes of a headset](stereo.md) have a guide of their own.

| Call | What it does | raylib |
| --- | --- | --- |
| `begin_mode_2d :: (camera: Camera2D) -> bool, string` | Draws through a camera. Fails inside another 2D camera or a 3D view, and for numbers that are not finite. **Frame** | `BeginMode2D` |
| `end_mode_2d :: () -> bool, string` | Ends the camera. | `EndMode2D` |
| `begin_texture_mode :: (target: RenderTexture2D) -> bool, string` | Draws into a render texture instead of the window, also before `begin_drawing`. Fails for an unloaded one, inside another one, in a 3D view, and if it is the texture of `set_shapes_texture`. It keeps its contents until you call `clear_background`. **Window** | `BeginTextureMode` |
| `end_texture_mode :: () -> bool, string` | Ends drawing into the render texture. Fails if a camera, a mode or a 3D view that you began in it is still open. | `EndTextureMode` |
| `begin_shader_mode :: (shader: Shader) -> bool, string` | Draws 2D and 3D shapes, textures and texts with your shader. Meshes use the shader of their material. A second call replaces the shader. With an unloaded shader you get an error, and no shader is active. Fails inside `begin_effect`. **Frame** | `BeginShaderMode` |
| `end_shader_mode :: () -> bool, string` | Ends your shader. | `EndShaderMode` |
| `begin_blend_mode :: (mode: BlendMode) -> bool, string` | Changes how colors mix with what is there. Fails inside another blend mode. `.CUSTOM` needs `set_blend_factors` first and `.CUSTOM_SEPARATE` needs `set_blend_factors_separate`. **Frame** | `BeginBlendMode` |
| `end_blend_mode :: () -> bool, string` | Goes back to `.ALPHA`. | `EndBlendMode` |
| `begin_scissor_mode :: (x: int, y: int, width: int, height: int) -> bool, string` | Draws only inside a rectangle of the window or the render texture. A camera does not move it. Fails inside another clip and for a negative size. **Frame** | `BeginScissorMode` |
| `end_scissor_mode :: () -> bool, string` | Ends the clip. | `EndScissorMode` |
| `load_vr_stereo_config :: (device: VrDeviceInfo) -> VrStereoConfig, string` | Calculates how each eye sees a scene in this headset. Nothing to free. An empty value and a reason if the resolution, the screen size or the distance to the screen is not positive, or if the other numbers give no picture. | `LoadVrStereoConfig` |
| `unload_vr_stereo_config :: (config: VrStereoConfig) -> bool, string` | Does nothing and returns `true`. | `UnloadVrStereoConfig` |
| `begin_vr_stereo_mode :: (config: VrStereoConfig) -> bool, string` | Draws everything twice, into the left half for the left eye and into the right half for the right eye. Fails inside a 3D view, twice in a row and for a config with numbers that are not finite. A render texture that you open afterwards starts without it. **Frame** | `BeginVrStereoMode` |
| `end_vr_stereo_mode :: () -> bool, string` | Ends the drawing for both eyes. Fails in an open 3D view. | `EndVrStereoMode` |
| `set_blend_factors :: (source: BlendFactor, destination: BlendFactor, equation: BlendEquation) -> bool, string` | Chooses the numbers of `.CUSTOM`. They stay until you change them or close the window. Fails for values that the enums do not have. | `rlSetBlendFactors` from rlgl.h |
| `set_blend_factors_separate :: (source_rgb: BlendFactor, destination_rgb: BlendFactor, source_alpha: BlendFactor, destination_alpha: BlendFactor, equation_rgb: BlendEquation, equation_alpha: BlendEquation) -> bool, string` | Chooses the numbers of `.CUSTOM_SEPARATE`, for the colors and for the alpha. They stay until you change them or close the window. Fails for values that the enums do not have. | `rlSetBlendFactorsSeparate` from rlgl.h |

## Shaders

Guide: [Your own shaders](shaders.md). [Direct3D 12](shaders.md#direct3d-12) refuses a few
shaders that work on Vulkan. The [files that a shader needs](shaders.md#give-your-program-to-others) must
lie beside the program. `tools/build-project.ps1` copies them there.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_shader :: (vs_file_name: string, fs_file_name: string) -> Shader, string` | Loads a vertex stage and a fragment stage from GLSL files. An empty name takes raylib's own stage. After an error the shader has the `id` 0 and all its `locs` are -1. Free it with `unload_shader`. **Window** | `LoadShader` |
| `load_shader_from_memory :: (vs_code: string, fs_code: string) -> Shader, string` | Loads a vertex stage and a fragment stage from two GLSL texts. An empty text takes raylib's own stage. After an error the shader has the `id` 0 and all its `locs` are -1. Free it with `unload_shader`. **Window** | `LoadShaderFromMemory` |
| `is_shader_valid :: (shader: Shader) -> bool` | Whether the shader is loaded. | `IsShaderValid` |
| `get_shader_location :: (shader: Shader, uniform_name: string) -> s32, string` | Number of a uniform, for the calls below. -1 and a reason if the shader does not use it. | `GetShaderLocation` |
| `get_shader_location_attrib :: (shader: Shader, attrib_name: string) -> s32, string` | Number of an input of the vertex stage. -1 and a reason if the shader does not read it. | `GetShaderLocationAttrib` |
| `set_shader_value :: (shader: Shader, loc_index: int, value: $T) -> bool, string` | Sets a uniform to a number, a vector, or an array of 2 to 4 numbers. The type must be the one in the shader: `float32`, `s32` or `u32`. A plain whole number counts as `s32`. Fails for the location -1. | `SetShaderValue` |
| `set_shader_value :: (shader: Shader, loc_index: int, value: *void, uniform_type: ShaderUniformDataType) -> bool, string` | Sets a uniform to the value behind a pointer. `uniform_type` tells the type. Fails for `null`, another type and the location -1. | `SetShaderValue` |
| `set_shader_value :: (shader: Shader, loc_index: int, values: [] $T) -> bool, string` | Sets a list in the shader from the first element on, or from the element of this location. Values past its end are ignored. Fails for another type and the location -1. | `SetShaderValueV` |
| `set_shader_value :: (shader: Shader, loc_index: int, values: [] $T, uniform_type: ShaderUniformDataType) -> bool, string` | Sets a list from vectors or plain numbers. `uniform_type` tells how many numbers belong together. Values past the end of the list are ignored. Fails for another type and the location -1. | `SetShaderValueV` |
| `set_shader_value_matrix :: (shader: Shader, loc_index: int, mat: Matrix) -> bool, string` | Sets a `mat4`. Fails for another type and the location -1. | `SetShaderValueMatrix` |
| `set_shader_value_texture :: (shader: Shader, loc_index: int, texture: Texture2D) -> bool, string` | Gives a texture to a `sampler2D`, or a cubemap to a `samplerCube`. The shader does not own it, so keep it loaded. Fails for an unloaded texture and the location -1. | `SetShaderValueTexture` |
| `unload_shader :: (shader: Shader) -> bool, string` | Frees the shader. Fails if it is not loaded. | `UnloadShader` |

## Screen space

Guide: [Cameras](cameras.md). None of these calls needs a window, except where the row says
so.

| Call | What it does | raylib |
| --- | --- | --- |
| `get_screen_to_world_ray :: (position: Vector2, camera: Camera3D) -> Ray, bool` | Ray from the camera through a point of the window, for example the mouse. Empty and `false` for a wrong camera and without a window. | `GetScreenToWorldRay` |
| `get_screen_to_world_ray :: (position: Vector2, camera: Camera3D, width: int, height: int) -> Ray, bool` | Ray from the camera through a point of a picture of this size. Empty and `false` for a wrong camera or a size of 0 or less. | `GetScreenToWorldRayEx` |
| `get_world_to_screen :: (position: Vector3, camera: Camera3D) -> Vector2, bool` | Point of the window that shows a 3D point. `false` for a point behind the camera, a wrong camera and without a window. | `GetWorldToScreen` |
| `get_world_to_screen :: (position: Vector3, camera: Camera3D, width: int, height: int) -> Vector2, bool` | Point of a picture of this size that shows a 3D point. `false` for a point behind the camera, a wrong camera or a size of 0 or less. | `GetWorldToScreenEx` |
| `get_world_to_screen_2d :: (position: Vector2, camera: Camera2D) -> Vector2` | Point of the window that shows a point of the 2D world. Zero if the camera has numbers that are not finite. | `GetWorldToScreen2D` |
| `get_screen_to_world_2d :: (position: Vector2, camera: Camera2D) -> Vector2` | Point of the 2D world under a point of the window. Zero if the camera has a zoom of 0 or numbers that are not finite. | `GetScreenToWorld2D` |
| `get_camera_matrix :: (camera: Camera3D) -> Matrix, bool` | View matrix of a 3D camera. The identity and `false` for a wrong camera. | `GetCameraMatrix` |
| `get_camera_matrix_2d :: (camera: Camera2D) -> Matrix, bool` | Matrix of a 2D camera. The identity and `false` for numbers that are not finite. | `GetCameraMatrix2D` |

## Timing

Guide: [Timing](timing.md), [waiting](wait.md).

| Call | What it does | raylib |
| --- | --- | --- |
| `set_target_fps :: (fps: int)` | Limits the frames per second. 0 or less removes the limit. Call it after `init_window`. Without a window it does nothing. | `SetTargetFPS` |
| `get_frame_time :: () -> float32` | Seconds that the last frame took. 0 until the first frame ends. | `GetFrameTime` |
| `get_time :: () -> float64` | Seconds since the first call of it. `init_window` counts as one. | `GetTime` |
| `get_fps :: () -> s32` | Frames per second, as an average of the last frames. 0 at the start. | `GetFPS` |
| `swap_screen_buffer :: () -> bool, string` | Shows at once what the frame has drawn so far and goes on with an empty picture. With [`CUSTOM_FRAME_CONTROL`](frames.md#control-every-step-yourself) it shows the picture instead of `end_drawing`. Fails while you draw into a render texture and in a frame of `begin_frame` or `draw_frame`. Does nothing outside of a frame. | `SwapScreenBuffer` |
| `poll_input_events :: ()` | Reads the events. `end_drawing` and `draw_frame` already do. You need it with `begin_frame` and with `CUSTOM_FRAME_CONTROL`. | `PollInputEvents` |
| `wait_time :: (seconds: float64)` | Stops the program for at least this long. 0, a negative number and NaN return at once. Needs no window. | `WaitTime` |

## Random numbers

Guide: [Random numbers](random.md). Do not use them for passwords.

| Call | What it does | raylib |
| --- | --- | --- |
| `set_random_seed :: (seed: u32)` | Starts the numbers at a fixed place, so each run gives the same ones. | `SetRandomSeed` |
| `get_random_value :: (min: int, max: int) -> s32` | A whole number from `min` to `max`. Both can come. The order of the two does not matter. | `GetRandomValue` |
| `load_random_sequence :: (count: s64, min: int, max: int) -> [] s32, error: string` | `count` different numbers from `min` to `max` in random order. Fails if the range has fewer numbers, `count` is negative or the memory is not enough. Free them with `array_free`. | `LoadRandomSequence` |

## Log

Guide: [Log messages](trace.md).

| Call | What it does | raylib |
| --- | --- | --- |
| `set_trace_log_level :: (level: TraceLogLevel)` | Hides messages below this level. At the start it is `.INFO`. `.NONE` hides all. | `SetTraceLogLevel` |
| `trace_log :: (level: TraceLogLevel, format: string, args: ..Any)` | Writes a message. `%` stands for the next argument. `.FATAL` ends the program, unless you have a callback or the level is `.NONE`. | `TraceLog` |
| `set_trace_log_callback :: (callback: TraceLogCallback)` | Gives the messages to your procedure, also the ones of the library. `set_trace_log_level` still leaves out the ones below its level. `null` goes back to the usual output. | `SetTraceLogCallback` |

## Files

Guide: [Files](files.md), [paths and directories](paths.md). Every path is UTF-8. Jai's own
modules cover the rest of raylib's file calls, the guide [lists
them](paths.md#what-jai-already-has).

| Call | What it does | raylib |
| --- | --- | --- |
| `load_file_data :: (file_name: string) -> [] u8, string` | Loads a file as bytes. An empty file is no error. Free them with `array_free`. | `LoadFileData` |
| `save_file_data :: (file_name: string, data: [] u8) -> bool, string` | Saves bytes and replaces the file. The directory must exist. If the write breaks off, for example on a full disk, the old file is lost. | `SaveFileData` |
| `export_data_as_code :: (data: [] u8, file_name: string) -> bool, string` | Writes bytes as Jai code that you can `#load`. The directory must exist. If the write breaks off, for example on a full disk, the old file is lost. | `ExportDataAsCode` |
| `load_file_text :: (file_name: string) -> string, string` | Loads a file as text. An empty file is no error. Free it with `free`. | `LoadFileText` |
| `save_file_text :: (file_name: string, text: string) -> bool, string` | Saves a text and replaces the file. The directory must exist. If the write breaks off, for example on a full disk, the old file is lost. | `SaveFileText` |
| `set_load_file_data_callback :: (callback: LoadFileDataCallback, user_data: *void = null)` | Your procedure loads all files that the library reads as bytes, for example from an archive. `null` goes back to the disk. | `SetLoadFileDataCallback` |
| `set_save_file_data_callback :: (callback: SaveFileDataCallback, user_data: *void = null)` | Your procedure saves all files that the library writes as bytes. `null` goes back to the disk. | `SetSaveFileDataCallback` |
| `set_load_file_text_callback :: (callback: LoadFileTextCallback, user_data: *void = null)` | Your procedure loads all files that the library reads as text. `null` goes back to the disk. | `SetLoadFileTextCallback` |
| `set_save_file_text_callback :: (callback: SaveFileTextCallback, user_data: *void = null)` | Your procedure saves all files that the library writes as text. `null` goes back to the disk. | `SetSaveFileTextCallback` |
| `file_copy :: (src_path: string, dst_path: string) -> bool, string` | Copies a file and replaces the target. Without a callback for saving it creates the directory of the target, also if the copy then fails. If the write breaks off, for example on a full disk, the old target is lost. | `FileCopy` |
| `file_move :: (src_path: string, dst_path: string) -> bool, string` | Moves a file, also to another drive, and replaces the target. It creates the directory of the target, also if the move then fails. After a failed move to another drive the file can be in both places. Fails for a directory. | `FileMove` |
| `file_text_replace :: (file_name: string, search: string, replacement: string) -> bool, string` | Replaces a text everywhere in a file. If it is not there, the file stays as it is and you get `true`. Fails for an empty `search`. If the write breaks off, for example on a full disk, the old file is lost. | `FileTextReplace` |
| `file_text_find_index :: (file_name: string, search: string) -> s64, string` | Place of a text in a file, counted in bytes. -1 if it is not there. If the file cannot be read, you get -1 and a reason. An empty `search` is found at 0. | `FileTextFindIndex` |
| `is_file_extension :: (file_name: string, ext: string) -> bool` | Whether a name ends with one of these extensions, such as `".png;.jpg"`. Upper and lower case do not matter. | `IsFileExtension` |
| `get_prev_directory_path :: (dir_path: string) -> string` | The directory above. It is a part of the text that you gave, so there is nothing to free. | `GetPrevDirectoryPath` |
| `is_path_absolute :: (path: string) -> bool` | Whether a path starts at a drive or a network share. | `IsPathAbsolute` |
| `is_file_hidden :: (file_path: string) -> hidden: bool, error: string` | Whether Windows hides a file or directory. `false` without a reason means that it is visible. Fails if it does not exist. | `IsFileHidden` |
| `is_file_name_valid :: (file_name: string) -> bool` | Whether Windows accepts a name for a new file, without a directory. | `IsFileNameValid` |
| `load_directory_files :: (dir_path: string) -> [] string, string` | Paths of all files and directories in a directory. If a part cannot be read, you get a reason and the paths that were found. Free the list with `unload_directory_files` in both cases. | `LoadDirectoryFiles` |
| `load_directory_files :: (base_path: string, filter: string, scan_subdirs: bool) -> [] string, string` | Paths in a directory that match a [filter](paths.md#filters), such as `".png;.txt"` or `"DIRS*"`. `scan_subdirs` also looks into the directories below. If a part cannot be read, you get a reason and the paths that were found. Free the list with `unload_directory_files` in both cases. | `LoadDirectoryFilesEx` |
| `unload_directory_files :: (files: [] string)` | Frees a list of `load_directory_files`. | `UnloadDirectoryFiles` |
| `is_file_dropped :: () -> bool` | Whether files were dropped on the window. | `IsFileDropped` |
| `load_dropped_files :: () -> [] string` | Paths of the files that were dropped on the window. The library owns them. They stay until `unload_dropped_files`, the next drop or `close_window`, so copy what you want to keep. | `LoadDroppedFiles` |
| `unload_dropped_files :: (files: [] string)` | Forgets the dropped files. | `UnloadDroppedFiles` |
| `get_directory_file_count :: (dir_path: string) -> s64, string` | How many paths `load_directory_files` finds in a directory. If a part cannot be read, you get a reason and the count of the rest. | `GetDirectoryFileCount` |
| `get_directory_file_count :: (base_path: string, filter: string, scan_subdirs: bool) -> s64, string` | How many paths `load_directory_files` finds with this filter. If a part cannot be read, you get a reason and the count of the rest. | `GetDirectoryFileCountEx` |
| `package_asset_path :: (name: string, explicit_path: string = "") -> string, string` | Path of a file in the `assets` directory beside your program. With an `explicit_path` you get that one. The text is in temporary storage. Fails for a name that is empty, absolute or leads out of the directory. | Not in raylib |

## Codecs

Guide: [Compression, Base64 and checksums](codecs.md).

| Call | What it does | raylib |
| --- | --- | --- |
| `compress_data :: (data: [] u8) -> [] u8` | Compresses bytes. Free them with `array_free`. | `CompressData` |
| `decompress_data :: (data: [] u8, max_size: s64 = 64 * 1024 * 1024) -> [] u8, error: string` | The original bytes. Fails for more than `max_size` bytes, which is 64 MiB if you leave it out, and for data that it cannot read. [Damaged data can still give bytes](codecs.md) without an error. Free them with `array_free`. | `DecompressData` |
| `encode_data_base64 :: (data: [] u8) -> string` | Bytes as Base64 text. Free it with `free`. | `EncodeDataBase64` |
| `decode_data_base64 :: (text: string) -> [] u8, error: string` | The bytes of a Base64 text. Fails for every other character, also for spaces and line breaks, and for a length that 4 does not divide. Free them with `array_free`. | `DecodeDataBase64` |
| `compute_crc32 :: (data: [] u8) -> u32` | Checksum. It only finds accidents. | `ComputeCRC32` |
| `compute_md5 :: (data: [] u8) -> [16] u8` | Checksum of 16 bytes. It only finds accidents. | `ComputeMD5` |
| `compute_sha1 :: (data: [] u8) -> [20] u8` | Checksum of 20 bytes. It only finds accidents. | `ComputeSHA1` |
| `compute_sha256 :: (data: [] u8) -> [32] u8` | Checksum of 32 bytes. Not for passwords. | `ComputeSHA256` |

## Recordings

Guide: [Record and play input](recording.md).

| Call | What it does | raylib |
| --- | --- | --- |
| `load_automation_event_list :: (file_name: string) -> AutomationEventList, string` | Loads a recording. An empty name gives an empty list to record into. A wrong line gives an error with its number and an empty list. Free it with `unload_automation_event_list`. | `LoadAutomationEventList` |
| `unload_automation_event_list :: (list: AutomationEventList)` | Frees the list, and ends a recording into it. Call it once for each list, also if you copied the variable. | `UnloadAutomationEventList` |
| `export_automation_event_list :: (list: AutomationEventList, file_name: string) -> bool, string` | Saves a recording as a text file and replaces the old one. Fails for an event with wrong numbers. If the write breaks off, for example on a full disk, the old file is lost. | `ExportAutomationEventList` |
| `set_automation_event_list :: (list: *AutomationEventList)` | Chooses the list that recordings go into. The library keeps the pointer, so do not move the variable. `null` chooses none. | `SetAutomationEventList` |
| `set_automation_event_base_frame :: (frame: s64)` | Gives the next frame this number. | `SetAutomationEventBaseFrame` |
| `start_automation_event_recording :: () -> bool, string` | Starts to record at the end of the list. Fails without a list, and while a recording runs. **Window** | `StartAutomationEventRecording` |
| `stop_automation_event_recording :: ()` | Stops to record. | `StopAutomationEventRecording` |
| `play_automation_event :: (event: AutomationEvent) -> bool, string` | Does what the event says, as if the player had done it. Fails for wrong numbers, for a button of a gamepad that is not there, while you record, and when the call that it stands for fails, such as `set_window_size`. **Window** | `PlayAutomationEvent` |

## Keyboard

Guide: [Input](input.md#keys). Presses, releases, repeats and typed characters last for one
frame. Without a window nothing is pressed.

| Call | What it does | raylib |
| --- | --- | --- |
| `is_key_pressed :: (key: KeyboardKey) -> bool` | `true` in the frame in which the key goes down. | `IsKeyPressed` |
| `is_key_pressed_repeat :: (key: KeyboardKey) -> bool` | `true` in each frame in which Windows repeats a held key. | `IsKeyPressedRepeat` |
| `is_key_down :: (key: KeyboardKey) -> bool` | Whether the key is held. | `IsKeyDown` |
| `is_key_released :: (key: KeyboardKey) -> bool` | `true` in the frame in which the key goes up. | `IsKeyReleased` |
| `is_key_up :: (key: KeyboardKey) -> bool` | Whether the key is not held. | `IsKeyUp` |
| `get_key_pressed :: () -> KeyboardKey` | The next key that went down in this frame. `.NULL` when there is none left. | `GetKeyPressed` |
| `get_char_pressed :: () -> u32` | The next typed character as a Unicode number. 0 when there is none left. | `GetCharPressed` |
| `get_key_name :: (key: KeyboardKey) -> string` | What the key is called on the player's keyboard. Empty without a window. The text is in temporary storage. | `GetKeyName` |
| `set_exit_key :: (key: KeyboardKey)` | Chooses the key that closes the window. At the start it is Escape. `.NULL` turns it off. Call it after `init_window`. Without a window it does nothing. | `SetExitKey` |
| `key_state :: (key: KeyboardKey) -> KeyState` | All about a key at once: `pressed`, `held`, `released` and how often it was pressed. | Not in raylib |
| `set_text_input :: (enabled: bool) -> bool, string` | Turns typed text off or on, for example so that no window for Japanese opens in a game. At the start it is on. **Window** | Not in raylib |

## Gamepad

Guide: [Gamepads](gamepads.md). `gamepad` is a number from 0 to 7. A gamepad that is not
there has no name and no pressed buttons.

| Call | What it does | raylib |
| --- | --- | --- |
| `is_gamepad_available :: (gamepad: s64) -> bool` | Whether this gamepad is there. | `IsGamepadAvailable` |
| `get_gamepad_name :: (gamepad: s64) -> string` | Name of a gamepad. The text is in temporary storage. | `GetGamepadName` |
| `is_gamepad_button_pressed :: (gamepad: s64, button: GamepadButton) -> bool` | `true` in the frame in which the button goes down. | `IsGamepadButtonPressed` |
| `is_gamepad_button_down :: (gamepad: s64, button: GamepadButton) -> bool` | Whether the button is held. | `IsGamepadButtonDown` |
| `is_gamepad_button_released :: (gamepad: s64, button: GamepadButton) -> bool` | `true` in the frame in which the button goes up. | `IsGamepadButtonReleased` |
| `is_gamepad_button_up :: (gamepad: s64, button: GamepadButton) -> bool` | Whether the gamepad is there and the button is not held. | `IsGamepadButtonUp` |
| `get_gamepad_button_pressed :: () -> GamepadButton, gamepad: s64` | The button that went down last in this frame, and its gamepad. `.UNKNOWN` and 0 if there is none. | `GetGamepadButtonPressed` |
| `get_gamepad_axis_count :: (gamepad: s64) -> s64` | How many of the six axes it has. | `GetGamepadAxisCount` |
| `get_gamepad_axis_movement :: (gamepad: s64, axis: GamepadAxis) -> float32` | A stick from -1 to 1, 0 in the middle. A trigger from -1 to 1, -1 at rest and without a gamepad. | `GetGamepadAxisMovement` |
| `set_gamepad_mappings :: (mappings: string) -> count: s64, error: string` | Teaches the buttons of unknown gamepads from the lines of [SDL_GameControllerDB](gamepads.md#gamepads-that-are-not-recognized). You get the number of lines that were taken. If some are wrong, you also get the reason for the first one. **Window** | `SetGamepadMappings` |
| `set_gamepad_vibration :: (gamepad: s64, left_motor: float32, right_motor: float32, duration: float32) -> bool, string` | Shakes the gamepad. The motors take 0 to 1, `duration` is in seconds, at most 65.5. A duration of 0 stops it. Fails without motors, without the gamepad and for wrong numbers. **Window** | `SetGamepadVibration` |
| `gamepad_button_state :: (gamepad: s64, button: GamepadButton) -> KeyState` | All about a button at once: `pressed`, `held`, `released` and how often it was pressed. | Not in raylib |

## Mouse

Guide: [Input](input.md#mouse). Presses, releases, movement and the wheel last for one
frame. Positions are in units of the window from the top left corner.

| Call | What it does | raylib |
| --- | --- | --- |
| `is_mouse_button_pressed :: (button: MouseButton) -> bool` | `true` in the frame in which the button goes down. | `IsMouseButtonPressed` |
| `is_mouse_button_down :: (button: MouseButton) -> bool` | Whether the button is held. | `IsMouseButtonDown` |
| `is_mouse_button_released :: (button: MouseButton) -> bool` | `true` in the frame in which the button goes up. | `IsMouseButtonReleased` |
| `is_mouse_button_up :: (button: MouseButton) -> bool` | Whether the button is not held. | `IsMouseButtonUp` |
| `get_mouse_x :: () -> s32` | Horizontal place of the mouse as a whole number. | `GetMouseX` |
| `get_mouse_y :: () -> s32` | Vertical place of the mouse as a whole number. | `GetMouseY` |
| `get_mouse_position :: () -> Vector2` | Place of the mouse, after `set_mouse_offset` and `set_mouse_scale`. | `GetMousePosition` |
| `get_mouse_delta :: () -> Vector2` | How far the mouse moved since the last frame. The offset and the scale do not change it. | `GetMouseDelta` |
| `set_mouse_position :: (x: int, y: int)` | Moves the mouse. This does not count as movement. Without a window it does nothing. | `SetMousePosition` |
| `set_mouse_offset :: (offset_x: int, offset_y: int)` | Adds this to the place that `get_mouse_position` gives. Without a window it does nothing. | `SetMouseOffset` |
| `set_mouse_scale :: (scale_x: float32, scale_y: float32)` | Multiplies the place that `get_mouse_position` gives, after the offset. Without a window it does nothing. | `SetMouseScale` |
| `get_mouse_wheel_move :: () -> float32` | Steps of the wheel, in the direction that moved more. Up and right are positive. | `GetMouseWheelMove` |
| `get_mouse_wheel_move_v :: () -> Vector2` | Steps of the wheel to the side in `x` and up in `y`. | `GetMouseWheelMoveV` |
| `set_mouse_cursor :: (cursor: MouseCursor) -> bool, string` | Changes the shape of the cursor. **Window** | `SetMouseCursor` |
| `mouse_button_state :: (button: MouseButton) -> KeyState` | All about a button at once: `pressed`, `held`, `released` and how often it was pressed. | Not in raylib |

## Touch

Guide: [Touch and gestures](gestures.md#fingers). `index` goes from 0 in the order in which
the fingers landed.

| Call | What it does | raylib |
| --- | --- | --- |
| `get_touch_x :: () -> s32` | Horizontal place of the first finger as a whole number. Without a finger, that of the mouse. | `GetTouchX` |
| `get_touch_y :: () -> s32` | Vertical place of the first finger as a whole number. Without a finger, that of the mouse. | `GetTouchY` |
| `get_touch_position :: (index: s64) -> Vector2` | Place of a finger. Index 0 without a finger gives the mouse, every other one `.{-1, -1}`. | `GetTouchPosition` |
| `get_touch_point_id :: (index: s64) -> s64` | A number that stays with a finger until it lifts. -1 if there is no such finger. | `GetTouchPointId` |
| `get_touch_point_count :: () -> s64` | How many fingers touch the window. | `GetTouchPointCount` |

## Gestures

Guide: [Touch and gestures](gestures.md#gestures). The left mouse button counts as a finger.
There is only one gesture at a time. Angles are in degrees from 0 to 360, 0 is right and 90
is up.

| Call | What it does | raylib |
| --- | --- | --- |
| `set_gestures_enabled :: (flags: Gesture)` | Chooses the gestures that are reported, joined with a vertical bar. `ALL_GESTURES` brings all back. Needs no window. | `SetGesturesEnabled` |
| `is_gesture_detected :: (gesture: Gesture) -> bool` | Whether this gesture happens now. Ask for one gesture, several together give `false`. | `IsGestureDetected` |
| `get_gesture_detected :: () -> Gesture` | The gesture that happens now, or `.NONE`. | `GetGestureDetected` |
| `get_gesture_hold_duration :: () -> float32` | Seconds that a hold lasts so far. 0 if there is none. | `GetGestureHoldDuration` |
| `get_gesture_drag_vector :: () -> Vector2` | How far the finger moved, as a part of the window. 0.5 in `x` is half its width. | `GetGestureDragVector` |
| `get_gesture_drag_angle :: () -> float32` | Direction in which the finger moved. | `GetGestureDragAngle` |
| `get_gesture_pinch_vector :: () -> Vector2` | Way from the first finger to the second, as a part of the window. | `GetGesturePinchVector` |
| `get_gesture_pinch_angle :: () -> float32` | Direction from the first finger to the second. | `GetGesturePinchAngle` |

## Cameras

Guide: [Cameras](cameras.md), [3D](3d.md). To draw through a camera, use
[`begin_mode_2d`](#modes) or [`begin_mode_3d`](#3d-shapes). These calls move a 3D camera and
need no frame. A number that is not finite changes nothing.

| Call | What it does | raylib |
| --- | --- | --- |
| `update_camera :: (camera: *Camera3D, mode: CameraMode)` | Moves the camera with the keys, the mouse and the first gamepad, once per frame. `.ORBITAL` circles the target by itself, and you can only zoom. `.CUSTOM` does nothing. | `UpdateCamera` |
| `update_camera :: (camera: *Camera3D, movement: Vector3, rotation: Vector3, zoom: float32)` | Moves the camera by your own numbers. `movement` is forward, right and up. `rotation` is right, down and tilt in degrees. `zoom` moves away from the target. | `UpdateCameraPro` |
| `set_clip_planes :: (near: float64, far: float64) -> bool, string` | Nearest and farthest distance that a 3D view shows. At the start 0.05 and 4000. Fails unless 0 < `near` < `far`. `init_window` sets it back. | `rlSetClipPlanes` from rlgl.h |
| `get_camera_forward :: (camera: *Camera3D) -> Vector3` | Direction of view with the length 1. | `GetCameraForward` from rcamera.h |
| `get_camera_up :: (camera: *Camera3D) -> Vector3` | Direction up with the length 1. | `GetCameraUp` from rcamera.h |
| `get_camera_right :: (camera: *Camera3D) -> Vector3` | Direction to the right with the length 1. | `GetCameraRight` from rcamera.h |
| `camera_move_forward :: (camera: *Camera3D, distance: float32, move_in_world_plane: bool)` | Moves the camera and its target forward. `move_in_world_plane` stays at the same height. | `CameraMoveForward` from rcamera.h |
| `camera_move_up :: (camera: *Camera3D, distance: float32)` | Moves the camera and its target up. | `CameraMoveUp` from rcamera.h |
| `camera_move_right :: (camera: *Camera3D, distance: float32, move_in_world_plane: bool)` | Moves the camera and its target to the right. `move_in_world_plane` stays at the same height. | `CameraMoveRight` from rcamera.h |
| `camera_move_to_target :: (camera: *Camera3D, delta: float32)` | Moves the camera away from its target. A negative number brings it closer. | `CameraMoveToTarget` from rcamera.h |
| `camera_yaw :: (camera: *Camera3D, angle: float32, rotate_around_target: bool)` | Turns to the left, in radians. With `rotate_around_target` the camera moves around its target. | `CameraYaw` from rcamera.h |
| `camera_pitch :: (camera: *Camera3D, angle: float32, lock_view: bool, rotate_around_target: bool, rotate_up: bool)` | Turns up, in radians. `lock_view` stops before the view turns over. `rotate_up` also turns `camera.up`. With `rotate_around_target` the camera moves around its target. | `CameraPitch` from rcamera.h |
| `camera_roll :: (camera: *Camera3D, angle: float32)` | Leans the camera to the right, in radians. The picture tilts to the left. | `CameraRoll` from rcamera.h |
| `get_camera_view_matrix :: (camera: *Camera3D) -> Matrix, bool` | View matrix of the camera. The identity and `false` for a wrong camera. | `GetCameraViewMatrix` from rcamera.h |
| `get_camera_projection_matrix :: (camera: *Camera3D, aspect: float32) -> Matrix, bool` | Projection of the camera, with the distances of `set_clip_planes`. `aspect` is width divided by height. Returns the identity and `false` for invalid `fovy`, `projection` or `aspect`. Only these three inputs determine whether the projection succeeds. Check the view separately with `get_camera_view_matrix`. | `GetCameraProjectionMatrix` from rcamera.h |

## Shapes

Guide: [Shapes and curves](shapes.md), [splines](splines.md). Angles are in degrees, 0 is
right and they turn clockwise. `segments` is the number of straight pieces, 0 picks enough
for a smooth edge. More than 65,536 segments or sides are an error, and so are numbers that
are not finite, except where a row says something else. Without `thick` a line is one pixel
wide.

| Call | What it does | raylib |
| --- | --- | --- |
| `set_shapes_texture :: (texture: Texture2D, source: Rectangle) -> bool, string` | Fills shapes with a part of a texture. An empty texture or `source` goes back to plain colors. Fails for an unloaded texture and the render texture that you draw into. A part beyond the texture repeats it. | `SetShapesTexture` |
| `get_shapes_texture :: () -> Texture2D` | The texture that fills shapes. Empty if there is none. | `GetShapesTexture` |
| `get_shapes_texture_rectangle :: () -> Rectangle` | The part of it. `.{0, 0, 1, 1}` if there is none. | `GetShapesTextureRectangle` |
| `draw_pixel :: (x: int, y: int, color: Color) -> bool, string` | One pixel. **2D** | `DrawPixel` |
| `draw_pixel :: (position: Vector2, color: Color) -> bool, string` | One pixel. A position that is not finite draws nothing and is no error. **2D** | `DrawPixelV` |
| `draw_line :: (start_x: int, start_y: int, end_x: int, end_y: int, color: Color) -> bool, string` | A line, one pixel wide. **2D** | `DrawLine` |
| `draw_line :: (start: Vector2, end: Vector2, color: Color) -> bool, string` | A line, one pixel wide. A position that is not finite draws nothing and is no error. **2D** | `DrawLineV` |
| `draw_line :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string` | A line with this width. A width of 0 or less, or a number that is not finite, draws nothing and is no error. **2D** | `DrawLineEx` |
| `draw_line_strip :: (points: [] Vector2, color: Color) -> bool, string` | Lines from point to point, one pixel wide. Needs 2 points. **2D** | `DrawLineStrip` |
| `draw_line_bezier :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string` | A curve that leaves and arrives horizontally. **2D** | `DrawLineBezier` |
| `draw_line_dashed :: (start: Vector2, end: Vector2, dash_size: int, space_size: int, color: Color) -> bool, string` | A dashed line, one pixel wide. A size of 0 or less gives a line without gaps. **2D** | `DrawLineDashed` |
| `draw_circle :: (center_x: int, center_y: int, radius: float32, color: Color) -> bool, string` | A filled circle. A number that is not finite draws nothing and is no error. **2D** | `DrawCircle` |
| `draw_circle :: (center: Vector2, radius: float32, color: Color) -> bool, string` | A filled circle. A number that is not finite draws nothing and is no error. **2D** | `DrawCircleV` |
| `draw_circle_gradient :: (center: Vector2, radius: float32, inner: Color, outer: Color) -> bool, string` | A filled circle with one color in the center and one at the edge. **2D** | `DrawCircleGradient` |
| `draw_circle_sector :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string` | A piece of pie. **2D** | `DrawCircleSector` |
| `draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string` | Outline of a piece of pie, one pixel wide. **2D** | `DrawCircleSectorLines` |
| `draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64, thick: float32, color: Color) -> bool, string` | Outline of a piece of pie. `thick` grows inward, a negative one outward. **2D** | `DrawCircleSectorLinesEx` |
| `draw_circle_lines :: (center_x: int, center_y: int, radius: float32, color: Color) -> bool, string` | Outline of a circle, one pixel wide. A number that is not finite draws nothing and is no error. **2D** | `DrawCircleLines` |
| `draw_circle_lines :: (center: Vector2, radius: float32, color: Color) -> bool, string` | Outline of a circle, one pixel wide. A number that is not finite draws nothing and is no error. **2D** | `DrawCircleLinesV` |
| `draw_circle_lines :: (center: Vector2, radius: float32, thick: float32, color: Color) -> bool, string` | Outline of a circle. `thick` grows inward, a negative one outward. A number that is not finite draws nothing and is no error. **2D** | `DrawCircleLinesEx` |
| `draw_ellipse :: (center_x: int, center_y: int, radius_h: float32, radius_v: float32, color: Color) -> bool, string` | A filled ellipse. `radius_h` is half its width, `radius_v` half its height. **2D** | `DrawEllipse` |
| `draw_ellipse :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string` | A filled ellipse. `radius_h` is half its width, `radius_v` half its height. **2D** | `DrawEllipseV` |
| `draw_ellipse_lines :: (center_x: int, center_y: int, radius_h: float32, radius_v: float32, color: Color) -> bool, string` | Outline of an ellipse, one pixel wide. **2D** | `DrawEllipseLines` |
| `draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string` | Outline of an ellipse, one pixel wide. **2D** | `DrawEllipseLinesV` |
| `draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, thick: float32, color: Color) -> bool, string` | Outline of an ellipse. `thick` grows inward, a negative one outward. **2D** | `DrawEllipseLinesEx` |
| `draw_ring :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string` | A ring or a part of one. The order of the two radii does not matter. **2D** | `DrawRing` |
| `draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string` | Outline of a ring or a part of one, one pixel wide. **2D** | `DrawRingLines` |
| `draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s64, thick: float32, color: Color) -> bool, string` | Outline of a ring or a part of one. `thick` grows into the ring, a negative one out of it. **2D** | `DrawRingLinesEx` |
| `draw_rectangle :: (x: int, y: int, width: int, height: int, color: Color) -> bool, string` | A filled rectangle. **2D** | `DrawRectangle` |
| `draw_rectangle :: (position: Vector2, size: Vector2, color: Color) -> bool, string` | A filled rectangle. A number that is not finite draws nothing and is no error. **2D** | `DrawRectangleV` |
| `draw_rectangle :: (rec: Rectangle, color: Color) -> bool, string` | A filled rectangle. A number that is not finite draws nothing and is no error. **2D** | `DrawRectangleRec` |
| `draw_rectangle :: (rec: Rectangle, origin: Vector2, rotation: float32, color: Color) -> bool, string` | A turned rectangle. The point `origin` of it lies at `rec.x, rec.y`. A number that is not finite draws nothing and is no error. **2D** | `DrawRectanglePro` |
| `draw_rectangle_gradient_v :: (x: int, y: int, width: int, height: int, top: Color, bottom: Color) -> bool, string` | A rectangle that changes color from top to bottom. **2D** | `DrawRectangleGradientV` |
| `draw_rectangle_gradient_h :: (x: int, y: int, width: int, height: int, left: Color, right: Color) -> bool, string` | A rectangle that changes color from left to right. **2D** | `DrawRectangleGradientH` |
| `draw_rectangle_gradient :: (rec: Rectangle, top_left: Color, bottom_left: Color, bottom_right: Color, top_right: Color) -> bool, string` | A rectangle with one color in each corner. **2D** | `DrawRectangleGradientEx` |
| `draw_rectangle_lines :: (x: int, y: int, width: int, height: int, color: Color) -> bool, string` | Outline of a rectangle, one pixel wide. **2D** | `DrawRectangleLines` |
| `draw_rectangle_lines :: (rec: Rectangle, thick: float32, color: Color) -> bool, string` | Outline of a rectangle. `thick` grows inward, a negative one outward. **2D** | `DrawRectangleLinesEx` |
| `draw_rectangle_rounded :: (rec: Rectangle, roundness: float32, segments: s64, color: Color) -> bool, string` | A rectangle with round corners. `roundness` goes from 0 to 1. **2D** | `DrawRectangleRounded` |
| `draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s64, color: Color) -> bool, string` | Outline of a rectangle with round corners, one pixel wide. **2D** | `DrawRectangleRoundedLines` |
| `draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s64, thick: float32, color: Color) -> bool, string` | Outline of a rectangle with round corners. `thick` grows inward, a negative one outward. **2D** | `DrawRectangleRoundedLinesEx` |
| `draw_triangle :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string` | A filled triangle. The order of the corners does not matter. **2D** | `DrawTriangle` |
| `draw_triangle_gradient :: (v1: Vector2, v2: Vector2, v3: Vector2, c1: Color, c2: Color, c3: Color) -> bool, string` | A triangle with one color in each corner. **2D** | `DrawTriangleGradient` |
| `draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string` | Outline of a triangle, one pixel wide. **2D** | `DrawTriangleLines` |
| `draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, thick: float32, color: Color) -> bool, string` | Outline of a triangle. `thick` grows inward, a negative one outward. **2D** | `DrawTriangleLinesEx` |
| `draw_triangle_fan :: (points: [] Vector2, color: Color) -> bool, string` | Triangles that share the first point. Needs 3 points. **2D** | `DrawTriangleFan` |
| `draw_triangle_strip :: (points: [] Vector2, color: Color) -> bool, string` | A band of triangles. Each point forms one with the two before it. Needs 3 points. **2D** | `DrawTriangleStrip` |
| `draw_poly :: (center: Vector2, sides: s64, radius: float32, rotation: float32, color: Color) -> bool, string` | A shape with equal sides. Fewer than 3 `sides` count as 3. **2D** | `DrawPoly` |
| `draw_poly_lines :: (center: Vector2, sides: s64, radius: float32, rotation: float32, color: Color) -> bool, string` | Outline of a shape with equal sides, one pixel wide. Fewer than 3 `sides` count as 3. **2D** | `DrawPolyLines` |
| `draw_poly_lines :: (center: Vector2, sides: s64, radius: float32, rotation: float32, thick: float32, color: Color) -> bool, string` | Outline of a shape with equal sides. `thick` grows inward, a negative one outward. Fewer than 3 `sides` count as 3. **2D** | `DrawPolyLinesEx` |
| `draw_spline_linear :: (points: [] Vector2, thick: float32, color: Color) -> bool, string` | Straight pieces from point to point with pointed corners. Needs 2 points. **2D** | `DrawSplineLinear` |
| `draw_spline_basis :: (points: [] Vector2, thick: float32, color: Color) -> bool, string` | A smooth curve near the points. Needs 4 points. **2D** | `DrawSplineBasis` |
| `draw_spline_catmull_rom :: (points: [] Vector2, thick: float32, color: Color) -> bool, string` | A curve through the points, from the second to the last but one. Needs 4 points. **2D** | `DrawSplineCatmullRom` |
| `draw_spline_bezier_quadratic :: (points: [] Vector2, thick: float32, color: Color) -> bool, string` | A curve through 3, 5, 7 or more points: point, control, point, control, point. With an even number of points the last one is not used. **2D** | `DrawSplineBezierQuadratic` |
| `draw_spline_bezier_cubic :: (points: [] Vector2, thick: float32, color: Color) -> bool, string` | A curve through 4, 7, 10 or more points: point, two controls, point. **2D** | `DrawSplineBezierCubic` |
| `draw_spline_segment_linear :: (p1: Vector2, p2: Vector2, thick: float32, color: Color) -> bool, string` | One straight piece. **2D** | `DrawSplineSegmentLinear` |
| `draw_spline_segment_basis :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, thick: float32, color: Color) -> bool, string` | One piece of a smooth curve near `p2` and `p3`. **2D** | `DrawSplineSegmentBasis` |
| `draw_spline_segment_catmull_rom :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, thick: float32, color: Color) -> bool, string` | One piece of a curve, from `p2` to `p3`. **2D** | `DrawSplineSegmentCatmullRom` |
| `draw_spline_segment_bezier_quadratic :: (p1: Vector2, c2: Vector2, p3: Vector2, thick: float32, color: Color) -> bool, string` | One curve from `p1` to `p3` that bends towards `c2`. **2D** | `DrawSplineSegmentBezierQuadratic` |
| `draw_spline_segment_bezier_cubic :: (p1: Vector2, c2: Vector2, c3: Vector2, p4: Vector2, thick: float32, color: Color) -> bool, string` | One curve from `p1` to `p4` that bends towards `c2` and `c3`. **2D** | `DrawSplineSegmentBezierCubic` |
| `get_spline_point_linear :: (start: Vector2, end: Vector2, t: float32) -> Vector2` | Point on a straight line. `t` goes from 0 to 1. Needs no frame. | `GetSplinePointLinear` |
| `get_spline_point_basis :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, t: float32) -> Vector2` | Point on a smooth curve near `p2` and `p3`. `t` goes from 0 to 1. Needs no frame. | `GetSplinePointBasis` |
| `get_spline_point_catmull_rom :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, t: float32) -> Vector2` | Point on a curve from `p2` to `p3`. `t` goes from 0 to 1. Needs no frame. | `GetSplinePointCatmullRom` |
| `get_spline_point_bezier_quadratic :: (p1: Vector2, c2: Vector2, p3: Vector2, t: float32) -> Vector2` | Point on a curve from `p1` to `p3`. `t` goes from 0 to 1. Needs no frame. | `GetSplinePointBezierQuadratic` |
| `get_spline_point_bezier_cubic :: (p1: Vector2, c2: Vector2, c3: Vector2, p4: Vector2, t: float32) -> Vector2` | Point on a curve from `p1` to `p4`. `t` goes from 0 to 1. Needs no frame. | `GetSplinePointBezierCubic` |

## 2D collisions

Guide: [Collisions](collisions.md). None of these calls needs a window. A number that is not
finite, or a negative radius, width, height or threshold, gives `false` or an empty result.

| Call | What it does | raylib |
| --- | --- | --- |
| `check_collision_recs :: (rec1: Rectangle, rec2: Rectangle) -> bool` | Whether two rectangles share some area. Edges that only touch do not count. | `CheckCollisionRecs` |
| `check_collision_circles :: (center1: Vector2, radius1: float32, center2: Vector2, radius2: float32) -> bool` | Whether two circles overlap or touch. | `CheckCollisionCircles` |
| `check_collision_circle_rec :: (center: Vector2, radius: float32, rec: Rectangle) -> bool` | Whether a circle and a rectangle overlap or touch. | `CheckCollisionCircleRec` |
| `check_collision_circle_line :: (center: Vector2, radius: float32, p1: Vector2, p2: Vector2) -> bool` | Whether a circle and the line from `p1` to `p2` overlap or touch. | `CheckCollisionCircleLine` |
| `check_collision_point_rec :: (point: Vector2, rec: Rectangle) -> bool` | Whether a point is in a rectangle or on its left or top edge. | `CheckCollisionPointRec` |
| `check_collision_point_circle :: (point: Vector2, center: Vector2, radius: float32) -> bool` | Whether a point is in a circle or on its rim. | `CheckCollisionPointCircle` |
| `check_collision_point_triangle :: (point: Vector2, p1: Vector2, p2: Vector2, p3: Vector2) -> bool` | Whether a point is inside a triangle. The edges do not count. | `CheckCollisionPointTriangle` |
| `check_collision_point_line :: (point: Vector2, p1: Vector2, p2: Vector2, threshold: int) -> bool` | Whether a point lies beside a line, less than `threshold` away. It is [not the shortest distance](collisions.md#point-near-a-segment): it counts straight up and down, or left and right if the line is taller than wide, and only between the two ends. | `CheckCollisionPointLine` |
| `check_collision_point_line :: (point: Vector2, p1: Vector2, p2: Vector2, threshold: float32) -> bool` | Whether a point lies beside a line, less than `threshold` away. It is [not the shortest distance](collisions.md#point-near-a-segment): it counts straight up and down, or left and right if the line is taller than wide, and only between the two ends. | `CheckCollisionPointLine` |
| `check_collision_point_poly :: (point: Vector2, points: [] Vector2) -> bool` | Whether a point is in a polygon. `false` for fewer than 3 points. | `CheckCollisionPointPoly` |
| `check_collision_lines :: (start1: Vector2, end1: Vector2, start2: Vector2, end2: Vector2) -> hit: bool, point: Vector2` | Whether two lines meet, and where. The point is zero if they do not. | `CheckCollisionLines` |
| `get_collision_rec :: (rec1: Rectangle, rec2: Rectangle) -> Rectangle` | The area that two rectangles share. Empty if there is none. | `GetCollisionRec` |

## Images

Guide: [Images in memory](pixels.md), [load and save](image-files.md),
[edit](image-editing.md), [draw into an image](image-painting.md). An `Image` is in memory
and needs no window. Its width and height are at least 1. Compressed pixels can be loaded,
copied, sent to a KTX file, to a raw file or into code, and freed. A call that needs single
pixels fails for them until `image_decompress` unpacks them. A call with `*Image` changes that image. If it fails, the image stays as it was. If it
works, only the largest size of the picture stays, unless the row says something else. An
image that borrows its pixels can be drawn on, flipped and recolored. A call that needs new
pixels fails for it, such as a quarter turn, another size or another format.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_image :: (file_name: string) -> Image, error: string` | Loads a PNG, JPEG, BMP, QOI, PNM, GIF, TGA, PSD, PIC, HDR, PEP, DDS, KTX, PVR, PKM or ASTC file. Free it with `unload_image`. | `LoadImage` |
| `load_image_raw :: (file_name: string, width: int, height: int, format: PixelFormat, header_size: s64 = 0) -> Image, error: string` | Loads pixels without a format of their own, after `header_size` bytes. Fails if the file is too short. Free it with `unload_image`. | `LoadImageRaw` |
| `load_image_anim :: (file_name: string, delays: *[..] float32 = null) -> Image, frames: s32, error: string` | Loads all pictures of a GIF one after the other, and tells how many there are. Other files give 1. Into `delays` go the seconds of each picture, free that array yourself. Free the image with `unload_image`. | `LoadImageAnim` |
| `load_image_anim_from_memory :: (file_type: string, file_data: [] u8, delays: *[..] float32 = null) -> Image, frames: s32, error: string` | Loads all pictures from the bytes of a GIF. `file_type` is the ending, such as `".gif"`. Into `delays` go the seconds of each picture, free that array yourself. Free the image with `unload_image`. | `LoadImageAnimFromMemory` |
| `load_image_from_memory :: (file_type: string, file_data: [] u8) -> Image, error: string` | An image from the bytes of a file. `file_type` is the ending, such as `".png"`. Only TGA and PEP need it. Free it with `unload_image`. | `LoadImageFromMemory` |
| `load_image_from_texture :: (texture: Texture2D) -> Image, string` | Reads a texture back from the graphics card. Fails for a render texture without contents or while you draw into it. Free it with `unload_image`. **Window** | `LoadImageFromTexture` |
| `load_image_from_screen :: () -> Image, string` | The picture that the window shows now. Fails before the first frame. Free it with `unload_image`. **Window** | `LoadImageFromScreen` |
| `is_image_valid :: (image: Image) -> bool, error: string` | Whether the size, the format and the data fit together, and the reason if not. | `IsImageValid` |
| `unload_image :: (image: Image)` | Frees the pixels. Does nothing to an image that borrows them. Call it once. | `UnloadImage` |
| `export_image :: (image: Image, file_name: string) -> bool, error: string` | Saves an image. The ending chooses png, bmp, tga, jpg, qoi, pep, ktx or raw. Fails for other endings, for compressed pixels with every ending but ktx and raw, and for more than 256 colors in a pep file. If the write breaks off, for example on a full disk, the old file is lost. | `ExportImage` |
| `export_image_to_memory :: (image: Image, file_type: string) -> [] u8, error: string` | The bytes of such a file. `file_type` is the ending, such as `".png"`. Free them with `array_free`. | `ExportImageToMemory` |
| `export_image_as_code :: (image: Image, file_name: string) -> bool, error: string` | Writes the pixels as Jai code that you can `#load`. If the write breaks off, for example on a full disk, the old file is lost. | `ExportImageAsCode` |
| `gen_image_color :: (width: int, height: int, color: Color) -> Image, error: string` | An image in one color. Free it with `unload_image`. | `GenImageColor` |
| `gen_image_gradient_linear :: (width: int, height: int, direction: int, start: Color, end: Color) -> Image, error: string` | Two colors along `direction` in degrees: 0 is down and 90 is right. Free it with `unload_image`. | `GenImageGradientLinear` |
| `gen_image_gradient_radial :: (width: int, height: int, density: float32, inner: Color, outer: Color) -> Image, error: string` | Two colors from the center outward. `density` from 0 to 1 is the part that keeps the inner color. Fails for other numbers. Free it with `unload_image`. | `GenImageGradientRadial` |
| `gen_image_gradient_square :: (width: int, height: int, density: float32, inner: Color, outer: Color) -> Image, error: string` | Two colors from the center outward in squares. `density` from 0 to 1 is the part that keeps the inner color. Fails for other numbers. Free it with `unload_image`. | `GenImageGradientSquare` |
| `gen_image_checked :: (width: int, height: int, checks_x: int, checks_y: int, col1: Color, col2: Color) -> Image, error: string` | A board of two colors. `checks_x` and `checks_y` are the size of a field in pixels. Free it with `unload_image`. | `GenImageChecked` |
| `gen_image_white_noise :: (width: int, height: int, factor: float32, next_value: (low: int, high: int) -> s32 = get_random_value) -> Image, error: string` | White pixels on black. `factor` from 0 to 1 is the chance of a white one. Fails for other numbers. `next_value` can be your own random numbers. Free it with `unload_image`. | `GenImageWhiteNoise` |
| `gen_image_perlin_noise :: (width: int, height: int, offset_x: int, offset_y: int, scale: float32) -> Image, error: string` | Gray clouds. The same numbers give the same picture. Free it with `unload_image`. | `GenImagePerlinNoise` |
| `gen_image_cellular :: (width: int, height: int, tile_size: int, next_value: (low: int, high: int) -> s32 = get_random_value) -> Image, error: string` | Gray cells. A field of `tile_size` pixels has one point. `next_value` can be your own random numbers. Free it with `unload_image`. | `GenImageCellular` |
| `gen_image_text :: (width: int, height: int, text: string) -> Image, error: string` | The bytes of a text as gray pixels, and black after them. For letters use `image_text`. Free it with `unload_image`. | `GenImageText` |
| `image_text :: (text: string, font_size: int, color: Color) -> Image, error: string` | A transparent image with a text in the built-in font. A size below 10 counts as 10. Fails for an empty text. Free it with `unload_image`. | `ImageText` |
| `image_text :: (font: Font, text: string, font_size: float32, spacing: float32, tint: Color = WHITE) -> Image, error: string` | A transparent image with a text in your font, as large as `measure_text` says. Fails for an empty text, an unloaded font, a size of 0 or less and numbers that are not finite. Free it with `unload_image`. | `ImageTextEx` |
| `image_copy :: (image: Image) -> Image, error: string` | A second image with pixels of its own. Works for compressed pixels too. Free it with `unload_image`. | `ImageCopy` |
| `image_from_image :: (image: Image, rec: Rectangle) -> Image, error: string` | A part as a new image. Fails if `rec` reaches outside. Free it with `unload_image`. | `ImageFromImage` |
| `image_from_channel :: (image: Image, selected_channel: int) -> Image, error: string` | One channel as a gray image: 0 red, 1 green, 2 blue, 3 alpha. Free it with `unload_image`. | `ImageFromChannel` |
| `image_format :: (image: *Image, new_format: PixelFormat) -> bool, error: string` | Changes the format of the pixels. All sizes of the picture stay. | `ImageFormat` |
| `image_decompress :: (image: *Image) -> bool, error: string` | Unpacks DXT and ETC blocks into `.UNCOMPRESSED_R8G8B8A8`. All sizes of the picture stay. Fails for ASTC and PVRT. Does nothing to other pixels. | Not in raylib |
| `image_to_pot :: (image: *Image, fill: Color = BLANK) -> bool, error: string` | Makes the width and the height a power of two and fills the new part. | `ImageToPOT` |
| `image_crop :: (image: *Image, crop: Rectangle) -> bool, error: string` | Cuts the image to a rectangle. The part of it outside the image is ignored. Fails if nothing is left. | `ImageCrop` |
| `image_alpha_crop :: (image: *Image, threshold: float32 = 0) -> bool, error: string` | Cuts the image to the pixels with an alpha above `threshold`. Without any it stays as it is, with all its sizes. Fails if `threshold` is NaN. | `ImageAlphaCrop` |
| `image_alpha_clear :: (image: *Image, color: Color = BLANK, threshold: float32 = 0) -> bool, error: string` | Gives this color to all pixels with an alpha up to `threshold`, from 0 to 1. Fails if it is NaN. | `ImageAlphaClear` |
| `image_alpha_mask :: (image: *Image, alpha_mask: Image) -> bool, error: string` | The brightness of the mask becomes the alpha of the image. The mask needs the same size. A format without alpha changes to one that has it. | `ImageAlphaMask` |
| `image_alpha_premultiply :: (image: *Image) -> bool, error: string` | Multiplies the colors by their alpha. | `ImageAlphaPremultiply` |
| `image_blur_gaussian :: (image: *Image, blur_size: int) -> bool, error: string` | Blurs the image. `blur_size` is the reach in pixels. Fails for a negative one. | `ImageBlurGaussian` |
| `image_kernel_convolution :: (image: *Image, kernel: [] float32) -> bool, error: string` | Mixes each pixel with its neighbors. The kernel is a square of numbers, for example 9 for 3 by 3. | `ImageKernelConvolution` |
| `image_resize :: (image: *Image, new_width: int, new_height: int) -> bool, error: string` | Changes the size smoothly. | `ImageResize` |
| `image_resize_nn :: (image: *Image, new_width: int, new_height: int) -> bool, error: string` | Changes the size and keeps the exact colors, for pixel art. | `ImageResizeNN` |
| `image_resize_canvas :: (image: *Image, new_width: int, new_height: int, offset_x: int = 0, offset_y: int = 0, fill: Color = BLANK) -> bool, error: string` | Puts the picture on a larger or smaller sheet and fills the rest. | `ImageResizeCanvas` |
| `image_mipmaps :: (image: *Image) -> bool, error: string` | Adds all smaller sizes, down to 1 by 1. | `ImageMipmaps` |
| `image_dither :: (image: *Image, r_bpp: int, g_bpp: int, b_bpp: int, a_bpp: int) -> bool, error: string` | Stores fewer bits and hides the steps. Takes 5 6 5 0, 5 5 5 1 or 4 4 4 4 bits. | `ImageDither` |
| `image_flip_vertical :: (image: *Image) -> bool, error: string` | Turns the image upside down. | `ImageFlipVertical` |
| `image_flip_horizontal :: (image: *Image) -> bool, error: string` | Swaps left and right. | `ImageFlipHorizontal` |
| `image_rotate :: (image: *Image, degrees: int) -> bool, error: string` | Turns the image clockwise by whole degrees. It grows to hold the picture. | `ImageRotate` |
| `image_rotate_cw :: (image: *Image) -> bool, error: string` | Turns the image clockwise by 90 degrees. | `ImageRotateCW` |
| `image_rotate_ccw :: (image: *Image) -> bool, error: string` | Turns the image counterclockwise by 90 degrees. | `ImageRotateCCW` |
| `image_color_tint :: (image: *Image, color: Color) -> bool, error: string` | Multiplies each pixel with a color. | `ImageColorTint` |
| `image_color_invert :: (image: *Image) -> bool, error: string` | Inverts the colors. The alpha stays. | `ImageColorInvert` |
| `image_color_grayscale :: (image: *Image) -> bool, error: string` | Changes the format to `.UNCOMPRESSED_GRAYSCALE`. All sizes of the picture stay. | `ImageColorGrayscale` |
| `image_color_contrast :: (image: *Image, contrast: int) -> bool, error: string` | Changes the contrast, from -100 to 100. Other numbers count as the nearest. | `ImageColorContrast` |
| `image_color_brightness :: (image: *Image, brightness: int) -> bool, error: string` | Adds this to red, green and blue, from -255 to 255. Other numbers count as the nearest. | `ImageColorBrightness` |
| `image_color_replace :: (image: *Image, color: Color, replace: Color) -> bool, error: string` | Replaces one exact color, with its alpha, by another. | `ImageColorReplace` |
| `load_image_colors :: (image: Image) -> [] Color, error: string` | All pixels as colors. Free them with `array_free`. | `LoadImageColors` |
| `load_image_palette :: (image: Image, max_palette_size: s64) -> [] Color, error: string, complete: bool` | The different visible colors, at most `max_palette_size`. `complete` is `false` if there are more. Free them with `array_free`. | `LoadImagePalette` |
| `get_image_alpha_border :: (image: Image, threshold: float32 = 0) -> Rectangle, error: string` | Rectangle around the pixels with an alpha above `threshold`. Empty if there are none. Fails if `threshold` is NaN. | `GetImageAlphaBorder` |
| `get_image_color :: (image: Image, x: int, y: int) -> Color, error: string` | One pixel. Outside the image you get `BLANK` and a reason. | `GetImageColor` |
| `image_clear_background :: (dst: *Image, color: Color) -> bool, error: string` | Fills the image with one color. | `ImageClearBackground` |
| `image_draw_pixel :: (dst: *Image, x: int, y: int, color: Color) -> bool, error: string` | Sets one pixel. | `ImageDrawPixel` |
| `image_draw_pixel :: (dst: *Image, position: Vector2, color: Color) -> bool, error: string` | Sets one pixel. Fails for a position that is not finite. | `ImageDrawPixelV` |
| `image_draw_line :: (dst: *Image, start_x: int, start_y: int, end_x: int, end_y: int, color: Color) -> bool, error: string` | A line, one pixel wide. | `ImageDrawLine` |
| `image_draw_line :: (dst: *Image, start: Vector2, end: Vector2, color: Color) -> bool, error: string` | A line, one pixel wide. Fails for numbers that are not finite. | `ImageDrawLineV` |
| `image_draw_line :: (dst: *Image, start: Vector2, end: Vector2, thick: int, color: Color) -> bool, error: string` | A line, `thick` pixels wide. Fails for numbers that are not finite. | `ImageDrawLineEx` |
| `image_draw_line_strip :: (dst: *Image, points: [] Vector2, color: Color) -> bool, error: string` | Lines from point to point, one pixel wide. Fails for numbers that are not finite. | `ImageDrawLineStrip` |
| `image_draw_circle :: (dst: *Image, center_x: int, center_y: int, radius: int, color: Color) -> bool, error: string` | A filled circle. | `ImageDrawCircle` |
| `image_draw_circle :: (dst: *Image, center: Vector2, radius: int, color: Color) -> bool, error: string` | A filled circle. Fails for a center that is not finite. | `ImageDrawCircleV` |
| `image_draw_circle_lines :: (dst: *Image, center_x: int, center_y: int, radius: int, color: Color) -> bool, error: string` | Outline of a circle, one pixel wide. | `ImageDrawCircleLines` |
| `image_draw_circle_lines :: (dst: *Image, center: Vector2, radius: int, color: Color) -> bool, error: string` | Outline of a circle, one pixel wide. Fails for a center that is not finite. | `ImageDrawCircleLinesV` |
| `image_draw_circle_gradient :: (dst: *Image, center: Vector2, radius: float32, inner: Color, outer: Color) -> bool, error: string` | A circle with one color in the center and one at the edge. Fails for numbers that are not finite. | `ImageDrawCircleGradient` |
| `image_draw_rectangle :: (dst: *Image, x: int, y: int, width: int, height: int, color: Color) -> bool, error: string` | A filled rectangle. | `ImageDrawRectangle` |
| `image_draw_rectangle :: (dst: *Image, position: Vector2, size: Vector2, color: Color) -> bool, error: string` | A filled rectangle. Fails for numbers that are not finite. | `ImageDrawRectangleV` |
| `image_draw_rectangle :: (dst: *Image, rec: Rectangle, color: Color) -> bool, error: string` | A filled rectangle. Fails for numbers that are not finite. | `ImageDrawRectangleRec` |
| `image_draw_rectangle :: (dst: *Image, rec: Rectangle, origin: Vector2, rotation: float32, color: Color) -> bool, error: string` | A turned rectangle. It turns clockwise around the point `origin` inside it, in degrees. Fails for numbers that are not finite. | `ImageDrawRectanglePro` |
| `image_draw_rectangle_lines :: (dst: *Image, x: int, y: int, width: int, height: int, color: Color) -> bool, error: string` | Outline of a rectangle, one pixel wide. | `ImageDrawRectangleLines` |
| `image_draw_rectangle_lines :: (dst: *Image, rec: Rectangle, thick: int, color: Color) -> bool, error: string` | Outline of a rectangle, `thick` pixels wide, inside `rec`. Fails for numbers that are not finite. | `ImageDrawRectangleLinesEx` |
| `image_draw_rectangle_gradient :: (dst: *Image, rec: Rectangle, top_left: Color, bottom_left: Color, bottom_right: Color, top_right: Color) -> bool, error: string` | A rectangle with one color in each corner. Fails for numbers that are not finite. | `ImageDrawRectangleGradientEx` |
| `image_draw_triangle :: (dst: *Image, v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, error: string` | A filled triangle. Fails for numbers that are not finite. | `ImageDrawTriangle` |
| `image_draw_triangle_gradient :: (dst: *Image, v1: Vector2, v2: Vector2, v3: Vector2, c1: Color, c2: Color, c3: Color) -> bool, error: string` | A triangle with one color in each corner. Fails for numbers that are not finite. | `ImageDrawTriangleGradient` |
| `image_draw_triangle_lines :: (dst: *Image, v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, error: string` | Outline of a triangle, one pixel wide. Fails for numbers that are not finite. | `ImageDrawTriangleLines` |
| `image_draw_triangle_fan :: (dst: *Image, points: [] Vector2, color: Color) -> bool, error: string` | Triangles that share the first point. Fails for numbers that are not finite. | `ImageDrawTriangleFan` |
| `image_draw_triangle_strip :: (dst: *Image, points: [] Vector2, color: Color) -> bool, error: string` | A band of triangles. Fails for numbers that are not finite. | `ImageDrawTriangleStrip` |
| `image_draw_image :: (dst: *Image, src: Image, x: int, y: int, tint: Color = WHITE) -> bool, error: string` | Puts an image on this one, with its alpha. | `ImageDrawImage` |
| `image_draw_image :: (dst: *Image, src: Image, position: Vector2, rotation: float32, scale: float32, tint: Color = WHITE) -> bool, error: string` | Puts an image on this one, turned around its top left corner in degrees and scaled. Fails for numbers that are not finite. | `ImageDrawImageEx` |
| `image_draw_image :: (dst: *Image, src: Image, src_rec: Rectangle, position: Vector2, tint: Color = WHITE) -> bool, error: string` | Puts a part of an image on this one. It cannot mirror: a negative width or height fails. So do numbers that are not finite. | `ImageDrawImageRec` |
| `image_draw_image :: (dst: *Image, src: Image, src_rec: Rectangle, dst_rec: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, error: string` | Stretches a part of an image into `dst_rec` and turns it around `origin` inside it. It cannot mirror: a negative width or height of either rectangle fails. So do numbers that are not finite. | `ImageDrawImagePro` |
| `image_draw_text :: (dst: *Image, text: string, x: int, y: int, font_size: int, color: Color) -> bool, error: string` | A text in the built-in font. A size below 10 counts as 10. | `ImageDrawText` |
| `image_draw_text :: (dst: *Image, font: Font, text: string, position: Vector2, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, error: string` | A text in your font. `spacing` is extra space between two characters. Fails for an unloaded font, a size of 0 or less and numbers that are not finite. A character without a picture in [a font of your own](fonts.md#fill-a-font-yourself) fails too, and the ones before it are drawn. | `ImageDrawTextEx` |
| `image_draw_text :: (dst: *Image, font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, error: string` | A turned text in your font. The point `origin` of it lies at `position`, `rotation` is in degrees. Fails like the call above. | `ImageDrawTextPro` |
| `image_level :: (image: Image, level: int) -> Image, ok: bool` | One of the stored sizes, 0 is the largest. It borrows the pixels, so do not free it. `false` if there is no such size. | Not in raylib |
| `image_row :: (image: Image, y: int) -> [] u8, ok: bool` | The bytes of one row. They belong to the image. `false` outside the image and for compressed pixels. | Not in raylib |

## Textures

Guide: [Textures](textures.md), [cubemaps](cubemaps.md). A texture is on the graphics card.
`close_window` frees all textures. Drawing or reading a render texture without contents
fails, so draw into it first.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_texture :: (file_name: string) -> Texture2D, string` | Loads an image file as a texture. Free it with `unload_texture`. **Window** | `LoadTexture` |
| `load_texture_from_image :: (image: Image) -> Texture2D, string` | Copies an image to the graphics card. You still own the image. Compressed pixels stay compressed if the graphics card reads them. Otherwise DXT and ETC are unpacked, and ASTC and PVRT fail. Free the texture with `unload_texture`. **Window** | `LoadTextureFromImage` |
| `load_texture_cubemap :: (image: Image, layout: CubemapLayout) -> TextureCubemap, string` | Makes a cubemap from an image with six squares. Fails if its size does not fit `layout`. Free it with `unload_texture`. **Window** | `LoadTextureCubemap` |
| `load_render_texture :: (width: int, height: int) -> RenderTexture2D, string` | A texture that you can draw into. Free it with `unload_render_texture`. **Window** | `LoadRenderTexture` |
| `load_render_texture :: (width: int, height: int, format: PixelFormat) -> RenderTexture2D, string` | A texture that you can draw into, with a format: `.UNCOMPRESSED_R8G8B8A8`, or `.UNCOMPRESSED_R16G16B16A16` for colors above white. Free it with `unload_render_texture`. **Window** | `LoadRenderTextureEx` |
| `is_texture_valid :: (texture: Texture2D) -> bool` | Whether the texture is loaded. | `IsTextureValid` |
| `unload_texture :: (texture: Texture2D) -> bool, string` | Frees a texture. Fails if it is not loaded, and for a render texture that you draw into. **Window** | `UnloadTexture` |
| `is_render_texture_valid :: (target: RenderTexture2D) -> bool` | Whether the render texture is loaded. | `IsRenderTextureValid` |
| `unload_render_texture :: (target: RenderTexture2D) -> bool, string` | Frees a render texture with its depth. Fails if it is not loaded, and while you draw into it. **Window** | `UnloadRenderTexture` |
| `update_texture :: (texture: Texture2D, pixels: [] u8) -> bool, string` | Replaces all pixels. They need the format of the texture, 4 bytes for each pixel, or 8 for `.UNCOMPRESSED_R16G16B16A16`. Fails for a compressed texture. Smaller sizes stay as they are. **Window** | `UpdateTexture` |
| `update_texture :: (texture: Texture2D, rec: Rectangle, pixels: [] u8) -> bool, string` | Replaces the pixels in a rectangle. It must lie inside the texture. They need the format of the texture, 4 bytes for each pixel, or 8 for `.UNCOMPRESSED_R16G16B16A16`. Fails for a compressed texture. **Window** | `UpdateTextureRec` |
| `gen_texture_mipmaps :: (texture: *Texture2D) -> bool, string` | Makes the smaller sizes again from the largest and counts them in `texture.mipmaps`. Fails for a cubemap, a compressed texture and a render texture without contents. **Window** | `GenTextureMipmaps` |
| `set_texture_filter :: (texture: Texture2D, filter: TextureFilter) -> bool, string` | Chooses how a texture looks when it is larger or smaller. **Window** | `SetTextureFilter` |
| `set_texture_wrap :: (texture: Texture2D, wrap: TextureWrap) -> bool, string` | Chooses what is beyond the edge of a texture. Fails for a cubemap. **Window** | `SetTextureWrap` |
| `draw_texture :: (texture: Texture2D, x: int, y: int) -> bool, string` | A texture in its own size. Fails for an unloaded one. **2D** | `DrawTexture` |
| `draw_texture :: (texture: Texture2D, x: int, y: int, tint: Color) -> bool, string` | A texture in its own size, multiplied with a color. Fails for an unloaded one. **2D** | `DrawTexture` |
| `draw_texture :: (texture: Texture2D, position: Vector2, tint: Color = WHITE) -> bool, string` | A texture in its own size. Fails for an unloaded one and for numbers that are not finite. **2D** | `DrawTextureV` |
| `draw_texture :: (texture: Texture2D, position: Vector2, rotation: float32, scale: float32, tint: Color = WHITE) -> bool, string` | A texture that is scaled and turned around its top left corner in degrees. Fails for an unloaded one and for numbers that are not finite. **2D** | `DrawTextureEx` |
| `draw_texture :: (texture: Texture2D, source: Rectangle, position: Vector2, tint: Color = WHITE) -> bool, string` | A part of a texture. A negative width or height mirrors it. Fails for an unloaded one and for numbers that are not finite. **2D** | `DrawTextureRec` |
| `draw_texture :: (texture: Texture2D, source: Rectangle, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string` | A part of a texture, stretched to `dest` and turned in degrees. The point `origin` of it lies at `dest.x, dest.y`. A negative width or height of `source` mirrors it. Fails for an unloaded one and for numbers that are not finite. **2D** | `DrawTexturePro` |
| `draw_texture_npatch :: (texture: Texture2D, info: NPatchInfo, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string` | A frame or button of any size whose borders keep their width. Fails for negative borders. **2D** | `DrawTextureNPatch` |
| `take_screenshot :: (file_name: string) -> bool, string` | Saves the picture that the window shows now. A path without a drive starts at the working directory from when the window opened. Fails before the first frame. If the write breaks off, for example on a full disk, the old file is lost. **Window** | `TakeScreenshot` |
| `resize_render_texture :: (target: RenderTexture2D, width: int, height: int) -> RenderTexture2D, string` | An empty render texture of the new size with the same format, filter and wrap. The old one is freed. If it fails, the old one stays. Free the new one with `unload_render_texture`. **Window** | Not in raylib |

## Colors and pixels

Guide: [Colors](colors.md), [pixel formats](pixels.md). The calls for colors never fail and
need no window. A number outside its range counts as the nearest end.

| Call | What it does | raylib |
| --- | --- | --- |
| `color_is_equal :: (a: Color, b: Color) -> bool` | Whether two colors are the same. | `ColorIsEqual` |
| `fade :: (color: Color, alpha: float32) -> Color` | The color with this alpha, from 0 to 1. | `Fade` |
| `color_to_int :: (color: Color) -> u32` | The color as a hex value. Red with full alpha is `0xff0000ff`. | `ColorToInt` |
| `color_normalize :: (color: Color) -> Vector4` | The four channels from 0 to 1. | `ColorNormalize` |
| `color_from_normalized :: (channels: Vector4) -> Color` | A color from four channels from 0 to 1. | `ColorFromNormalized` |
| `color_to_hsv :: (color: Color) -> Vector3` | Hue in degrees, saturation and value from 0 to 1. | `ColorToHSV` |
| `color_from_hsv :: (hue: float32, saturation: float32, value: float32) -> Color` | An opaque color. The hue is in degrees. | `ColorFromHSV` |
| `color_tint :: (color: Color, tint: Color) -> Color` | Multiplies two colors. | `ColorTint` |
| `color_brightness :: (color: Color, amount: float32) -> Color` | Moves a color towards white for amounts up to 1, towards black for amounts down to -1. | `ColorBrightness` |
| `color_contrast :: (color: Color, amount: float32) -> Color` | Changes the contrast, from -1 to 1. | `ColorContrast` |
| `color_alpha :: (color: Color, alpha: float32) -> Color` | The color with this alpha, from 0 to 1. The same call as `fade`. | `ColorAlpha` |
| `color_alpha_blend :: (dst: Color, src: Color, tint := WHITE) -> Color` | Puts `src`, multiplied with `tint`, over `dst`. | `ColorAlphaBlend` |
| `color_lerp :: (start: Color, end: Color, amount: float32) -> Color` | Mixes two colors. The amount goes from 0 to 1. | `ColorLerp` |
| `get_color :: (rgba: u32) -> Color` | A color from a hex value such as `0x3366ccff`. | `GetColor` |
| `get_pixel_color :: (bytes: [] u8, format: PixelFormat) -> Color, error: string` | The first pixel in these bytes. Fails for compressed formats and too few bytes, and gives `BLANK` then. | `GetPixelColor` |
| `set_pixel_color :: (bytes: [] u8, color: Color, format: PixelFormat) -> bool, error: string` | Writes a color as the first pixel. Fails for compressed formats and too few bytes. | `SetPixelColor` |
| `get_pixel_data_size :: (width: int, height: int, format: PixelFormat, mipmaps: int = 1) -> s64, error: string` | Bytes of an image of this size, with `mipmaps` sizes. Fails for a width or height below 1 and for more than 2 GiB. | `GetPixelDataSize` |
| `operator == :: (a: Color, b: Color) -> bool` | Whether two colors are the same. `!=` works too. | `ColorIsEqual` |
| `bytes_per_pixel :: (format: PixelFormat) -> s64` | Bytes of one pixel. 0 for a compressed format. | Not in raylib |
| `full_mip_levels :: (width: int, height: int) -> s32` | How many sizes a picture has when each is half as large, down to 1 by 1. | Not in raylib |
| `next_mip_size :: (width: int, height: int) -> width: s32, height: s32` | The next smaller size. At least 1 by 1. | Not in raylib |
| `read_pixels :: (bytes: [] u8, format: PixelFormat, colors: [] Color) -> bool, error: string` | Converts many pixels to colors at once. Fails for compressed formats and too few bytes. | Not in raylib |
| `read_pixels :: (bytes: [] u8, format: PixelFormat, values: [] Vector4) -> bool, error: string` | Converts many pixels to numbers without rounding. Fails for compressed formats and too few bytes. | Not in raylib |
| `write_pixels :: (bytes: [] u8, format: PixelFormat, colors: [] Color) -> bool, error: string` | Converts many colors to this format at once. Fails for compressed formats and too few bytes. | Not in raylib |
| `write_pixels :: (bytes: [] u8, format: PixelFormat, values: [] Vector4) -> bool, error: string` | Converts many numbers to this format at once. Fails for compressed formats and too few bytes. | Not in raylib |

## Text

Guide: [Text and fonts](fonts.md). A font stays until `unload_font`, also after
`close_window`. You can load and measure without a window.

| Call | What it does | raylib |
| --- | --- | --- |
| `get_font_default :: () -> Font` | The built-in font. It belongs to the library. | `GetFontDefault` |
| `load_font :: (file_name: string) -> Font, string` | Loads a TrueType or OpenType file in size 32, or a BDF file, an FNT file or a picture in its own size. Free it with `unload_font`. If it fails, you get the reason and the built-in font. You can draw with that one, but not free it. | `LoadFont` |
| `load_font :: (file_name: string, font_size: int) -> Font, string` | Loads a TrueType or OpenType file in a size from 1 to 1024. The other files keep their own size. Free it with `unload_font`. If it fails, you get the reason and the built-in font. You can draw with that one, but not free it. | `LoadFontEx` |
| `load_font :: (file_name: string, font_size: int, codepoints: [] s32) -> Font, string` | Loads only these characters, in this order. An empty list means all. Characters that the file does not have are left out, and the log says how many. Fails if the file has none of them. Free it with `unload_font`. If it fails, you get the reason and the built-in font. You can draw with that one, but not free it. | `LoadFontEx` |
| `load_font_from_image :: (image: Image, key: Color, first_char: int) -> Font, string` | Makes a font from a picture. The color `key` surrounds each character, and the first one is `first_char`. The image stays yours. Free it with `unload_font`. If it fails, you get the reason and the built-in font. You can draw with that one, but not free it. | `LoadFontFromImage` |
| `load_font_from_memory :: (file_type: string, file_data: [] u8, font_size: int, codepoints: [] s32 = .[]) -> Font, string` | Loads the bytes of a TrueType, OpenType or BDF file. `file_type` is `ttf`, `otf` or `bdf`, with or without a dot. An empty list means all characters. The bytes stay yours. Free it with `unload_font`. If it fails, you get the reason and the built-in font. You can draw with that one, but not free it. | `LoadFontFromMemory` |
| `load_font_data :: (file_data: [] u8, font_size: int, codepoints: [] s32, type: FontType) -> [] GlyphInfo, string` | Draws the glyphs of a TrueType or OpenType file for a font of your own. An empty list means all characters. Free them with `unload_font_data`, or with `unload_font` once they are in a font. | `LoadFontData` |
| `gen_image_font_atlas :: (glyphs: [] GlyphInfo, font_size: int, padding: int, pack_method: int) -> Image, [] Rectangle, string` | Puts the pictures of all glyphs into one picture and gives the place of each. `padding` is the free space around them. `pack_method` is 0 for rows and 1 for tight packing. The glyphs need the format `.UNCOMPRESSED_GRAYSCALE` or `.UNCOMPRESSED_GRAY_ALPHA`. Free the picture with `unload_image`. Free the places with `array_free`, or with `unload_font` once they are in a font. | `GenImageFontAtlas` |
| `unload_font_data :: (glyphs: [] GlyphInfo)` | Frees glyphs from `load_font_data`. Not for the glyphs of a font. | `UnloadFontData` |
| `is_font_valid :: (font: Font) -> bool` | Whether the font can be used. | `IsFontValid` |
| `unload_font :: (font: Font) -> bool, string` | Frees the font with its glyphs, places and texture. Fails for the built-in font and one that is not loaded. Unload [a font of your own](fonts.md#fill-a-font-yourself) only once after its window has closed. | `UnloadFont` |
| `export_font_as_code :: (font: Font, file_name: string) -> bool, string` | Writes a Jai file with a call that gives this font. `title.jai` gets `load_title_font`. raylib writes a C header. Fails for a font that is not loaded, if the file cannot be written, and for a font of your own without a window. | `ExportFontAsCode` |
| `get_glyph_index :: (font: Font, codepoint: s32) -> s32` | The number of the character in `font.glyphs` and `font.recs`. A character that the font does not have gives the number of `?`, or 0 if that is missing too. | `GetGlyphIndex` |
| `get_glyph_info :: (font: Font, codepoint: s32) -> GlyphInfo` | Offsets, advance and picture of the character. They belong to the font. A missing character gives `?`, and an unloaded font an empty glyph. | `GetGlyphInfo` |
| `get_glyph_atlas_rec :: (font: Font, codepoint: s32) -> Rectangle` | The place of the character in `font.texture`. A missing character gives `?`, and an unloaded font an empty rectangle. | `GetGlyphAtlasRec` |
| `draw_fps :: (x: int, y: int) -> bool, string` | The frames per second in the built-in font: green, orange below 30, red below 15. **2D** | `DrawFPS` |
| `draw_text :: (text: string, x: int, y: int, font_size: int, color: Color) -> bool, string` | A text in the built-in font. A size below 10 counts as 10. **2D** | `DrawText` |
| `draw_text :: (font: Font, text: string, position: Vector2, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string` | A text in your font. `spacing` is extra space between two characters. Fails for an unloaded font, a size of 0 or less and numbers that are not finite. With your own shader it can also fail in the middle, if a character lies too far away for a `float32`. The ones before it are drawn. **2D** | `DrawTextEx` |
| `draw_text :: (font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string` | A turned text in your font. The point `origin` of it lies at `position`, `rotation` is in degrees. Fails for an unloaded font, a size of 0 or less and numbers that are not finite. With your own shader it can also fail in the middle, if a character lies too far away for a `float32`. The ones before it are drawn. **2D** | `DrawTextPro` |
| `draw_text_codepoint :: (font: Font, codepoint: s32, position: Vector2, font_size: float32, tint: Color = WHITE) -> bool, string` | One character. A line break or a tab gives its glyph. A character that the font does not have gives `?`, or the first glyph of a font without `?`. Fails for an unloaded font, a size of 0 or less and numbers that are not finite. **2D** | `DrawTextCodepoint` |
| `draw_text_codepoints :: (font: Font, codepoints: [] s32, position: Vector2, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string` | A list of characters, drawn like a text with the same characters. Fails like `draw_text` with a font. **2D** | `DrawTextCodepoints` |
| `set_text_line_spacing :: (spacing: int)` | Pixels between two lines, for all fonts, measuring and text in images. It is 2 at the start and can be negative. | `SetTextLineSpacing` |
| `measure_text :: (text: string, font_size: int) -> s32` | Width in the built-in font. A size below 10 counts as 10. | `MeasureText` |
| `measure_text :: (font: Font, text: string, font_size: float32, spacing: float32) -> Vector2` | Width and height in your font. Zero for an empty text, an unloaded font and a size of 0 or less. | `MeasureTextEx` |
| `measure_text_codepoints :: (font: Font, codepoints: [] s32, font_size: float32, spacing: float32) -> Vector2` | Width and height of a list of characters. Zero for an empty list, an unloaded font and a size of 0 or less. | `MeasureTextCodepoints` |
| `measure_text_lines :: (font: Font, text: string, font_size: float32, spacing: float32) -> TextMetrics, string` | Width, height, baseline, lines and replaced characters of a text. Fails for an unloaded font, a size of 0 or less and numbers that are not finite. | Not in raylib |

## Characters and strings

Guide: [Characters and strings](strings.md). Places and lengths count bytes. A text that a
call returns is in temporary storage, unless the row says that you free it.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_codepoints :: (text: string) -> [] s32` | The numbers of all characters. Free the list with `array_free`. | `LoadCodepoints` |
| `load_utf8 :: (codepoints: [] s32) -> string` | A text from a list of numbers. Free it with `free`. Numbers that are no character are left out. | `LoadUTF8` |
| `get_codepoint_count :: (text: string) -> s32` | How many characters a text has. Each broken byte counts as one. | `GetCodepointCount` |
| `get_codepoint :: (text: string, position: int = 0) -> codepoint: s32, size: s32` | The character that starts at this byte, and how many bytes it has. A broken byte gives `?` and 1. At the end and outside of the text you get 0 and 0. | `GetCodepoint` |
| `get_codepoint_next :: (text: string, position: int = 0) -> codepoint: s32, size: s32` | The same as `get_codepoint`. Add the size to `position` to go on. | `GetCodepointNext` |
| `get_codepoint_previous :: (text: string, position: int) -> codepoint: s32, size: s32` | The character that ends before this byte. `text.count` gives the last one. Subtract the size from `position` to go on. At 0 and outside of the text you get 0 and 0. | `GetCodepointPrevious` |
| `codepoint_to_utf8 :: (codepoint: s32) -> string` | The bytes of one character. Empty for a number that is no character. | `CodepointToUTF8` |
| `load_text_lines :: (text: string) -> [] string` | The lines of a text. They are parts of it, so only free the list with `array_free`. A `\r` at the end of a line stays. | `LoadTextLines` |
| `text_subtext :: (text: string, position: int, length: int) -> string` | A part of the text. It stops at the end. Empty for a negative position. | `TextSubtext` |
| `text_remove_spaces :: (text: string) -> string` | The text without its spaces. Tabs and line breaks stay. | `TextRemoveSpaces` |
| `get_text_between :: (text: string, begin: string, end: string) -> string` | What stands between two markers. Empty if one is missing. | `GetTextBetween` |
| `text_replace :: (text: string, search: string, replacement: string) -> string` | The text with every match replaced. Empty if `search` is empty. | `TextReplace` |
| `text_replace_alloc :: (text: string, search: string, replacement: string) -> string` | As `text_replace`. Free the text with `free`. | `TextReplaceAlloc` |
| `text_replace_between :: (text: string, begin: string, end: string, replacement: string) -> string` | The text with a new part between two markers. The markers stay. Empty if one is missing. | `TextReplaceBetween` |
| `text_replace_between_alloc :: (text: string, begin: string, end: string, replacement: string) -> string` | As `text_replace_between`. Free the text with `free`. | `TextReplaceBetweenAlloc` |
| `text_insert :: (text: string, insert: string, position: int) -> string` | The text with another one put in at this byte. A position behind the end counts as the end. Empty for a negative position. | `TextInsert` |
| `text_insert_alloc :: (text: string, insert: string, position: int) -> string` | As `text_insert`. Free the text with `free`. | `TextInsertAlloc` |
| `text_join :: (text_list: [] string, delimiter: string) -> string` | All texts of a list, with the delimiter between them. | `TextJoin` |
| `text_split :: (text: string, delimiter: u8) -> [] string` | The pieces between the delimiters. They are parts of the text. The list is in temporary storage. | `TextSplit` |
| `text_find_index :: (text: string, search: string) -> s32` | Place of the first match, counted in bytes. -1 if there is none. An empty `search` is found at 0. | `TextFindIndex` |
| `text_to_upper :: (text: string) -> string` | The text in upper case. This call and the next four change only the letters A to Z. | `TextToUpper` |
| `text_to_lower :: (text: string) -> string` | The text in lower case. | `TextToLower` |
| `text_to_pascal :: (text: string) -> string` | `player_score` becomes `PlayerScore`. | `TextToPascal` |
| `text_to_snake :: (text: string) -> string` | `PlayerScore` becomes `player_score`. | `TextToSnake` |
| `text_to_camel :: (text: string) -> string` | `player_score` becomes `playerScore`. | `TextToCamel` |
| `text_to_integer :: (text: string) -> s32` | The whole number at the start of the text. 0 if there is none. A number that is too large gives the nearest end of `s32`. | `TextToInteger` |
| `text_to_float :: (text: string) -> float32` | The number at the start of the text. 0 if there is none. The [last digit can be off](strings.md#numbers). | `TextToFloat` |

## 3D shapes

Guide: [3D views](3d.md#3d-view), [shapes in 3D](shapes-3d.md). Angles are in degrees.
Numbers that are not finite and more than 65,536 parts are an error. Draw transparent
things last.

| Call | What it does | raylib |
| --- | --- | --- |
| `begin_mode_3d :: (camera: Camera3D) -> bool, string` | Draws through a 3D camera. Fails inside a 2D camera, another 3D view or `begin_effect`, and for a wrong camera. **Frame** | `BeginMode3D` |
| `end_mode_3d :: () -> bool, string` | Ends the 3D view. Fails if none is open. | `EndMode3D` |
| `draw_line_3d :: (start: Vector3, end: Vector3, color: Color) -> bool, string` | A line, one pixel wide at every distance. **3D** | `DrawLine3D` |
| `draw_point_3d :: (position: Vector3, color: Color) -> bool, string` | A tiny line that looks like a point. **3D** | `DrawPoint3D` |
| `draw_circle_3d :: (center: Vector3, radius: float32, rotation_axis: Vector3, rotation_angle: float32, color: Color) -> bool, string` | A circle of lines, turned around an axis. It faces Z at 0 degrees. **3D** | `DrawCircle3D` |
| `draw_triangle_3d :: (v1: Vector3, v2: Vector3, v3: Vector3, color: Color) -> bool, string` | A triangle. You see it from the side where the corners run counterclockwise. **3D** | `DrawTriangle3D` |
| `draw_triangle_strip_3d :: (points: [] Vector3, color: Color) -> bool, string` | A band of triangles. Each point forms one with the two before it. Needs 3 points. **3D** | `DrawTriangleStrip3D` |
| `draw_cube :: (position: Vector3, width: float32, height: float32, length: float32, color: Color) -> bool, string` | A box with its middle at `position`. One negative size draws nothing. **3D** | `DrawCube` |
| `draw_cube :: (position: Vector3, size: Vector3, color: Color) -> bool, string` | A box with its middle at `position`. One negative size draws nothing. **3D** | `DrawCubeV` |
| `draw_cube_wires :: (position: Vector3, width: float32, height: float32, length: float32, color: Color) -> bool, string` | The 12 edges of a box. **3D** | `DrawCubeWires` |
| `draw_cube_wires :: (position: Vector3, size: Vector3, color: Color) -> bool, string` | The 12 edges of a box. **3D** | `DrawCubeWiresV` |
| `draw_sphere :: (center: Vector3, radius: float32, color: Color) -> bool, string` | A ball with 16 rings and 16 slices. A radius of 0 or less draws nothing. **3D** | `DrawSphere` |
| `draw_sphere :: (center: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` | A ball with your number of parts. A radius of 0 or less, fewer than 2 rings or no slices draw nothing. **3D** | `DrawSphereEx` |
| `draw_sphere_wires :: (center: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` | The edges of the triangles of a ball. **3D** | `DrawSphereWires` |
| `draw_cylinder :: (position: Vector3, radius_top: float32, radius_bottom: float32, height: float32, sides: s64, color: Color) -> bool, string` | An upright cylinder or cone. `position` is the middle of its base. A negative height draws nothing. Fewer than 3 `sides` count as 3. **3D** | `DrawCylinder` |
| `draw_cylinder :: (start: Vector3, end: Vector3, start_radius: float32, end_radius: float32, sides: s64, color: Color) -> bool, string` | A cylinder or cone between two points. Draws nothing if they are the same. Fewer than 3 `sides` count as 3. **3D** | `DrawCylinderEx` |
| `draw_cylinder_wires :: (position: Vector3, radius_top: float32, radius_bottom: float32, height: float32, sides: s64, color: Color) -> bool, string` | The rims of an upright cylinder and the lines between them. Fewer than 3 `sides` count as 3. **3D** | `DrawCylinderWires` |
| `draw_cylinder_wires :: (start: Vector3, end: Vector3, start_radius: float32, end_radius: float32, sides: s64, color: Color) -> bool, string` | The rims of a cylinder between two points and the lines between them. Fewer than 3 `sides` count as 3. **3D** | `DrawCylinderWiresEx` |
| `draw_capsule :: (start: Vector3, end: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` | A cylinder with round ends. `start` and `end` are the middles of these ends. A radius of 0 or less draws nothing. **3D** | `DrawCapsule` |
| `draw_capsule_wires :: (start: Vector3, end: Vector3, radius: float32, rings: s64, slices: s64, color: Color) -> bool, string` | The edges of the triangles of a capsule. **3D** | `DrawCapsuleWires` |
| `draw_plane :: (center: Vector3, size: Vector2, color: Color) -> bool, string` | A flat floor. You see it from above. `size.y` goes along Z. **3D** | `DrawPlane` |
| `draw_ray :: (ray: Ray, color: Color) -> bool, string` | A line from `ray.position`, 10,000 times as long as `ray.direction`. **3D** | `DrawRay` |
| `draw_grid :: (slices: s64, spacing: float32) -> bool, string` | Lines on the floor around the origin, with `slices` cells along a side. An odd number gives one cell less. **3D** | `DrawGrid` |

## Meshes

Guide: [Meshes](3d.md#meshes), [generated meshes](generated-meshes.md), [save a
mesh](models.md#save-a-mesh), [light](lighting.md), [from the old lit calls to a
shader](lighting.md#from-the-old-lit-calls-to-a-shader).
`close_window` frees all meshes. Your own arrays stay yours.

| Call | What it does | raylib |
| --- | --- | --- |
| `upload_mesh :: (mesh: *Mesh, dynamic: bool) -> bool, string` | Copies the mesh arrays and fills in `mesh.id`. Your arrays stay yours. Fails if an array has the wrong length, an index is too large, a number is not finite, or the mesh is already uploaded. Use `dynamic = true` for a mesh you plan to change. Static meshes usually draw faster. Their first change takes longer and makes them dynamic. Free it with `unload_mesh`. **Window** | `UploadMesh` |
| `update_mesh_buffer :: (mesh: Mesh, index: MeshBuffer, data: [] $T, offset: int) -> bool, string` | Replaces a part of one array on the graphics card. `offset` is in bytes. `data` needs the type of the array and must fit into it. Fails if the mesh was uploaded without this array. **Window** | `UpdateMeshBuffer` |
| `unload_mesh :: (mesh: Mesh) -> bool, string` | Frees what the library made for the mesh. Fails if it is not uploaded. **Window** | `UnloadMesh` |
| `draw_mesh :: (mesh: Mesh, material: Material, transform: Matrix) -> bool, string` | Draws a mesh with a material, moved by a matrix. Fails for an unloaded mesh, material, texture or shader. **3D** | `DrawMesh` |
| `draw_mesh_instanced :: (mesh: Mesh, material: Material, transforms: [] Matrix, tints: [] Color = .[], cull := false) -> bool, string` | Draws many copies, one for each matrix. `tints` has one color for each or none. `cull` leaves out copies that are outside the view, unless the material has a shader. Fails for an unloaded mesh, material, texture or shader. **3D** | `DrawMeshInstanced` |
| `get_mesh_bounding_box :: (mesh: Mesh) -> BoundingBox` | The box around the points in `mesh.vertices`. Empty for an unloaded mesh. Needs no window. | `GetMeshBoundingBox` |
| `gen_mesh_tangents :: (mesh: *Mesh) -> bool, string` | Calculates `mesh.tangents` from the vertices, normals and texture coordinates. All three must be there. Before `upload_mesh`, put an array with 4 numbers for each vertex there first. This counts as a change to an uploaded mesh. | `GenMeshTangents` |
| `export_mesh :: (mesh: Mesh, file_name: string) -> bool, string` | Saves a mesh as an `.obj` file. Other endings fail. Needs no window. If the write breaks off, for example on a full disk, the old file is lost. | `ExportMesh` |
| `export_mesh_as_code :: (mesh: Mesh, file_name: string) -> bool, string` | Writes a mesh as Jai code that you can `#load`. Needs no window. If the write breaks off, for example on a full disk, the old file is lost. | `ExportMeshAsCode` |
| `gen_mesh_poly :: (sides: int, radius: float32) -> Mesh, string` | A flat shape with at least 3 equal sides. It faces up. Free it with `unload_mesh`. **Window** | `GenMeshPoly` |
| `gen_mesh_plane :: (width: float32, length: float32, res_x: int, res_z: int) -> Mesh, string` | A flat floor of `res_x` by `res_z` parts, at least 1 each. Free it with `unload_mesh`. **Window** | `GenMeshPlane` |
| `gen_mesh_cube :: (width: float32, height: float32, length: float32) -> Mesh, string` | A box around the origin. Free it with `unload_mesh`. **Window** | `GenMeshCube` |
| `gen_mesh_sphere :: (radius: float32, rings: int, slices: int) -> Mesh, string` | A ball around the origin. Needs 3 rings and 3 slices. Free it with `unload_mesh`. **Window** | `GenMeshSphere` |
| `gen_mesh_hemi_sphere :: (radius: float32, rings: int, slices: int) -> Mesh, string` | The upper half of a ball, open below. Needs 3 rings and 3 slices. Free it with `unload_mesh`. **Window** | `GenMeshHemiSphere` |
| `gen_mesh_cylinder :: (radius: float32, height: float32, slices: int) -> Mesh, string` | A closed cylinder that stands on the origin. Needs 3 slices. Free it with `unload_mesh`. **Window** | `GenMeshCylinder` |
| `gen_mesh_cone :: (radius: float32, height: float32, slices: int) -> Mesh, string` | A cone that stands on the origin. Needs 3 slices. Free it with `unload_mesh`. **Window** | `GenMeshCone` |
| `gen_mesh_torus :: (radius: float32, size: float32, rad_seg: int, sides: int) -> Mesh, string` | A ring around the Z axis. `radius` is the thickness from 0.1 to 1. Both counts must be at least 3. Free it with `unload_mesh`. **Window** | `GenMeshTorus` |
| `gen_mesh_knot :: (radius: float32, size: float32, rad_seg: int, sides: int) -> Mesh, string` | A knot around the Z axis. `radius` is the thickness from 0.5 to 3. Both counts must be at least 3. Free it with `unload_mesh`. **Window** | `GenMeshKnot` |
| `gen_mesh_heightmap :: (heightmap: Image, size: Vector3) -> Mesh, string` | Ground whose height is the brightness of an image of at least 2 by 2 pixels. Free it with `unload_mesh`. **Window** | `GenMeshHeightmap` |
| `gen_mesh_cubicmap :: (cubicmap: Image, cube_size: Vector3) -> Mesh, string` | Walls and rooms from an image: white pixels are blocks and black ones are rooms. Fails without such a pixel. Free it with `unload_mesh`. **Window** | `GenMeshCubicmap` |

## Materials

Guide: [Materials](3d.md#materials), [OBJ and MTL files](obj.md). `close_window` frees all
materials of the library.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_materials :: (file_name: string) -> [] Material, string` | Loads all materials of an `.mtl` file. Other endings fail. Free each one with `unload_material` and then the list with `array_free`. **Window** | `LoadMaterials` |
| `load_material_default :: () -> Material` | A white material without a texture. It cannot fail and needs no window. Free it with `unload_material`. | `LoadMaterialDefault` |
| `is_material_valid :: (material: Material) -> bool` | Whether the material has maps, and neither it nor its shader is unloaded. | `IsMaterialValid` |
| `unload_material :: (material: Material) -> bool, string` | Frees the material **with the textures and the shader in it**. Take out first what you want to keep. Fails for a material that you wrote yourself, one that is unloaded, and while you draw into one of its textures. | `UnloadMaterial` |
| `set_material_texture :: (material: *Material, map_type: MaterialMapIndex, texture: Texture2D) -> bool, string` | Puts a texture into a map of the material, or takes it out with `.{}`. Fails for an unloaded texture and a map that is not there. | `SetMaterialTexture` |

## Models

Guide: [Models, boxes and billboards](models.md), [glTF](gltf.md), [IQM](iqm.md),
[OBJ](obj.md), [VOX](vox.md), [M3D](m3d.md). `close_window` frees all models.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_model :: (file_name: string) -> Model, string` | Loads a `.gltf`, `.glb`, `.iqm`, `.obj`, `.vox` or `.m3d` file with its materials and textures. If it fails, you get a model without meshes and the reason. Free it with `unload_model` in both cases. **Window** | `LoadModel` |
| `load_model_from_mesh :: (mesh: Mesh) -> Model, string` | A model with this mesh and a white material. The mesh then belongs to the model. Fails for a mesh that is not uploaded. You then get a model without meshes and the reason. Free it with `unload_model` in both cases. **Window** | `LoadModelFromMesh` |
| `is_model_valid :: (model: Model) -> bool` | Whether the model has meshes, all of them and their materials are loaded, and `mesh_material` is right. | `IsModelValid` |
| `unload_model :: (model: Model) -> bool, string` | Frees the model with its meshes and materials, but not the textures and shaders. Fails if it is not loaded. | `UnloadModel` |
| `set_model_mesh_material :: (model: *Model, mesh_id: int, material_id: int) -> bool, string` | Gives a mesh of the model another of its materials. Fails for numbers that the model does not have. | `SetModelMeshMaterial` |
| `get_model_bounding_box :: (model: Model) -> BoundingBox` | The box around all meshes, moved by `model.transform`. Empty for an unloaded model. | `GetModelBoundingBox` |
| `draw_model :: (model: Model, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string` | Draws a model at a place, larger or smaller by `scale`. Fails for an unloaded model. **3D** | `DrawModel` |
| `draw_model :: (model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color = WHITE) -> bool, string` | Draws a model turned around an axis, with a scale for each direction. Fails for an unloaded model. **3D** | `DrawModelEx` |
| `draw_model_wires :: (model: Model, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string` | Draws only the edges of the triangles. Fails if the graphics card cannot do this. **3D** | `DrawModelWires` |
| `draw_model_wires :: (model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color = WHITE) -> bool, string` | Draws only the edges, turned around an axis, with a scale for each direction. Fails if the graphics card cannot do this. **3D** | `DrawModelWiresEx` |
| `draw_bounding_box :: (box: BoundingBox, color: Color) -> bool, string` | The 12 edges of a box. **3D** | `DrawBoundingBox` |
| `draw_billboard :: (camera: Camera3D, texture: Texture2D, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string` | A picture that faces the camera. `scale` is its height. **3D** | `DrawBillboard` |
| `draw_billboard :: (camera: Camera3D, texture: Texture2D, source: Rectangle, position: Vector3, size: Vector2, tint: Color = WHITE) -> bool, string` | A part of a picture that faces the camera. A negative size mirrors it. **3D** | `DrawBillboardRec` |
| `draw_billboard :: (camera: Camera3D, texture: Texture2D, source: Rectangle, position: Vector3, up: Vector3, size: Vector2, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string` | A part of a picture that faces the camera, with your own direction up. It is turned around `origin`, which counts from the bottom left corner. **3D** | `DrawBillboardPro` |

## Animations

Guide: [Playing animations](animation.md).

| Call | What it does | raylib |
| --- | --- | --- |
| `load_model_animations :: (file_name: string) -> [] ModelAnimation, string` | Loads all animations of a `.gltf`, `.glb`, `.iqm` or `.m3d` file. Fails if there are none. Needs no window. Free the whole list with `unload_model_animations`. | `LoadModelAnimations` |
| `update_model_animation :: (model: Model, anim: ModelAnimation, frame: float32) -> bool, string` | Puts the model into a pose. `frame` can lie between two frames and starts again after the last one. Fails if the bones do not match and for a number that is not finite. If the new vertices cannot be sent to the graphics card, the pose in the model has changed already. **Window** | `UpdateModelAnimation` |
| `update_model_animation :: (model: Model, anim_a: ModelAnimation, frame_a: float32, anim_b: ModelAnimation, frame_b: float32, blend: float32) -> bool, string` | Mixes two poses. `blend` goes from 0 for the first to 1 for the second, and other numbers fail. If the new vertices cannot be sent to the graphics card, the pose in the model has changed already. **Window** | `UpdateModelAnimationEx` |
| `unload_model_animations :: (animations: [] ModelAnimation) -> bool, string` | Frees the list. Pass the whole list as you got it. A part of it, or one that is already unloaded, fails. | `UnloadModelAnimations` |
| `is_model_animation_valid :: (model: Model, anim: ModelAnimation) -> bool` | Whether the animation fits the bones of the model. | `IsModelAnimationValid` |

## 3D collisions

Guide: [Spheres, boxes and rays](collisions.md#spheres-boxes-and-rays-in-3d). None of these
calls needs a window. A number that is not finite, a negative radius or a box with `min`
above `max` gives `false` or an empty result. `distance` counts in lengths of
`ray.direction`.

| Call | What it does | raylib |
| --- | --- | --- |
| `check_collision_spheres :: (center1: Vector3, radius1: float32, center2: Vector3, radius2: float32) -> bool` | Whether two balls overlap or touch. | `CheckCollisionSpheres` |
| `check_collision_boxes :: (box1: BoundingBox, box2: BoundingBox) -> bool` | Whether two boxes overlap or touch. | `CheckCollisionBoxes` |
| `check_collision_box_sphere :: (box: BoundingBox, center: Vector3, radius: float32) -> bool` | Whether a box and a ball overlap or touch. | `CheckCollisionBoxSphere` |
| `get_ray_collision_sphere :: (ray: Ray, center: Vector3, radius: float32) -> RayCollision` | Where a ray meets a ball. From inside, `normal` points back in. | `GetRayCollisionSphere` |
| `get_ray_collision_box :: (ray: Ray, box: BoundingBox) -> RayCollision` | Where a ray meets a box. From inside, `normal` points back in. | `GetRayCollisionBox` |
| `get_ray_collision_mesh :: (ray: Ray, mesh: Mesh, transform: Matrix) -> RayCollision` | The nearest place where a ray meets a mesh. It reads `mesh.vertices`, so keep these arrays. Empty for an unloaded mesh. | `GetRayCollisionMesh` |
| `get_ray_collision_triangle :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3) -> RayCollision` | Where a ray meets a triangle, from both sides. | `GetRayCollisionTriangle` |
| `get_ray_collision_quad :: (ray: Ray, p1: Vector3, p2: Vector3, p3: Vector3, p4: Vector3) -> RayCollision` | Where a ray meets a flat shape with 4 corners, from both sides. The corners go around it. | `GetRayCollisionQuad` |

## Sound

Guide: [Sound](README.md#sound), [pause, pitch and pan](audio-streams.md#pause-pitch-and-pan). It
works without a window. Volumes go from 0 to 1 and other numbers fail.

| Call | What it does | raylib |
| --- | --- | --- |
| `init_audio_device :: () -> bool, string` | Opens the output for sound. Fails if there is none or if it is already open. | `InitAudioDevice` |
| `close_audio_device :: ()` | Stops and frees all sounds, music and streams and closes the output. Without an open output it does no harm. | `CloseAudioDevice` |
| `is_audio_device_ready :: () -> bool` | Whether the output is open. | `IsAudioDeviceReady` |
| `set_master_volume :: (volume: float32) -> bool, string` | Volume of everything. **Sound** | `SetMasterVolume` |
| `get_master_volume :: () -> float32` | Volume of everything. 0 without an open output. | `GetMasterVolume` |
| `load_sound :: (file_name: string) -> Sound, string` | Loads a WAV, OGG, MP3, QOA or FLAC file with up to 8 channels. Free it with `unload_sound`. **Sound** | `LoadSound` |
| `load_sound_from_wave :: (wave: Wave) -> Sound, string` | A sound with a copy of the samples, for up to 8 channels. You can free the wave right away. Free the sound with `unload_sound`. **Sound** | `LoadSoundFromWave` |
| `load_sound_alias :: (source: Sound) -> Sound, string` | A second sound with the same samples, to play one sound over itself. The original can go first. Free it with `unload_sound_alias`. **Sound** | `LoadSoundAlias` |
| `is_sound_valid :: (sound: Sound) -> bool` | Whether the sound is loaded. | `IsSoundValid` |
| `update_sound :: (sound: Sound, data: [] u8, frame_count: int) -> bool, string` | Stops the sound and replaces its first `frame_count` frames. `data` is `float32` with the channels of `sound.stream`. Aliases play it from their next start. Fails if the sound is not loaded, for more frames than it has and if `data` is too short. | `UpdateSound` |
| `unload_sound :: (sound: Sound) -> bool, string` | Stops the sound and frees it. Fails if it is not loaded. | `UnloadSound` |
| `unload_sound_alias :: (alias: Sound) -> bool, string` | Stops the second sound and frees it. Fails if it is not loaded. | `UnloadSoundAlias` |
| `play_sound :: (sound: Sound) -> bool, string` | Plays the sound from its start, also if it still plays. Fails if it is not loaded. | `PlaySound` |
| `stop_sound :: (sound: Sound) -> bool, string` | Stops the sound. Fails if it is not loaded. | `StopSound` |
| `pause_sound :: (sound: Sound) -> bool, string` | Pauses the sound where it is, with a short fade. Does nothing to a silent sound. Fails if it is not loaded. | `PauseSound` |
| `resume_sound :: (sound: Sound) -> bool, string` | Goes on after `pause_sound`. Fails if the sound is not loaded. | `ResumeSound` |
| `is_sound_playing :: (sound: Sound) -> bool` | Whether the sound still plays. `false` during a pause. | `IsSoundPlaying` |
| `set_sound_volume :: (sound: Sound, volume: float32) -> bool, string` | Volume of one sound. It stays for later plays. Fails if the sound is not loaded. | `SetSoundVolume` |
| `set_sound_pitch :: (sound: Sound, pitch: float32) -> bool, string` | 1 is the recorded sound, 2 an octave higher and twice as fast. It stays for later plays. Fails if the sound is not loaded, and unless `pitch` is above 0 and up to 1000. | `SetSoundPitch` |
| `set_sound_pan :: (sound: Sound, pan: float32) -> bool, string` | -1 is left, 0 the middle and 1 right. Numbers beyond count as the nearest end. It stays for later plays. Fails if the sound is not loaded. | `SetSoundPan` |

## Music

Guide: [Music](music.md). Music is decoded while it plays. All calls with `music` need music
that is loaded. Without it they return an error, `false` or 0.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_music_stream :: (file_name: string) -> Music, string` | Opens a WAV, OGG, MP3, QOA, FLAC, XM or MOD file. The file stays in memory. Free it with `unload_music_stream`. **Sound** | `LoadMusicStream` |
| `load_music_stream_from_memory :: (file_type: string, data: [] u8) -> Music, string` | Music from the bytes of a file. Keep `data` until the music is unloaded. `file_type` is the ending, such as `".ogg"`. It counts only if the first bytes are unknown. **Sound** | `LoadMusicStreamFromMemory` |
| `is_music_valid :: (music: Music) -> bool` | Whether the music is loaded. | `IsMusicValid` |
| `unload_music_stream :: (music: Music) -> bool, string` | Stops the music and frees it. Fails in a callback. | `UnloadMusicStream` |
| `play_music_stream :: (music: Music) -> bool, string` | Plays from the start, from the last jump, or goes on after a pause. Call `update_music_stream` after it. | `PlayMusicStream` |
| `is_music_stream_playing :: (music: Music) -> bool` | Whether the music plays. `false` during a pause and after the last sample was heard. | `IsMusicStreamPlaying` |
| `update_music_stream :: (music: Music) -> bool, string` | Decodes the next part if a buffer is free. Call it in every pass of your loop. Gives the reason once if the file is damaged at this place. The music then ends there. | `UpdateMusicStream` |
| `stop_music_stream :: (music: Music) -> bool, string` | Stops and goes back to the start. | `StopMusicStream` |
| `pause_music_stream :: (music: Music) -> bool, string` | Pauses with a short fade and keeps the place. | `PauseMusicStream` |
| `resume_music_stream :: (music: Music) -> bool, string` | Goes on after `pause_music_stream`. | `ResumeMusicStream` |
| `seek_music_stream :: (music: Music, position: float32) -> bool, string` | Goes to the exact sample at `position` in seconds. Fails outside of the music and for XM and MOD files. | `SeekMusicStream` |
| `set_music_volume :: (music: Music, volume: float32) -> bool, string` | Volume of one music, from 0 to 1. | `SetMusicVolume` |
| `set_music_pitch :: (music: Music, pitch: float32) -> bool, string` | As `set_sound_pitch`. | `SetMusicPitch` |
| `set_music_pan :: (music: Music, pan: float32) -> bool, string` | As `set_sound_pan`. | `SetMusicPan` |
| `get_music_time_length :: (music: Music) -> float32` | Length in seconds. | `GetMusicTimeLength` |
| `get_music_time_played :: (music: Music) -> float32` | The place that is heard now, in seconds. | `GetMusicTimePlayed` |

## Audio streams

Guide: [Streams, callbacks and effects](audio-streams.md). A stream plays samples that your
program computes. All calls with a `stream` fail if it is not loaded.

| Call | What it does | raylib |
| --- | --- | --- |
| `set_audio_stream_buffer_size_default :: (size: int)` | Frames in each buffer of the streams and the music you load after it. 0 is the usual size. | `SetAudioStreamBufferSizeDefault` |
| `load_audio_stream :: (sample_rate: int, sample_size: int, channels: int) -> AudioStream, string` | A stream with 8, 16 or 32 bits and 1 or 2 channels. Free it with `unload_audio_stream`. **Sound** | `LoadAudioStream` |
| `is_audio_stream_valid :: (stream: AudioStream) -> bool` | Whether the stream is loaded. | `IsAudioStreamValid` |
| `unload_audio_stream :: (stream: AudioStream) -> bool, string` | Stops the stream and frees it. Its callback and processors do not run any more. | `UnloadAudioStream` |
| `update_audio_stream :: (stream: AudioStream, data: [] u8, frame_count: int) -> bool, string` | Fills a free buffer. Silence follows a short block. Fails if no buffer is free, for more frames than a buffer has and if `data` is too short. | `UpdateAudioStream` |
| `is_audio_stream_processed :: (stream: AudioStream) -> bool` | Whether a buffer is free. | `IsAudioStreamProcessed` |
| `play_audio_stream :: (stream: AudioStream) -> bool, string` | Starts with empty buffers, so fill them after this call. | `PlayAudioStream` |
| `pause_audio_stream :: (stream: AudioStream) -> bool, string` | Pauses with a short fade. The buffers keep their samples. | `PauseAudioStream` |
| `resume_audio_stream :: (stream: AudioStream) -> bool, string` | Goes on after `pause_audio_stream`. | `ResumeAudioStream` |
| `is_audio_stream_playing :: (stream: AudioStream) -> bool` | Whether the stream plays, also while its buffers are empty. `false` during a pause. | `IsAudioStreamPlaying` |
| `stop_audio_stream :: (stream: AudioStream) -> bool, string` | Stops the stream and empties its buffers. | `StopAudioStream` |
| `set_audio_stream_volume :: (stream: AudioStream, volume: float32) -> bool, string` | Volume of one stream, from 0 to 1. | `SetAudioStreamVolume` |
| `set_audio_stream_pitch :: (stream: AudioStream, pitch: float32) -> bool, string` | As `set_sound_pitch`. | `SetAudioStreamPitch` |
| `set_audio_stream_pan :: (stream: AudioStream, pan: float32) -> bool, string` | As `set_sound_pan`. | `SetAudioStreamPan` |
| `set_audio_stream_callback :: (stream: AudioStream, callback: AudioCallback, user_data: *void = null) -> bool, string` | The stream asks `callback` for its samples. `null` takes the callback away. The old one does not run any more. Fails in a callback. | `SetAudioStreamCallback` |
| `attach_audio_stream_processor :: (stream: AudioStream, processor: AudioCallback, user_data: *void = null) -> bool, string` | `processor` changes the samples of one stream, or of a sound with `sound.stream`. It runs before volume and pan. | `AttachAudioStreamProcessor` |
| `detach_audio_stream_processor :: (stream: AudioStream, processor: AudioCallback) -> bool, string` | Takes it away. It does not run any more. Fails if it is not attached and in a callback. | `DetachAudioStreamProcessor` |
| `attach_audio_mixed_processor :: (processor: AudioCallback, user_data: *void = null) -> bool, string` | `processor` changes the sum of all sounds, before the master volume. **Sound** | `AttachAudioMixedProcessor` |
| `detach_audio_mixed_processor :: (processor: AudioCallback) -> bool, string` | Takes it away. It does not run any more. Fails if it is not attached and in a callback. **Sound** | `DetachAudioMixedProcessor` |

## Waves

Guide: [Waves](waves.md). These calls need neither a window nor an open device.

| Call | What it does | raylib |
| --- | --- | --- |
| `load_wave :: (file_name: string) -> Wave, string` | Loads a WAV, OGG, MP3, QOA or FLAC file. MP3 files give `float32` samples, the others 16 bits. Fails for a damaged file [if the damage can be found](waves.md#damaged-and-cut-files). Free it with `unload_wave`. | `LoadWave` |
| `load_wave_from_memory :: (file_type: string, file_data: [] u8) -> Wave, string` | A wave from the bytes of a file. `file_type` is the ending, such as `".wav"`. It counts only if the first bytes are unknown. Free it with `unload_wave`. | `LoadWaveFromMemory` |
| `is_wave_valid :: (wave: Wave) -> bool` | Whether the length, the format and the data fit together. | `IsWaveValid` |
| `unload_wave :: (wave: Wave)` | Frees the samples. Does nothing to a wave that borrows them. Call it once. | `UnloadWave` |
| `wave_copy :: (wave: Wave) -> Wave, string` | A second wave with samples of its own. Free it with `unload_wave`. | `WaveCopy` |
| `wave_crop :: (wave: *Wave, init_frame: int, final_frame: int) -> bool, string` | Keeps the frames from `init_frame` up to the one before `final_frame`. Fails if the wave does not have them or borrows its samples. | `WaveCrop` |
| `wave_format :: (wave: *Wave, sample_rate: int, sample_size: int, channels: int) -> bool, string` | Changes the rate, the bits of a sample (8, 16 or 32) and the channels. Fails if the wave borrows its samples. | `WaveFormat` |
| `load_wave_samples :: (wave: Wave) -> [] float32, string` | All samples as numbers from -1 to 1. Free them with `array_free`. | `LoadWaveSamples` |
| `export_wave :: (wave: Wave, file_name: string) -> bool, string` | Saves a wave. The ending chooses wav, qoa or raw. Fails for other endings, and for qoa if the samples do not have 16 bits. If the write breaks off, for example on a full disk, the old file is lost. | `ExportWave` |
| `export_wave_as_code :: (wave: Wave, file_name: string) -> bool, string` | Writes the samples as Jai code that you can `#load`. If the write breaks off, for example on a full disk, the old file is lost. | `ExportWaveAsCode` |

## Vectors and numbers

Guide: [Vectors](vectors.md). None of the calls for math needs a window, frees anything or
prints anything. Angles are in radians. `T` is `Vector2`, `Vector3` or `Vector4`, and both
values of a call have the same type. `+ - * /` between two vectors, between a vector and a
number, and `-v` are operators of Jai. The rows show the ones that this library adds.

| Call | What it does | raylib |
| --- | --- | --- |
| `inverse_lerp :: (value: float32, start: float32, end: float32) -> float32` | Where a number lies between two others: 0 at `start` and 1 at `end`. 0 if both are the same. | `Normalize` |
| `remap :: (value: float32, input_start: float32, input_end: float32, output_start: float32, output_end: float32) -> float32` | Moves a number from one range to another. `output_start` if the first range is empty. | `Remap` |
| `wrap :: (value: float32, low: float32, high: float32) -> float32` | Brings a number into a range by whole turns. It never gives `high`. `low` if both ends are the same. | `Wrap` |
| `nearly_equal :: (a: float32, b: float32, tolerance: float32 = 0.000001) -> bool` | Whether two numbers are almost the same. The tolerance grows with numbers above 1. | `FloatEquals` |
| `nearly_equal :: (a: Vector2, b: Vector2, tolerance: float32 = 0.000001) -> bool` | Whether all parts of two vectors are almost the same. | `Vector2Equals` |
| `nearly_equal :: (a: Vector3, b: Vector3, tolerance: float32 = 0.000001) -> bool` | Whether all parts of two vectors are almost the same. | `Vector3Equals` |
| `nearly_equal :: (a: Vector4, b: Vector4, tolerance: float32 = 0.000001) -> bool` | Whether all parts of two vectors are almost the same. | `Vector4Equals` |
| `min_components :: (a: Vector2, b: Vector2) -> Vector2` | The smaller number of each part. | `Vector2Min` |
| `min_components :: (a: Vector3, b: Vector3) -> Vector3` | The smaller number of each part. | `Vector3Min` |
| `min_components :: (a: Vector4, b: Vector4) -> Vector4` | The smaller number of each part. | `Vector4Min` |
| `max_components :: (a: Vector2, b: Vector2) -> Vector2` | The larger number of each part. | `Vector2Max` |
| `max_components :: (a: Vector3, b: Vector3) -> Vector3` | The larger number of each part. | `Vector3Max` |
| `max_components :: (a: Vector4, b: Vector4) -> Vector4` | The larger number of each part. | `Vector4Max` |
| `clamp_components :: (v: $T, low: T, high: T) -> T` | Keeps each part between the parts of two others. | `Vector2Clamp`, `Vector3Clamp` |
| `clamp_length :: (v: $T, low: float32, high: float32) -> T` | Keeps the direction and limits the length. Zero stays zero. | `Vector2ClampValue`, `Vector3ClampValue` |
| `move_towards :: (v: $T, target: T, max_distance: float32) -> T` | One step towards a point, at most this far. It stops there. | `Vector2MoveTowards`, `Vector3MoveTowards`, `Vector4MoveTowards` |
| `reflect :: (v: $T, normal: T) -> T` | Bounces a direction off a surface. `normal` needs the length 1. | `Vector2Reflect`, `Vector3Reflect` |
| `refract :: (v: $T, normal: T, ratio: float32) -> T` | Bends a direction at the surface of glass or water. Both need the length 1. Zero if nothing goes through. | `Vector2Refract`, `Vector3Refract` |
| `cubic_hermite :: (start: $T, start_tangent: T, end: T, end_tangent: T, amount: float32) -> T` | Point on a curve with a direction at each end. | `Vector3CubicHermite` |
| `signed_angle :: (from: Vector2, to: Vector2) -> float32` | Angle from one direction to another, from -π to π. Positive from +X to +Y. 0 for a zero vector. | `Vector2Angle` |
| `line_angle :: (start: Vector2, end: Vector2) -> float32` | Direction of a line, with Y up. 0 if both points are the same. | `Vector2LineAngle` |
| `angle_between :: (a: Vector3, b: Vector3) -> float32` | Angle between two directions, from 0 to π. 0 for a zero vector. | `Vector3Angle` |
| `cross :: (a: Vector2, b: Vector2) -> float32` | Signed area between two directions. | `Vector2CrossProduct` |
| `perpendicular :: (v: Vector3) -> Vector3` | A direction at a right angle. Its length is not 1. | `Vector3Perpendicular` |
| `project_onto :: (v: $T, axis: T) -> T` | The part of `v` along an axis. Zero for a zero axis. | `Vector3Project` |
| `reject_from :: (v: $T, axis: T) -> T` | The part of `v` at a right angle to an axis. `v` for a zero axis. | `Vector3Reject` |
| `orthonormalize :: (primary: Vector3, secondary: Vector3) -> Vector3, Vector3` | Two directions of length 1 at a right angle. The first one follows `primary`. | `Vector3OrthoNormalize` |
| `barycentric :: (point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3, bool` | How much each corner counts for a point in a triangle. Zero and `false` if the corners lie on a line. | `Vector3Barycenter` |
| `vector2_transform :: (v: Vector2, mat: Matrix) -> Vector2` | Moves a point by a matrix. | `Vector2Transform` |
| `vector3_transform :: (v: Vector3, mat: Matrix) -> Vector3` | Moves a point by a matrix. | `Vector3Transform` |
| `vector3_rotate_by_quaternion :: (v: Vector3, q: Quaternion) -> Vector3` | Turns a vector. A quaternion of another length than 1 also scales it. | `Vector3RotateByQuaternion` |
| `vector3_rotate_by_axis_angle :: (v: Vector3, axis: Vector3, angle: float32) -> Vector3` | Turns a vector around an axis. A zero axis changes nothing. | `Vector3RotateByAxisAngle` |
| `vector3_unproject :: (source: Vector3, projection: Matrix, view: Matrix) -> Vector3, bool` | Point in the world for a point of the picture from -1 to 1. Zero and `false` if a matrix has no inverse. | `Vector3Unproject` |
| `operator + :: (v: Vector2, scalar: float32) -> Vector2 #symmetric` | Adds a number to each part, in both orders. | `Vector2AddValue` |
| `operator + :: (v: Vector3, scalar: float32) -> Vector3 #symmetric` | Adds a number to each part, in both orders. | `Vector3AddValue` |
| `operator + :: (v: Vector4, scalar: float32) -> Vector4 #symmetric` | Adds a number to each part, in both orders. | `Vector4AddValue` |
| `operator - :: (v: Vector2, scalar: float32) -> Vector2` | Subtracts a number from each part. | `Vector2SubtractValue` |
| `operator - :: (v: Vector3, scalar: float32) -> Vector3` | Subtracts a number from each part. | `Vector3SubtractValue` |
| `operator - :: (v: Vector4, scalar: float32) -> Vector4` | Subtracts a number from each part. | `Vector4SubtractValue` |
| `operator - :: (scalar: float32, v: Vector2) -> Vector2` | Subtracts each part from a number. | Not in raylib |
| `operator - :: (scalar: float32, v: Vector3) -> Vector3` | Subtracts each part from a number. | Not in raylib |
| `operator - :: (scalar: float32, v: Vector4) -> Vector4` | Subtracts each part from a number. | Not in raylib |

## Matrices

Guide: [Matrices and quaternions](matrices.md). `Matrix.{}` is all zeros, start with
`matrix_identity()`. `a * b` applies `b` first. A call with a `bool` gives the identity and
`false` if there is no answer.

| Call | What it does | raylib |
| --- | --- | --- |
| `matrix_identity :: () -> Matrix` | The matrix that changes nothing. | `MatrixIdentity` |
| `matrix_multiply :: (left: Matrix, right: Matrix) -> Matrix` | One matrix that applies `left` first and then `right`. | `MatrixMultiply` |
| `matrix_trace :: (mat: Matrix) -> float32` | Sum of the diagonal. | `MatrixTrace` |
| `matrix_determinant :: (mat: Matrix) -> float32` | The determinant. Use `matrix_invert` to test for an inverse. | `MatrixDeterminant` |
| `matrix_invert :: (mat: Matrix) -> Matrix, bool` | The inverse. `false` if there is none. | `MatrixInvert` |
| `matrix_translate :: (x: float32, y: float32, z: float32) -> Matrix` | A matrix that moves. | `MatrixTranslate` |
| `matrix_scale :: (x: float32, y: float32, z: float32) -> Matrix` | A matrix that scales along each axis. | `MatrixScale` |
| `matrix_rotate :: (axis: Vector3, angle: float32) -> Matrix` | A matrix that turns around an axis of any length. A zero axis gives the identity. | `MatrixRotate` |
| `matrix_rotate_x :: (angle: float32) -> Matrix` | A matrix that turns around X. | `MatrixRotateX` |
| `matrix_rotate_y :: (angle: float32) -> Matrix` | A matrix that turns around Y. | `MatrixRotateY` |
| `matrix_rotate_z :: (angle: float32) -> Matrix` | A matrix that turns around Z. | `MatrixRotateZ` |
| `matrix_rotate_xyz :: (angle: Vector3) -> Matrix` | A matrix that turns around Z, then Y, then X. | `MatrixRotateXYZ` |
| `matrix_rotate_zyx :: (angle: Vector3) -> Matrix` | A matrix that turns around X, then Y, then Z. | `MatrixRotateZYX` |
| `matrix_frustum :: (left: float64, right: float64, bottom: float64, top: float64, near_plane: float64, far_plane: float64) -> Matrix, bool` | View with perspective from the edges of the near plane. `false` for equal edges and a distance of 0. | `MatrixFrustum` |
| `matrix_perspective :: (fov_y: float64, aspect: float64, near_plane: float64, far_plane: float64) -> Matrix, bool` | View with perspective. `aspect` is width divided by height. `false` for an angle outside 0 to π and a distance of 0. | `MatrixPerspective` |
| `matrix_ortho :: (left: float64, right: float64, bottom: float64, top: float64, near_plane: float64, far_plane: float64) -> Matrix, bool` | View without perspective. `false` for equal edges. | `MatrixOrtho` |
| `matrix_look_at :: (eye: Vector3, target: Vector3, up: Vector3) -> Matrix, bool` | View from `eye` to `target`. `false` if both are the same or `up` points along the view. | `MatrixLookAt` |
| `matrix_compose :: (translation: Vector3, rotation: Quaternion, scale: Vector3) -> Matrix` | A matrix that scales, then turns, then moves. The quaternion needs the length 1. | `MatrixCompose` |
| `matrix_decompose :: (mat: Matrix) -> translation: Vector3, rotation: Quaternion, scale: Vector3, ok: bool` | The move, the turn and the scale of a matrix. If `ok` is `false`, you get parts that change nothing. | `MatrixDecompose` |

## Quaternions

Guide: [Quaternions](matrices.md#quaternions). `Quaternion.{}` changes nothing. `a * b`
applies `b` first.

| Call | What it does | raylib |
| --- | --- | --- |
| `nearly_equal :: (a: Quaternion, b: Quaternion, tolerance: float32 = 0.000001) -> bool` | Whether two quaternions are almost the same turn. `q` and `-q` count as the same. | `QuaternionEquals` |
| `quaternion_normalize :: (q: Quaternion) -> Quaternion` | The same turn with the length 1. Zero stays zero. | `QuaternionNormalize` |
| `quaternion_invert :: (q: Quaternion) -> Quaternion, bool` | The opposite turn. The identity and `false` for zero. | `QuaternionInvert` |
| `quaternion_nlerp :: (q1: Quaternion, q2: Quaternion, amount: float32) -> Quaternion` | Mixes two turns fast. It can take the longer way. | `QuaternionNlerp` |
| `quaternion_slerp :: (q1: Quaternion, q2: Quaternion, amount: float32) -> Quaternion` | Mixes two turns at an even speed on the shorter way. | `QuaternionSlerp` |
| `quaternion_cubic_hermite_spline :: (q1: Quaternion, out_tangent1: Quaternion, q2: Quaternion, in_tangent2: Quaternion, t: float32) -> Quaternion` | Point on a curve through turns. | `QuaternionCubicHermiteSpline` |
| `quaternion_from_vector3_to_vector3 :: (from: Vector3, to: Vector3) -> Quaternion` | The shortest turn from one direction to another. The identity for a zero vector. | `QuaternionFromVector3ToVector3` |
| `quaternion_from_matrix :: (mat: Matrix) -> Quaternion` | The turn in a matrix. Scale and place do not matter. | `QuaternionFromMatrix` |
| `quaternion_to_matrix :: (q: Quaternion) -> Matrix` | The matrix of a turn. The quaternion needs the length 1. | `QuaternionToMatrix` |
| `quaternion_from_axis_angle :: (axis: Vector3, angle: float32) -> Quaternion` | A turn around an axis of any length. A zero axis gives the identity. | `QuaternionFromAxisAngle` |
| `quaternion_to_axis_angle :: (q: Quaternion) -> axis: Vector3, angle: float32` | The axis with length 1 and the angle from 0 to 2π. +X and 0 for no turn. | `QuaternionToAxisAngle` |
| `quaternion_from_euler :: (pitch: float32, yaw: float32, roll: float32) -> Quaternion` | A quaternion that turns around X by `pitch`, then Y by `yaw`, then Z by `roll`. | `QuaternionFromEuler` |
| `quaternion_to_euler :: (q: Quaternion) -> Vector3` | The angles around X, Y and Z for `quaternion_from_euler`. | `QuaternionToEuler` |
| `quaternion_transform :: (q: Quaternion, mat: Matrix) -> Quaternion` | Multiplies the four numbers by a matrix. | `QuaternionTransform` |
| `operator / :: (a: Quaternion, b: Quaternion) -> Quaternion` | Divides part by part. | `QuaternionDivide` |
| `operator + :: (q: Quaternion, scalar: float32) -> Quaternion #symmetric` | Adds a number to each part, in both orders. | `QuaternionAddValue` |
| `operator - :: (q: Quaternion, scalar: float32) -> Quaternion` | Subtracts a number from each part. | `QuaternionSubtractValue` |

## 2D transforms

Not in raylib. A `Transform2` moves, turns and scales points in 2D for your own math. The
angle is in radians.

| Call | What it does | raylib |
| --- | --- | --- |
| `translation :: (offset: Vector2) -> Transform2` | A transform that moves. | Not in raylib |
| `rotation :: (radians: float32) -> Transform2` | A transform that turns. A positive angle turns +X towards +Y. | Not in raylib |
| `scaling :: (factors: Vector2) -> Transform2` | A transform that scales along each axis. | Not in raylib |
| `compose :: (outer: Transform2, inner: Transform2) -> Transform2` | One transform that applies `inner` first. | Not in raylib |
| `transform_point :: (transform: Transform2, point: Vector2) -> Vector2` | Moves a point by a transform. | Not in raylib |
| `inverse :: (transform: Transform2) -> Transform2, bool` | The transform that undoes this one. `false` if a scale is 0. | Not in raylib |

## From the Math module of Jai

These calls have the same names in Jai's `Math` module, so a program can import both.

| Call | What it does | raylib |
| --- | --- | --- |
| `dot :: (a: Quaternion, b: Quaternion) -> float`<br>`dot :: (a: Vector2, b: Vector2) -> float`<br>`dot :: (a: Vector3, b: Vector3) -> float`<br>`dot :: (a: Vector4, b: Vector4) -> float` | Dot product. | `Vector2DotProduct`, `Vector3DotProduct`, `Vector4DotProduct` |
| `cross :: (a: Vector3, b: Vector3) -> Vector3` | Direction at a right angle to both. x cross y is z. | `Vector3CrossProduct` |
| `length :: (a: Quaternion) -> float`<br>`length :: (a: Vector2) -> float`<br>`length :: (a: Vector3) -> float`<br>`length :: (a: Vector4) -> float` | Length. | `Vector2Length`, `Vector3Length`, `Vector4Length`, `QuaternionLength` |
| `length_squared :: (a: Vector2) -> float`<br>`length_squared :: (a: Vector3) -> float`<br>`length_squared :: (a: Vector4) -> float` | Length times itself. | `Vector2LengthSqr`, `Vector3LengthSqr`, `Vector4LengthSqr` |
| `distance :: (a: Vector2, b: Vector2) -> float`<br>`distance :: (a: Vector3, b: Vector3) -> float`<br>`distance :: (a: Vector4, b: Vector4) -> float` | Way between two points. | `Vector2Distance`, `Vector3Distance`, `Vector4Distance` |
| `distance_squared :: (a: Vector2, b: Vector2) -> float`<br>`distance_squared :: (a: Vector3, b: Vector3) -> float`<br>`distance_squared :: (a: Vector4, b: Vector4) -> float` | Way between two points times itself. | `Vector2DistanceSqr`, `Vector3DistanceSqr`, `Vector4DistanceSqr` |
| `normalize :: (v: $T/MyVectors, epsilon: float = 0.0, fallback := T.{}) -> T` | The same direction with the length 1. A zero vector gives `fallback`, which is zero, or the identity for a quaternion. | `Vector2Normalize`, `Vector3Normalize`, `Vector4Normalize` |
| `lerp :: (a: Quaternion, b: Quaternion, t: float) -> Quaternion`<br>`lerp :: (a: float, b: float, t: float) -> float`<br>`lerp :: (a: Vector2, b: Vector2, t: float) -> Vector2`<br>`lerp :: (a: Vector3, b: Vector3, t: float) -> Vector3`<br>`lerp :: (a: Vector4, b: Vector4, t: float) -> Vector4` | Mixes two values: 0 gives the first and 1 the second. Other numbers go beyond. | `Lerp`, `Vector2Lerp`, `Vector3Lerp`, `Vector4Lerp`, `QuaternionLerp` |
| `slerp :: (start: Quaternion, end: Quaternion, t: float) -> Quaternion` | Mixes two turns at an even speed on the shorter way. Both need the length 1. `quaternion_slerp` takes any length. | Not in raylib |
| `rotate :: (v: Vector3, q: Quaternion) -> Vector3`<br>`rotate :: (v: Vector2, theta: float) -> Vector2` | Turns a vector by an angle or by a quaternion of length 1. A positive angle turns +X towards +Y. | `Vector2Rotate` |
| `transpose :: (m: Matrix4) -> Matrix4` | Swaps rows and columns. | `MatrixTranspose` |

## What Jai already has

For these raylib functions the library has no call of its own. The names come from Jai's
modules `Basic`, `File`, `File_Utilities`, `String`, `System` and `Math`. The guide for
paths [shows how to import them](paths.md#what-jai-already-has).

| raylib | In Jai | Note |
| --- | --- | --- |
| `UnloadRandomSequence` | `array_free(sequence)` | From `Basic`. |
| `MemAlloc` | `NewArray(size, u8)` | From `Basic`. The bytes are zero. |
| `MemRealloc` | `realloc(memory, size, old_size)` | From `Basic`. It needs the old size. |
| `MemFree` | `free(memory)` | From `Basic`. `array_free` for an array. |
| `UnloadFileData` | `array_free(data)` | From `Basic`. |
| `UnloadFileText` | `free(text)` | From `Basic`. |
| `FileRename` | `File.file_move(old, new)` | From `File`, imported as `File :: #import "File";`. It fails when `new` exists. The library's own `file_move` would replace it. |
| `FileRemove` | `file_delete(path)` | From `File`. |
| `FileExists` | `file_exists(path)` | From `File_Utilities`. |
| `DirectoryExists`, `IsPathDirectory` | `is_directory(path)` | From `File_Utilities`. |
| `GetFileLength` | `file_modtime_and_size(path)` | From `File_Utilities`. The length is the second result. |
| `GetFileModTime` | `file_modtime_and_size(path)` | From `File_Utilities`. The [paths guide](paths.md#what-jai-already-has) turns the time into seconds. |
| `GetFileExtension` | `path_extension(path)` | From `String`. Without the dot, and only [from the file name](paths.md#what-jai-already-has). |
| `GetFileName` | `path_filename(path)` | From `String`. |
| `GetFileNameWithoutExt` | `basename(path)` | From `String`. |
| `GetDirectoryPath` | `path_strip_filename(path)` | From `String`. The separator at the end stays. It is empty for a name without a directory. |
| `GetWorkingDirectory` | `get_working_directory()` | From `Basic`. Free the text with `free`. |
| `GetApplicationDirectory` | `path_strip_filename(get_path_of_running_executable())` | From `String` and `System`. The text lives in temporary storage. |
| `MakeDirectory` | `make_directory_if_it_does_not_exist(path, recursive = true)` | From `File`. |
| `ChangeDirectory` | `set_working_directory(path)` | From `Basic`. |
| `IsPathFile` | `directory, exists := is_directory(path)` | From `File_Utilities`. It is a file if `exists && !directory`. |
| `UnloadImageColors` | `array_free(colors)` | From `Basic`. |
| `UnloadImagePalette` | `array_free(palette)` | From `Basic`. |
| `UnloadUTF8` | `free(text)` | From `Basic`. |
| `UnloadCodepoints`, `UnloadTextLines` | `array_free(list)` | From `Basic`. |
| `TextCopy` | `copy_string(text)` | From `Basic`. Free the text with `free`. |
| `UnloadWaveSamples` | `array_free(samples)` | From `Basic`. |
| `TextIsEqual` | `a == b` | Compares the contents. |
| `TextLength` | `text.count` | In bytes, as in raylib. |
| `TextFormat` | `tprint(format, ..args)` | From `Basic`. The format uses `%` for every value. The text lives in temporary storage. |
| `TextAppend` | `append(*builder, text)` | From `Basic`, with a `String_Builder`. The guide shows it, also [for a buffer of a fixed size](strings.md#what-jai-already-has). |
| `Clamp` | `clamp(value, low, high)` | From `Basic`. |
| `Vector2Zero` | `Vector2.{}` |  |
| `Vector2One` | `Vector2.{1, 1}` |  |
| `Vector2Add`, `Vector3Add`, `Vector4Add`, `MatrixAdd`, `QuaternionAdd` | `a + b` |  |
| `Vector2Subtract`, `Vector3Subtract`, `Vector4Subtract`, `MatrixSubtract`, `QuaternionSubtract` | `a - b` |  |
| `Vector2Scale`, `Vector3Scale`, `Vector4Scale` | `v * scalar` |  |
| `Vector2Multiply`, `Vector3Multiply`, `Vector4Multiply`, `QuaternionMultiply` | `a * b` |  |
| `Vector2Negate`, `Vector3Negate`, `Vector4Negate` | `-v` |  |
| `Vector2Divide`, `Vector3Divide`, `Vector4Divide` | `a / b` |  |
| `Vector2Invert`, `Vector3Invert`, `Vector4Invert` | `1 / v` |  |
| `Vector3Zero` | `Vector3.{}` |  |
| `Vector3One` | `Vector3.{1, 1, 1}` |  |
| `Vector3ToFloatV` | `(cast(*[3] float32) *v).*` |  |
| `Vector4Zero` | `Vector4.{}` |  |
| `Vector4One` | `Vector4.{1, 1, 1, 1}` |  |
| `MatrixMultiplyValue` | `matrix * scalar` |  |
| `MatrixToFloatV` | `transpose(matrix).floats` | The same order as in raymath. `floats` alone goes row by row. |
| `QuaternionIdentity` | `Quaternion.{}` |  |
| `QuaternionScale` | `q * scalar` |  |

## Calls in modules of their own

These calls are rarely needed, so a program imports them separately.

`effects :: #import "mrknlib/effects";` for an effect in HLSL that you
build with the option [`-Effect`](names.md#drawing). With Vulkan,
[your own shaders](shaders.md) can do more.

| Call | What it does | raylib |
| --- | --- | --- |
| `begin_effect :: (parameters: [4] float32) -> bool, string` | Draws 2D shapes, textures and texts with your effect. `parameters` are four numbers for it. Fails inside another effect, a 3D view or your own shader, and for numbers that are not finite. **Frame** | Not in raylib |
| `end_effect :: () -> bool, string` | Ends the effect. Fails if none is open. | Not in raylib |

`sdl_events :: #import "mrknlib/sdl_events";` for a program that
[reads the SDL events itself](events.md) after `init_window_for_host_events`.

| Call | What it does | raylib |
| --- | --- | --- |
| `begin_poll :: () -> bool` | Starts to take the events of a new frame. `false` after `init_window`, and if it already started. | Not in raylib |
| `forward_event :: (event: *SDL_Event) -> bool` | Gives one event to the library. `false` outside of `begin_poll` and `end_poll`, and for `null`. | Not in raylib |
| `end_poll :: () -> bool` | Ends the events of this frame. `false` if `begin_poll` is missing. | Not in raylib |

## Types

A field with `=` starts with this value, every other one is zero or empty.

| Declaration | What it is | raylib |
| --- | --- | --- |
| `Vector2 :: Math.Vector2` | The numbers `x` and `y`. The type of Jai's `Math`. | `Vector2` |
| `Vector3 :: Math.Vector3` | The numbers `x`, `y` and `z`. The type of Jai's `Math`. | `Vector3` |
| `Vector4 :: Math.Vector4` | The numbers `x`, `y`, `z` and `w`. The type of Jai's `Math`. | `Vector4` |
| `Quaternion :: Math.Quaternion` | A turn in 3D as `x`, `y`, `z` and `w`. It starts as no turn. The type of Jai's `Math`. | `Quaternion` |
| `Matrix :: Math.Matrix4` | 4 by 4 numbers, `_11` to `_44`, first the row and then the column. It starts with zeros. The type of Jai's `Math`. | `Matrix` |
| `Color :: struct { r, g, b: u8; a: u8 = 255; }` | Red, green, blue and alpha from 0 to 255. | `Color` |
| `Rectangle :: struct { x, y, width, height: float32; }` | Top left corner and size. | `Rectangle` |
| `Transform2 :: struct { x_axis: Vector2 = .{1, 0}; y_axis: Vector2 = .{0, 1}; offset: Vector2; }` | A move, a turn and a scale in 2D, for [2D transforms](#2d-transforms). | Not in raylib |
| `Image :: struct { data: [] u8; width: s32; height: s32; mipmaps: s32 = 1; format: PixelFormat = .UNCOMPRESSED_R8G8B8A8; allocator: Allocator; }` | Pixels in memory. An image without an `allocator` borrows its pixels. | `Image` |
| `Texture2D :: struct { id: u64; width, height: s32; mipmaps: s32 = 1; format: PixelFormat = .UNCOMPRESSED_R8G8B8A8; }` | A picture on the graphics card. `id` is 0 if it is not loaded. | `Texture2D`, `Texture` |
| `TextureCubemap :: Texture2D` | Six pictures around a point. | `TextureCubemap` |
| `RenderTexture2D :: struct { id: u64; texture: Texture2D; depth: Texture2D; }` | A picture that you can draw into. `texture` is the picture. `depth` shows [how far away things are](textures.md#the-depth-of-a-render-texture). | `RenderTexture2D`, `RenderTexture` |
| `NPatchInfo :: struct { source: Rectangle; left, top, right, bottom: s32; layout: NPatchLayout; }` | Borders for `draw_texture_npatch`, in pixels. | `NPatchInfo` |
| `Font :: struct { id: u64; base_size: s32; glyph_padding: s32; texture: Texture2D; recs: [] Rectangle; glyphs: [] GlyphInfo; }` | A loaded font: its size, the free space around each glyph, one texture with all glyphs, their places in it, and the glyphs. | `Font` |
| `FontType :: enum { DEFAULT; BITMAP; SDF; }` | How `load_font_data` draws glyphs: smooth, each pixel on or off, or the distance from the edge. | `FontType` |
| `GlyphInfo :: struct { value: s32; offset_x, offset_y: s32; advance_x: s32; image: Image; }` | A character: its codepoint, where its picture starts, how far the next one is, and the picture. | `GlyphInfo` |
| `TextMetrics :: struct { width, height: float32; first_baseline, line_height: float32; line_count, fallback_count: s64; }` | What `measure_text_lines` gives. | Not in raylib |
| `Camera2D :: struct { offset: Vector2; target: Vector2; rotation: float32; zoom: float32 = 1; }` | `target` in the world is shown at `offset` in the window. | `Camera2D` |
| `Camera3D :: struct { position: Vector3; target: Vector3; up: Vector3 = .{0, 1, 0}; fovy: float32 = 45; projection: CameraProjection = .PERSPECTIVE; }` | Place, target, direction up and angle of view in degrees. Without perspective, `fovy` is the visible height. | `Camera3D` |
| `Camera :: Camera3D` | The same as `Camera3D`. | `Camera` |
| `Shader :: struct { id: u64; locs: [] s32; }` | A loaded shader. `locs` has a place for each `ShaderLocationIndex`. | `Shader` |
| `Mesh :: struct { vertex_count: s64; triangle_count: s64; vertices: [] float32; texcoords: [] float32; texcoords2: [] float32; normals: [] float32; tangents: [] float32; colors: [] u8; indices: [] u32; bone_count: s64; bone_indices: [] u8; bone_weights: [] float32; anim_vertices: [] float32; anim_normals: [] float32; id: u64; }` | Corners and triangles, 3 numbers for a vertex, 2 for a texture coordinate, 4 for a color. `id` is 0 before `upload_mesh`. | `Mesh` |
| `Material :: struct { shader: Shader; maps: [] MaterialMap; params: [4] float32; id: u64; }` | A shader and the maps that it uses. | `Material` |
| `MaterialMap :: struct { texture: Texture2D; color: Color; value: float32; }` | A texture, a color and a number. | `MaterialMap` |
| `Model :: struct { transform: Matrix = Math.Matrix4_Identity; meshes: [] Mesh; materials: [] Material; mesh_material: [] s64; skeleton: ModelSkeleton; current_pose: ModelAnimPose; bone_matrices: [] Matrix; id: u64; }` | Meshes, materials and bones. `mesh_material` has the number of the material for each mesh. | `Model` |
| `ModelSkeleton :: struct { bones: [] BoneInfo; bind_pose: ModelAnimPose; }` | The bones of a model and where they rest. | `ModelSkeleton` |
| `BoneInfo :: struct { name: string; parent: s64; }` | Name of a bone and the number of the one above it. | `BoneInfo` |
| `Transform :: struct { translation: Vector3; rotation: Quaternion; scale: Vector3 = .{1, 1, 1}; }` | A move, a turn and a scale, such as the place of a bone. | `Transform` |
| `ModelAnimPose :: [] Transform` | One place for each bone. | `ModelAnimPose` |
| `ModelAnimation :: struct { name: string; bone_count: s64; keyframe_poses: [] ModelAnimPose; id: u64; }` | One pose for each frame. | `ModelAnimation` |
| `Ray :: struct { position: Vector3; direction: Vector3; }` | A start and a direction. | `Ray` |
| `RayCollision :: struct { hit: bool; distance: float32; point: Vector3; normal: Vector3; }` | Where a ray hit, how far away, and the direction out of the surface. | `RayCollision` |
| `BoundingBox :: struct { min: Vector3; max: Vector3; }` | Two opposite corners of a box. | `BoundingBox` |
| `AudioStream :: struct { id: u64; sample_rate: u32; sample_size: u32; channels: u32; }` | Rate, bits and channels of a sound or a stream. | `AudioStream` |
| `Music :: struct { stream: AudioStream; frame_count: u32; looping: bool; }` | Music that is decoded while it plays. `looping` belongs to your copy and is true after loading. | `Music` |
| `Sound :: struct { stream: AudioStream; frame_count: u32; }` | A loaded sound. Its length in seconds is `frame_count` divided by `stream.sample_rate`. | `Sound` |
| `Wave :: struct { frame_count: u32; sample_rate: u32; sample_size: u32; channels: u32; data: [] u8; allocator: Allocator; }` | A sound in memory. A frame has one sample for each channel. A wave without an `allocator` borrows its samples. | `Wave` |
| `KeyState :: struct { pressed: bool; held: bool; released: bool; press_count: u32; }` | What `key_state` and its relatives give. | Not in raylib |
| `AutomationEvent :: struct { type: AutomationEventType; frame: s64; seconds: float64; source: u32; code: u32; x, y: float32; motion_x, motion_y: float32; skips_gestures: bool; }` | One recorded event. | `AutomationEvent` |
| `AutomationEventList :: struct { events: [..] AutomationEvent; }` | A recording. | `AutomationEventList` |
| `FrameOwner :: struct { status: FrameStatus; generation: u64; }` | What `begin_frame` gives. It belongs to one frame. | Not in raylib |
| `FrameStats :: struct { rectangle_calls: s64; native_draws: s64; }` | What `frame_stats` gives. | Not in raylib |
| `RendererInfo :: struct { backend: RendererBackend; active: bool; format: SwapchainFormat; device_name: string; width, height: u32; }` | What `renderer_info` gives. `width` and `height` are the picture in pixels. | Not in raylib |
| `VrDeviceInfo :: struct { h_resolution: s32; v_resolution: s32; h_screen_size: float32; v_screen_size: float32; eye_to_screen_distance: float32; lens_separation_distance: float32; interpupillary_distance: float32; lens_distortion_values: [4] float32; chroma_ab_correction: [4] float32; }` | The resolution, sizes and lenses of a headset. Lengths are in meters. | `VrDeviceInfo` |
| `VrStereoConfig :: struct { projection: [2] Matrix; view_offset: [2] Matrix; left_lens_center: [2] float32; right_lens_center: [2] float32; left_screen_center: [2] float32; right_screen_center: [2] float32; scale: [2] float32; scale_in: [2] float32; }` | What `load_vr_stereo_config` calculates. The left eye is the first one. The other numbers are for a shader that bends the picture for the lenses. | `VrStereoConfig` |

## Callbacks

`user_data` is what you gave to the `set_` call.

| Declaration | What it is | raylib |
| --- | --- | --- |
| `LoadFileDataCallback :: #type (file_name: string, user_data: *void) -> data: [] u8, ok: bool` | For `set_load_file_data_callback`. Return a copy from the allocator of the context, because the caller frees it. | `LoadFileDataCallback` |
| `SaveFileDataCallback :: #type (file_name: string, data: [] u8, user_data: *void) -> bool` | For `set_save_file_data_callback`. | `SaveFileDataCallback` |
| `LoadFileTextCallback :: #type (file_name: string, user_data: *void) -> text: string, ok: bool` | For `set_load_file_text_callback`. Return a copy from the allocator of the context, because the caller frees it. | `LoadFileTextCallback` |
| `SaveFileTextCallback :: #type (file_name: string, text: string, user_data: *void) -> bool` | For `set_save_file_text_callback`. | `SaveFileTextCallback` |
| `TraceLogCallback :: #type (level: TraceLogLevel, message: string)` | For `set_trace_log_callback`. `message` is in temporary storage. | `TraceLogCallback` |
| `AudioCallback :: #type (buffer_data: *void, frames: u32, user_data: *void)` | For `set_audio_stream_callback` and the `attach` calls. It runs on another thread and [may not do everything](audio-streams.md#what-a-callback-may-do). A processor gets two `float32` for each frame. | `AudioCallback` |

## Enums

The values have the names of raylib without the part in front, so `KEY_SPACE` is `.SPACE`.
Values with a dot in front need no name of the enum: `is_key_down(.SPACE)`.

| Declaration | What it is | raylib |
| --- | --- | --- |
| `ConfigFlags :: enum_flags u32 { FULLSCREEN_MODE :: 0x2; WINDOW_RESIZABLE :: 0x4; WINDOW_UNDECORATED :: 0x8; WINDOW_TRANSPARENT :: 0x10; MSAA_4X_HINT :: 0x20; VSYNC_HINT :: 0x40; WINDOW_HIDDEN :: 0x80; WINDOW_ALWAYS_RUN :: 0x100; WINDOW_MINIMIZED :: 0x200; WINDOW_MAXIMIZED :: 0x400; WINDOW_UNFOCUSED :: 0x800; WINDOW_TOPMOST :: 0x1000; WINDOW_HIGHDPI :: 0x2000; WINDOW_MOUSE_PASSTHROUGH :: 0x4000; BORDERLESS_WINDOWED_MODE :: 0x8000; INTERLACED_HINT :: 0x1_0000; }` | What a window can be. Join several with a vertical bar. | `ConfigFlags` |
| `TraceLogLevel :: enum { ALL; TRACE; DEBUG; INFO; WARNING; ERROR; FATAL; NONE; }` | How important a message is. | `TraceLogLevel` |
| [`KeyboardKey`](platform/keys.jai) | The keys, named after their place on a keyboard from the USA. | `KeyboardKey` |
| `MouseButton :: enum u8 { LEFT; RIGHT; MIDDLE; SIDE; EXTRA; FORWARD; BACK; }` | The buttons of the mouse. | `MouseButton` |
| `MouseCursor :: enum u8 { DEFAULT; ARROW; IBEAM; CROSSHAIR; POINTING_HAND; RESIZE_EW; RESIZE_NS; RESIZE_NWSE; RESIZE_NESW; RESIZE_ALL; NOT_ALLOWED; }` | The shapes of the cursor. | `MouseCursor` |
| [`GamepadButton`](platform/gamepads.jai) | The buttons of a gamepad, named after their place. | `GamepadButton` |
| `GamepadAxis :: enum u32 { LEFT_X :: SDL_GAMEPAD_AXIS_LEFTX; LEFT_Y :: SDL_GAMEPAD_AXIS_LEFTY; RIGHT_X :: SDL_GAMEPAD_AXIS_RIGHTX; RIGHT_Y :: SDL_GAMEPAD_AXIS_RIGHTY; LEFT_TRIGGER :: SDL_GAMEPAD_AXIS_LEFT_TRIGGER; RIGHT_TRIGGER :: SDL_GAMEPAD_AXIS_RIGHT_TRIGGER; }` | Two sticks and two triggers. | `GamepadAxis` |
| `Gesture :: enum_flags u32 { NONE :: 0; TAP :: 1; DOUBLETAP :: 2; HOLD :: 4; DRAG :: 8; SWIPE_RIGHT :: 16; SWIPE_LEFT :: 32; SWIPE_UP :: 64; SWIPE_DOWN :: 128; PINCH_IN :: 256; PINCH_OUT :: 512; }` | The gestures. Join several with a vertical bar. | `Gesture` |
| `CameraMode :: enum s32 { CUSTOM; FREE; ORBITAL; FIRST_PERSON; THIRD_PERSON; }` | The ways in which `update_camera` moves. | `CameraMode` |
| `CameraProjection :: enum s32 { PERSPECTIVE; ORTHOGRAPHIC; }` | With and without perspective. | `CameraProjection` |
| `BlendMode :: enum s32 { ALPHA; ADDITIVE; MULTIPLIED; ADD_COLORS; SUBTRACT_COLORS; ALPHA_PREMULTIPLY; CUSTOM; CUSTOM_SEPARATE; }` | The ways in which colors mix. | `BlendMode` |
| [`BlendFactor`](renderer_types/module.jai) | Numbers for `set_blend_factors`. | `RL_SRC_ALPHA` and others from rlgl.h |
| `BlendEquation :: enum s32 { ADD :: 0x8006; MIN; MAX; SUBTRACT :: 0x800A; REVERSE_SUBTRACT; }` | How the two parts are joined. | `RL_FUNC_ADD` and others from rlgl.h |
| [`PixelFormat`](renderer_types/pixel_formats.jai) | How pixels are stored. `.UNCOMPRESSED_R8G8B8A8` is the usual one. | `PixelFormat` |
| `TextureFilter :: enum u8 { POINT; BILINEAR; TRILINEAR; ANISOTROPIC_4X; ANISOTROPIC_8X; ANISOTROPIC_16X; }` | How a texture looks when it is larger or smaller. | `TextureFilter` |
| `TextureWrap :: enum u8 { REPEAT; CLAMP; MIRROR_REPEAT; MIRROR_CLAMP; }` | What is beyond the edge of a texture. | `TextureWrap` |
| `CubemapLayout :: enum s32 { AUTO_DETECT; LINE_VERTICAL; LINE_HORIZONTAL; CROSS_THREE_BY_FOUR; CROSS_FOUR_BY_THREE; }` | How the six squares lie in an image. | `CubemapLayout` |
| `NPatchLayout :: enum s32 { NINE_PATCH; THREE_PATCH_VERTICAL; THREE_PATCH_HORIZONTAL; }` | Whether the borders are on all sides or on two. | `NPatchLayout` |
| `MaterialMapIndex :: enum s32 { ALBEDO; METALNESS; NORMAL; ROUGHNESS; OCCLUSION; EMISSION; HEIGHT; CUBEMAP; IRRADIANCE; PREFILTER; BRDF; DIFFUSE :: ALBEDO; SPECULAR :: METALNESS; }` | The maps of a material. `.DIFFUSE` is the usual one. | `MaterialMapIndex` |
| `MeshBuffer :: enum s32 { POSITION; TEXCOORD; NORMAL; COLOR; TANGENT; TEXCOORD2; INDICES; BONEINDICES; BONEWEIGHTS; }` | The arrays of a mesh for `update_mesh_buffer`. | `RL_DEFAULT_SHADER_ATTRIB_LOCATION_POSITION` and others from rlgl.h |
| [`ShaderLocationIndex`](shaders.jai) | Places in `Shader.locs`. | `ShaderLocationIndex` |
| `ShaderUniformDataType :: enum s32 { FLOAT; VEC2; VEC3; VEC4; INT; IVEC2; IVEC3; IVEC4; UINT; UIVEC2; UIVEC3; UIVEC4; SAMPLER2D; }` | Types of a uniform for `set_shader_value`. | `ShaderUniformDataType` |
| `ShaderAttributeDataType :: enum s32 { FLOAT; VEC2; VEC3; VEC4; }` | Types of an input of a shader. No call takes it. | `ShaderAttributeDataType` |
| [`AutomationEventType`](platform/recording.jai) | Kinds of recorded events. | `AutomationEventType` |
| `FrameStatus :: enum { FAILED; READY; SKIPPED; }` | What `begin_frame` tells. | Not in raylib |
| `LoopFrameStatus :: enum { FAILED; CLOSED; SKIPPED; PRESENTED; }` | What `draw_frame` tells. | Not in raylib |
| `RendererBackend :: enum { VULKAN; D3D12; }` | The two renderers. | Not in raylib |
| `SwapchainFormat :: enum { NONE; RGBA8_UNORM; BGRA8_UNORM; }` | Order of the colors in the window. | Not in raylib |

## Constants

| Constant | What it is | raylib |
| --- | --- | --- |
| `DEG2RAD :: Math.PI / 180` | Multiply degrees with it to get radians. | `DEG2RAD` |
| `RAD2DEG :: 180 / Math.PI` | Multiply radians with it to get degrees. | `RAD2DEG` |
| `MAX_GAMEPADS :: 8` | How many gamepads can be there. | `MAX_GAMEPADS` |
| `ALL_GESTURES :: cast(Gesture) 1023` | All gestures, for `set_gestures_enabled`. | Not in raylib |
| `MAX_IMAGE_BYTES :: 0x7fff_ffff` | The most bytes that an image can have. | Not in raylib |

The colors have raylib's names and [values](colors.md):
`LIGHTGRAY`, `GRAY`, `DARKGRAY`, `YELLOW`, `GOLD`, `ORANGE`, `PINK`, `RED`, `MAROON`,
`GREEN`, `LIME`, `DARKGREEN`, `SKYBLUE`, `BLUE`, `DARKBLUE`, `PURPLE`, `VIOLET`,
`DARKPURPLE`, `BEIGE`, `BROWN`, `DARKBROWN`, `WHITE`, `BLACK`, `BLANK`, `MAGENTA` and
`RAYWHITE`.
