# Core, input, and cameras

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#core) · [Module guide](../../../modules/mrknlib/README.md) · [Old and new names](../../../modules/mrknlib/names.md)

[What the columns mean](../Parity.md#coverage-rules). Each table begins with its guide, which lists what a call does
differently than in raylib, and with results that the checks expect.

- Some checks of input need a window without a desktop. SDL opens one only in a Direct3D 12 build, so the
  [checks without a desktop](../../../verification/scenarios/dummy-input.md) run there. This code is the same for both renderers. The clipboard,
  the held cursor and typed text were also checked on a desktop for #107.
- Tests with physical controllers, touch screens and horizontal wheels [wait for #102](../Release-3-4.md#what-waits).
- The 3D calls get raylib's names with the 3D interface. Until then the tables show the calls of today.

## Window lifetime and state

Guide: [windows](../../../modules/mrknlib/windows.md)

The [window scenario](../../../verification/scenarios/window.md) expects a close request to survive another poll.
After shutdown, a second window opens at 360 by 200 in the same process.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `InitWindow` | `init_window(width, height, title)` | Both | R3 | |
| `CloseWindow` | `close_window()` | Both | R3 | |
| `WindowShouldClose` | `window_should_close()` | Both | R3 | |
| `IsWindowReady` | `is_window_ready()` | Both | R3 | |
| `IsWindowFullscreen` | `is_window_fullscreen()` | Both | R3 | |
| `IsWindowHidden` | `is_window_hidden()` | Both | R3 | |
| `IsWindowMinimized` | `is_window_minimized()` | Both | R3 | |
| `IsWindowMaximized` | `is_window_maximized()` | Both | R3 | |
| `IsWindowFocused` | `is_window_focused()` | Both | R3 | |
| `IsWindowResized` | `is_window_resized()` | Both | R3 | |
| `IsWindowState` | `is_window_state(flag)` | Both | R3 | |
| `SetWindowState` | `set_window_state(flags)` | Both | R3 | |
| `ClearWindowState` | `clear_window_state(flags)` | Both | R3 | Without a window it takes flags back for the next one. Turning `VSYNC_HINT` off in an open window needs Vulkan. |
| `ToggleFullscreen` | `toggle_fullscreen()` | Both | R3 | |
| `ToggleBorderlessWindowed` | `toggle_borderless_windowed()` | Both | R3 | |
| `MaximizeWindow` | `maximize_window()` | Both | R3 | |
| `MinimizeWindow` | `minimize_window()` | Both | R3 | |
| `RestoreWindow` | `restore_window()` | Both | R3 | |

## Window controls and displays

Guide: [windows and monitors](../../../modules/mrknlib/windows.md#size-and-place)

After a resize to 520 by 320, minimizing keeps that logical size and the drawable size, as in raylib.
After restore, the drawable dimensions must match the native client area in pixels.
In a larger window, check [render dimensions](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rcore.c#L803-L822) before, during and after drawing to a 64 by 32 target. Expect 64 by 32 inside the target and the window's drawable size again after `end_texture_mode`.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `SetWindowIcon` | `set_window_icon(image)` | Both | R3 | |
| `SetWindowIcons` | `set_window_icons(images)` | Both | R3 | |
| `SetWindowTitle` | `set_window_title(title)` | Both | R3 | |
| `SetWindowPosition` | `set_window_position(x, y)` | Both | R3 | |
| `SetWindowMonitor` | `set_window_monitor(monitor)` | Both | R3 | |
| `SetWindowMinSize` | `set_window_min_size(width, height)` | Both | R3 | |
| `SetWindowMaxSize` | `set_window_max_size(width, height)` | Both | R3 | |
| `SetWindowSize` | `set_window_size(width, height)` | Both | R3 | |
| `SetWindowOpacity` | `set_window_opacity(opacity)` | Both | R3 | |
| `SetWindowFocused` | `set_window_focused()` | Both | R3 | |
| `GetWindowHandle` | `get_window_handle()` | Both | R3 | |
| `GetScreenWidth` | `get_screen_width()` | Both | R3 | |
| `GetScreenHeight` | `get_screen_height()` | Both | R3 | |
| `GetRenderWidth` | `get_render_width()` | Both | R3 | |
| `GetRenderHeight` | `get_render_height()` | Both | R3 | |
| `GetMonitorCount` | `get_monitor_count()` | Both | R3 | |
| `GetCurrentMonitor` | `get_current_monitor()` | Both | R3 | |
| `GetMonitorPosition` | `get_monitor_position(monitor)` | Both | R3 | |
| `GetMonitorWidth` | `get_monitor_width(monitor)` | Both | R3 | |
| `GetMonitorHeight` | `get_monitor_height(monitor)` | Both | R3 | |
| `GetMonitorPhysicalWidth` | `get_monitor_physical_width(monitor)` | Both | R3 | |
| `GetMonitorPhysicalHeight` | `get_monitor_physical_height(monitor)` | Both | R3 | |
| `GetMonitorRefreshRate` | `get_monitor_refresh_rate(monitor)` | Both | R3 | |
| `GetWindowPosition` | `get_window_position()` | Both | R3 | |
| `GetWindowScaleDPI` | `get_window_scale_dpi()` | Both | R3 | |
| `GetMonitorName` | `get_monitor_name(monitor)` | Both | R3 | |

## Clipboard, event waiting, and cursor

Guide: [clipboard](../../../modules/mrknlib/input.md#clipboard-and-web-addresses) · [cursor](../../../modules/mrknlib/input.md#cursor) · [waiting](../../../modules/mrknlib/windows.md#wait-for-the-player)

A clipboard round trip through another application must preserve `café`.
Hiding the cursor must leave it free to cross the window boundary until the caller locks it.
Both were seen on a desktop for #107. The cursor crossed the edge. PowerShell read a text of the window, and the window read one from PowerShell.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `SetClipboardText` | `set_clipboard_text(text)` | Both | R3 | |
| `GetClipboardText` | `get_clipboard_text()` | Both | R3 | Free the text with `free`. |
| `GetClipboardImage` | `get_clipboard_image()` | Both | R3 | |
| `EnableEventWaiting` | `enable_event_waiting()` | Both | R3 | Needs an open window. |
| `DisableEventWaiting` | `disable_event_waiting()` | Both | R3 | |
| `ShowCursor` | `show_cursor()` | Both | R3 | |
| `HideCursor` | `hide_cursor()` | Both | R3 | |
| `IsCursorHidden` | `is_cursor_hidden()` | Both | R3 | |
| `EnableCursor` | `enable_cursor()` | Both | R3 | |
| `DisableCursor` | `disable_cursor()` | Both | R3 | |
| `IsCursorOnScreen` | `is_cursor_on_screen()` | Both | R3 | |

## Frame lifetime and drawing modes

Guide: [frames](../../../modules/mrknlib/frames.md) · [drawing modes](../../../modules/mrknlib/drawing-modes.md) · [render textures](../../../modules/mrknlib/textures.md#render-textures)

`draw_frame`, `begin_frame`, `end_frame` and `cancel_frame` are [other ways to run a frame](../../../modules/mrknlib/frames.md). The
[scoped loop scenario](../../../verification/scenarios/loop.md) compares them on both renderers. `set_blend_factors` and
`set_blend_factors_separate` choose the factors for `BLEND_CUSTOM` and `BLEND_CUSTOM_SEPARATE`.

The [target scenario](../../../verification/scenarios/targets.md) expects the window tint to resume after offscreen drawing.
Pixel (192, 32) must read RGB (120, 48, 12).
The [3D scenario](../../../verification/scenarios/camera3.md) checks that a white 2D overlay remains visible over both triangles.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `ClearBackground` | `clear_background(color)` | Both | R4 | |
| `BeginDrawing` | `begin_drawing()` | Both | R2 | |
| `EndDrawing` | `end_drawing()` | Both | R2 | |
| `BeginMode2D` | `begin_mode_2d(camera)` | Both | R4 | |
| `EndMode2D` | `end_mode_2d()` | Both | R4 | |
| `BeginMode3D` | `begin_mode_3d(camera)` | Both | R6 | In a render texture it needs Vulkan. |
| `EndMode3D` | `end_mode_3d()` | Both | R6 | |
| `BeginTextureMode` | `begin_texture_mode(target)` | Both | R4 | Direct3D 12 needs `clear_background` right after it. Keeping the earlier picture needs Vulkan (#110). |
| `EndTextureMode` | `end_texture_mode()` | Both | R4 | |
| `BeginShaderMode` | `begin_shader_mode(shader)` | Vulkan | R4 | For 2D and for shapes and lines in 3D. Meshes take the shader of their material. Direct3D 12 has one ready-made effect in `mrknlib/effects`. |
| `EndShaderMode` | `end_shader_mode()` | Vulkan | R4 | |
| `BeginBlendMode` | `begin_blend_mode(mode)` | Vulkan | R4 | |
| `EndBlendMode` | `end_blend_mode()` | Vulkan | R4 | |
| `BeginScissorMode` | `begin_scissor_mode(x, y, width, height)` | Vulkan | R4 | |
| `EndScissorMode` | `end_scissor_mode()` | Vulkan | R4 | |

## Stereo rendering

A centered near marker must appear at different horizontal positions in the two eye views.
After stereo ends, a single marker must appear at the window center.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `BeginVrStereoMode` | | Later | R8 | `begin_vr_stereo_mode` returns an error for now. Apply separate eye views and projections to the scene. |
| `EndVrStereoMode` | | Later | R8 | `end_vr_stereo_mode` returns an error for now. Restore the single viewport and projection. |
| `LoadVrStereoConfig` | | Later | R8 | `load_vr_stereo_config` returns an error for now. Derive the two eye projections and offsets from headset parameters. |
| `UnloadVrStereoConfig` | | Later | R8 | `unload_vr_stereo_config` returns an error for now. Release the resources associated with a stereo configuration. |

## Shader loading and bindings

Guide: [own shaders](../../../modules/mrknlib/shaders.md)

raylib's files for GLSL 330 work without a change if they stay inside the [limits](../../../modules/mrknlib/shaders.md#limits). The [shader scenario](../../../verification/scenarios/own-shaders.md) expects a shader
that swaps red and blue to turn RGB (200, 100, 50) into (50, 100, 200). A value set between two drawings changes only the later one.
Meshes and models take the shader of their material. The [mesh shader checks](../../../verification/scenarios/mesh-shaders.md) compare each input, matrix and map with known values.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadShader` | `load_shader(vs_file_name, fs_file_name)` | Vulkan | R4 | Textures as `sampler2D` and `samplerCube`. |
| `LoadShaderFromMemory` | `load_shader_from_memory(vs_code, fs_code)` | Vulkan | R4 | |
| `IsShaderValid` | `is_shader_valid(shader)` | Vulkan | R4 | |
| `GetShaderLocation` | `get_shader_location(shader, uniform_name)` | Vulkan | R4 | |
| `GetShaderLocationAttrib` | `get_shader_location_attrib(shader, attrib_name)` | Vulkan | R6 | |
| `SetShaderValue` | `set_shader_value(shader, loc_index, value)` | Vulkan | R4 | |
| `SetShaderValueV` | `set_shader_value(shader, loc_index, values)` | Vulkan | R6 | |
| `SetShaderValueMatrix` | `set_shader_value_matrix(shader, loc_index, mat)` | Vulkan | R6 | |
| `SetShaderValueTexture` | `set_shader_value_texture(shader, loc_index, texture)` | Vulkan | R4 | |
| `UnloadShader` | `unload_shader(shader)` | Vulkan | R4 | |

## Camera projection and picking

Guide: [cameras](../../../modules/mrknlib/cameras.md)

In the [2D scenario](../../../verification/scenarios/camera.md), a 520 by 320 view centered at (18, 4) with zoom 2 maps (0, 0) to (224, 152).
The inverse must recover (0, 0). A center ray through a perspective view must point at its target.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GetScreenToWorldRay` | `get_screen_to_world_ray(position, camera)` | Both | R3 | |
| `GetScreenToWorldRayEx` | `get_screen_to_world_ray(position, camera, width, height)` | Both | R3 | |
| `GetWorldToScreen` | `get_world_to_screen(position, camera)` | Both | R3 | The second result is `false` for a point behind the camera. |
| `GetWorldToScreenEx` | `get_world_to_screen(position, camera, width, height)` | Both | R3 | The same second result. |
| `GetWorldToScreen2D` | `get_world_to_screen_2d(position, camera)` | Both | R3 | |
| `GetScreenToWorld2D` | `get_screen_to_world_2d(position, camera)` | Both | R3 | |
| `GetCameraMatrix` | `get_camera_matrix(camera)` | Both | R3 | |
| `GetCameraMatrix2D` | `get_camera_matrix_2d(camera)` | Both | R3 | |

## Frame timing and manual control

Guide: [timing](../../../modules/mrknlib/timing.md) · [waiting](../../../modules/mrknlib/wait.md)

With a controlled clock, two successive frame boundaries at 1.00 and 1.02 seconds give a 0.02-second delta.
On a second poll with no events, a held key must stay down without another press.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `SetTargetFPS` | `set_target_fps(fps)` | Both | R2 | |
| `GetFrameTime` | `get_frame_time()` | Both | R2 | |
| `GetTime` | `get_time()` | Jai | R2 | From `Basic`. It counts from the first call, at the latest from `init_window`. |
| `GetFPS` | `get_fps()` | Both | R2 | |
| `SwapScreenBuffer` | | Later | R8 | `end_drawing` submits and shows the frame in one step. |
| `PollInputEvents` | `poll_input_events()` | Both | R3 | |
| `WaitTime` | `wait_time(seconds)` | Both | R3 | |

## Random values

Guide: [random numbers](../../../modules/mrknlib/random.md)

A four-value sequence drawn from 3 through 6 must contain each integer exactly once.
Repeating the same calls after reseeding must reproduce that order.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `SetRandomSeed` | `set_random_seed(seed)` | Both | R3 | The same seed gives other numbers than raylib. |
| `GetRandomValue` | `get_random_value(min, max)` | Both | R3 | |
| `LoadRandomSequence` | `load_random_sequence(count, min, max)` | Both | R3 | |
| `UnloadRandomSequence` | `array_free(sequence)` | Jai | R3 | From `Basic`. |

## Application utilities

Guide: [screenshots](../../../modules/mrknlib/textures.md#take-a-screenshot) · [log messages](../../../modules/mrknlib/trace.md)

A screenshot of a red rectangle on blue must preserve the window dimensions and both colors.
With the log threshold at warning, a custom log destination must receive the warning and omit an informational message.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `TakeScreenshot` | `take_screenshot(file_name)` | Vulkan | R3 | |
| `SetConfigFlags` | `set_config_flags(flags)` | Both | R3 | |
| `OpenURL` | `open_url(url)` | Both | R3 | The checks cover only addresses that are refused. For #107 it opened a local page in the browser, from a Direct3D 12 build. |
| `SetTraceLogLevel` | `set_trace_log_level(level)` | Both | R3 | |
| `TraceLog` | `trace_log(level, format, ..args)` | Both | R3 | |
| `SetTraceLogCallback` | `set_trace_log_callback(callback)` | Both | R3 | Gets the messages of `trace_log` and the [errors of the library](../../../modules/mrknlib/trace.md#messages-of-the-library). |
| `MemAlloc` | `NewArray(size, u8)` | Jai | R3 | From `Basic`. The bytes are zero. |
| `MemRealloc` | `realloc(memory, size, old_size)` | Jai | R3 | From `Basic`. It needs the old size. |
| `MemFree` | `free(memory)` | Jai | R3 | From `Basic`. `array_free` for an array. |

## File contents and callbacks

Guide: [files](../../../modules/mrknlib/files.md)

Saving and reloading the bytes `00 FF 00` must preserve all three bytes.
A text loader for a virtual path must return its supplied text even when that path has no file on disk.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadFileData` | `load_file_data(file_name)` | Both | R3 | |
| `UnloadFileData` | `array_free(data)` | Jai | R3 | From `Basic`. |
| `SaveFileData` | `save_file_data(file_name, data)` | Both | R3 | |
| `ExportDataAsCode` | `export_data_as_code(data, file_name)` | Both | R3 | Writes Jai. raylib writes a C header. |
| `LoadFileText` | `load_file_text(file_name)` | Both | R3 | |
| `UnloadFileText` | `free(text)` | Jai | R3 | From `Basic`. |
| `SaveFileText` | `save_file_text(file_name, text)` | Both | R3 | |
| `SetLoadFileDataCallback` | `set_load_file_data_callback(callback, user_data = null)` | Both | R3 | Serves everything that is loaded by name, except shaders and recordings. |
| `SetSaveFileDataCallback` | `set_save_file_data_callback(callback, user_data = null)` | Both | R3 | |
| `SetLoadFileTextCallback` | `set_load_file_text_callback(callback, user_data = null)` | Both | R3 | Serves text files, shaders and recordings. Models use the data callback. |
| `SetSaveFileTextCallback` | `set_save_file_text_callback(callback, user_data = null)` | Both | R3 | |
| `FileRename` | `file_move(old, new)` | Jai | R3 | From `File`. It fails when `new` exists. |
| `FileRemove` | `file_delete(path)` | Jai | R3 | From `File`. |
| `FileCopy` | `file_copy(src_path, dst_path)` | Both | R3 | |
| `FileMove` | `file_move(src_path, dst_path)` | Both | R3 | |
| `FileTextReplace` | `file_text_replace(file_name, search, replacement)` | Both | R3 | |
| `FileTextFindIndex` | `file_text_find_index(file_name, search)` | Both | R3 | |

## File metadata and paths

Guide: [paths](../../../modules/mrknlib/paths.md)

For `assets/level.v2.png`, the file name is `level.v2.png`, the stem is `level.v2`, and the extension is `.png`.
Changing the working directory must leave the executable directory unchanged.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `FileExists` | `file_exists(path)` | Jai | R3 | From `File_Utilities`. |
| `DirectoryExists` | `is_directory(path)` | Jai | R3 | From `File_Utilities`. |
| `IsFileExtension` | `is_file_extension(file_name, ext)` | Both | R3 | |
| `IsFileHidden` | `is_file_hidden(file_path)` | Both | R3 | |
| `GetFileLength` | `file_modtime_and_size(path)` | Jai | R3 | From `File_Utilities`. The length is the second result. |
| `GetFileModTime` | `file_modtime_and_size(path)` | Jai | R3 | From `File_Utilities`. The [paths guide](../../../modules/mrknlib/paths.md#what-jai-already-has) turns the time into seconds. |
| `GetFileExtension` | `path_extension(path)` | Jai | R3 | From `String`. Without the dot. |
| `GetFileName` | `path_filename(path)` | Jai | R3 | From `String`. |
| `GetFileNameWithoutExt` | `basename(path)` | Jai | R3 | From `String`. |
| `GetDirectoryPath` | `path_strip_filename(path)` | Jai | R3 | From `String`. The separator at the end stays. |
| `GetPrevDirectoryPath` | `get_prev_directory_path(dir_path)` | Both | R3 | |
| `GetWorkingDirectory` | `get_working_directory()` | Jai | R3 | From `File`. Free the text with `free`. |
| `GetApplicationDirectory` | `path_strip_filename(get_path_of_running_executable())` | Jai | R3 | From `String` and `System`. |
| `MakeDirectory` | `make_directory_if_it_does_not_exist(path, recursive = true)` | Jai | R3 | From `File`. |
| `ChangeDirectory` | `set_working_directory(path)` | Jai | R3 | From `File`. |
| `IsPathFile` | `directory, exists := is_directory(path)` | Jai | R3 | From `File_Utilities`. It is a file if `exists && !directory`. |
| `IsPathDirectory` | `is_directory(path)` | Jai | R3 | From `File_Utilities`. |
| `IsPathAbsolute` | `is_path_absolute(path)` | Both | R3 | |
| `IsFileNameValid` | `is_file_name_valid(file_name)` | Both | R3 | |

## Directory scans and dropped files

Guide: [paths and directories](../../../modules/mrknlib/paths.md) · [dropped files](../../../modules/mrknlib/input.md#dropped-files)

With `a.png`, `b.txt`, and `sub/c.png`, a recursive PNG scan must return the two PNG paths and count two files.
The same filter without recursion must return only `a.png`. The [unfiltered count](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rcore.c#L2999-L3050) is three because it includes `sub`. Counting only immediate files gives two.
For #107 another program dropped real files on the window. Nobody has dropped them from Explorer yet.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadDirectoryFiles` | `load_directory_files(dir_path)` | Both | R3 | |
| `LoadDirectoryFilesEx` | `load_directory_files(base_path, filter, scan_subdirs)` | Both | R3 | |
| `UnloadDirectoryFiles` | `unload_directory_files(files)` | Both | R3 | |
| `IsFileDropped` | `is_file_dropped()` | Both | R3 | |
| `LoadDroppedFiles` | `load_dropped_files()` | Both | R3 | |
| `UnloadDroppedFiles` | `unload_dropped_files(files)` | Both | R3 | The next drop and `close_window` also free the list. |
| `GetDirectoryFileCount` | `get_directory_file_count(dir_path)` | Both | R3 | |
| `GetDirectoryFileCountEx` | `get_directory_file_count(base_path, filter, scan_subdirs)` | Both | R3 | |

## Compression, encoding, and checksums

Guide: [compression and checksums](../../../modules/mrknlib/codecs.md)

Base64 must encode the three bytes `00 FF 00` as `AP8A` and decode them without losing either zero.
A DEFLATE stream from an independent encoder must expand to the original bytes.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `CompressData` | `compress_data(data)` | Both | R3 | |
| `DecompressData` | `decompress_data(data, max_size = 64 * 1024 * 1024)` | Both | R3 | |
| `EncodeDataBase64` | `encode_data_base64(data)` | Both | R3 | |
| `DecodeDataBase64` | `decode_data_base64(text)` | Both | R3 | |
| `ComputeCRC32` | `compute_crc32(data)` | Both | R3 | |
| `ComputeMD5` | `compute_md5(data)` | Both | R3 | 16 bytes. raylib returns whole numbers. |
| `ComputeSHA1` | `compute_sha1(data)` | Both | R3 | 20 bytes. raylib returns whole numbers. |
| `ComputeSHA256` | `compute_sha256(data)` | Both | R3 | 32 bytes. raylib returns whole numbers. |

## Event recording and playback

Guide: [recording](../../../modules/mrknlib/recording.md)

Record a key press and release on separate frames, then stop before a second press.
After export and reload, playback must reproduce the first two transitions at their recorded frames and omit the later press.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `LoadAutomationEventList` | `load_automation_event_list(file_name)` | Both | R3 | Has a [file format of its own](../../../modules/mrknlib/recording.md#files). It cannot read `.rae` files. |
| `UnloadAutomationEventList` | `unload_automation_event_list(list)` | Both | R3 | |
| `ExportAutomationEventList` | `export_automation_event_list(list, file_name)` | Both | R3 | Has a [file format of its own](../../../modules/mrknlib/recording.md#files). |
| `SetAutomationEventList` | `set_automation_event_list(*list)` | Both | R3 | |
| `SetAutomationEventBaseFrame` | `set_automation_event_base_frame(frame)` | Both | R3 | |
| `StartAutomationEventRecording` | `start_automation_event_recording()` | Both | R3 | |
| `StopAutomationEventRecording` | `stop_automation_event_recording()` | Both | R3 | |
| `PlayAutomationEvent` | `play_automation_event(event)` | Both | R3 | A played screenshot needs Vulkan (#110). |

## Keyboard and text input

Guide: [input](../../../modules/mrknlib/input.md)

The [input scenario](../../../verification/scenarios/input.md) expects two taps before one poll to yield two presses, a release, and no held key.
A repeat event adds no new press.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `IsKeyPressed` | `is_key_pressed(key)` | Both | R3 | |
| `IsKeyPressedRepeat` | `is_key_pressed_repeat(key)` | Both | R3 | |
| `IsKeyDown` | `is_key_down(key)` | Both | R3 | |
| `IsKeyReleased` | `is_key_released(key)` | Both | R3 | |
| `IsKeyUp` | `is_key_up(key)` | Both | R3 | |
| `GetKeyPressed` | `get_key_pressed()` | Both | R3 | |
| `GetCharPressed` | `get_char_pressed()` | Both | R3 | Accents, dead keys and emoji were typed in Windows for #107. Input methods are not checked yet. |
| `GetKeyName` | `get_key_name(key)` | Both | R3 | Checked with the US, German and French layouts. |
| `SetExitKey` | `set_exit_key(key)` | Both | R3 | |

## Gamepads

Guide: [gamepads](../../../modules/mrknlib/gamepads.md)

With two controllers connected, pressing a button on the second must leave the first idle.
Disconnecting the second must clear its held state and mark it unavailable.
A real controller waits for #102.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `IsGamepadAvailable` | `is_gamepad_available(gamepad)` | Both | R3 | |
| `GetGamepadName` | `get_gamepad_name(gamepad)` | Both | R3 | |
| `IsGamepadButtonPressed` | `is_gamepad_button_pressed(gamepad, button)` | Both | R3 | |
| `IsGamepadButtonDown` | `is_gamepad_button_down(gamepad, button)` | Both | R3 | |
| `IsGamepadButtonReleased` | `is_gamepad_button_released(gamepad, button)` | Both | R3 | |
| `IsGamepadButtonUp` | `is_gamepad_button_up(gamepad, button)` | Both | R3 | |
| `GetGamepadButtonPressed` | `get_gamepad_button_pressed()` | Both | R3 | The second result is the gamepad. |
| `GetGamepadAxisCount` | `get_gamepad_axis_count(gamepad)` | Both | R3 | |
| `GetGamepadAxisMovement` | `get_gamepad_axis_movement(gamepad, axis)` | Both | R3 | |
| `SetGamepadMappings` | `set_gamepad_mappings(mappings)` | Both | R3 | Returns the number of lines and the reason if one is wrong. |
| `SetGamepadVibration` | `set_gamepad_vibration(gamepad, left_motor, right_motor, duration)` | Both | R3 | |

## Mouse buttons, motion, and wheel

Guide: [mouse](../../../modules/mrknlib/input.md#mouse)

In the [input scenario](../../../verification/scenarios/input.md), motion to (42.5, 83.25) must preserve both fractions and the held left button.
A wheel event with horizontal movement 2 and vertical movement -3 must give -3 for the dominant axis.
A real horizontal wheel waits for #102.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `IsMouseButtonPressed` | `is_mouse_button_pressed(button)` | Both | R3 | |
| `IsMouseButtonDown` | `is_mouse_button_down(button)` | Both | R3 | |
| `IsMouseButtonReleased` | `is_mouse_button_released(button)` | Both | R3 | |
| `IsMouseButtonUp` | `is_mouse_button_up(button)` | Both | R3 | |
| `GetMouseX` | `get_mouse_x()` | Both | R3 | |
| `GetMouseY` | `get_mouse_y()` | Both | R3 | |
| `GetMousePosition` | `get_mouse_position()` | Both | R3 | |
| `GetMouseDelta` | `get_mouse_delta()` | Both | R3 | |
| `SetMousePosition` | `set_mouse_position(x, y)` | Both | R3 | |
| `SetMouseOffset` | `set_mouse_offset(offset_x, offset_y)` | Both | R3 | |
| `SetMouseScale` | `set_mouse_scale(scale_x, scale_y)` | Both | R3 | |
| `GetMouseWheelMove` | `get_mouse_wheel_move()` | Both | R3 | |
| `GetMouseWheelMoveV` | `get_mouse_wheel_move_v()` | Both | R3 | Right is positive. raylib turns that direction around on Windows. |
| `SetMouseCursor` | `set_mouse_cursor(cursor)` | Both | R3 | The driver without a desktop has only two of the eleven shapes. All eleven were seen on a desktop for #107. |

## Touch and gestures

Guide: [fingers and gestures](../../../modules/mrknlib/gestures.md)

With two fingers down, lifting the first must leave one contact with the second finger's original ID.
Spreading two fingers must trigger a pinch only when pinch recognition is enabled.
A real touch screen waits for #102.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `GetTouchX` | `get_touch_x()` | Both | R3 | |
| `GetTouchY` | `get_touch_y()` | Both | R3 | |
| `GetTouchPosition` | `get_touch_position(index)` | Both | R3 | |
| `GetTouchPointId` | `get_touch_point_id(index)` | Both | R3 | |
| `GetTouchPointCount` | `get_touch_point_count()` | Both | R3 | |
| `SetGesturesEnabled` | `set_gestures_enabled(flags)` | Both | R3 | |
| `IsGestureDetected` | `is_gesture_detected(gesture)` | Both | R3 | |
| `GetGestureDetected` | `get_gesture_detected()` | Both | R3 | |
| `GetGestureHoldDuration` | `get_gesture_hold_duration()` | Both | R3 | |
| `GetGestureDragVector` | `get_gesture_drag_vector()` | Both | R3 | |
| `GetGestureDragAngle` | `get_gesture_drag_angle()` | Both | R3 | |
| `GetGesturePinchVector` | `get_gesture_pinch_vector()` | Both | R3 | |
| `GetGesturePinchAngle` | `get_gesture_pinch_angle()` | Both | R3 | |

## Camera controls

Guide: [cameras](../../../modules/mrknlib/cameras.md)

A camera at (0, 0, 5) faces the origin. Moving forward one unit without rotating or zooming must place the eye at (0, 0, 4).
The custom mode must leave the pose unchanged.

| raylib | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `UpdateCamera` | `update_camera(*camera, mode)` | Both | R3 | |
| `UpdateCameraPro` | `update_camera(*camera, movement, rotation, zoom)` | Both | R3 | |
