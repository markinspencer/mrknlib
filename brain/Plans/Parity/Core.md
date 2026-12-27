# Core, input, and cameras

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#core) · [Jai module contract](../../../modules/mrknlib/README.md) · [Window calls](../../../modules/mrknlib/window.jai) · [Frame calls](../../../modules/mrknlib/frame.jai) · [2D drawing](../../../modules/mrknlib/draw_2d.jai) · [3D drawing](../../../modules/mrknlib/draw_3d.jai) · [Input types](../../../modules/mrknlib/input.jai) · [Camera types and conversions](../../../modules/mrknlib/camera.jai)

Coverage compares the public mrknlib module with the pinned raylib 6.2 header.
Targets include review of existing equivalents. The checks below describe expected results.
Graphics checks use the same scenes on Vulkan and Direct3D 12, new 2D drawing [on Vulkan first](../Release-3-4.md#vulkan-first).
Tests with physical controllers, touch screens and horizontal wheels [wait for #102](../Release-3-4.md#what-waits).

## Window lifetime and state

The [window scenario](../../../verification/scenarios/window.md) expects a close request to survive another poll.
After shutdown, a second window opens at 360 by 200 in the same process.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `InitWindow` | Partial | R3 | `open_window` creates a resizable window. Renderer startup waits for first use. |
| `CloseWindow` | Mapped | R3 | `close_window` releases the renderer, window, and SDL video session. |
| `WindowShouldClose` | Mapped | R3 | `window_should_close` covers quit and close requests and the key chosen with `set_exit_key`. No key closes the window by default. |
| `IsWindowReady` | Partial | R3 | `open_window` reports startup success once. A later readiness query is missing. |
| `IsWindowFullscreen` | Missing | R3 | Report whether the window occupies a fullscreen display mode. |
| `IsWindowHidden` | Missing | R3 | Distinguish a hidden window from a visible one. |
| `IsWindowMinimized` | Missing | R3 | Report minimization explicitly. A zero `drawable_size` can also mean a failed query. |
| `IsWindowMaximized` | Missing | R3 | Report whether the window occupies the maximized desktop area. |
| `IsWindowFocused` | Missing | R3 | Report whether the window has keyboard focus. |
| `IsWindowResized` | Missing | R3 | Report whether the window changed size during the last frame. |
| `IsWindowState` | Missing | R3 | Test an individual window flag at runtime. |
| `SetWindowState` | Missing | R3 | Enable selected flags on the open window. |
| `ClearWindowState` | Missing | R3 | Disable selected flags while preserving the others. |
| `ToggleFullscreen` | Missing | R3 | Switch display modes to match the window resolution and back. |
| `ToggleBorderlessWindowed` | Missing | R3 | Fill the current desktop without borders and restore the previous window. |
| `MaximizeWindow` | Missing | R3 | Maximize a resizable window. |
| `MinimizeWindow` | Missing | R3 | Minimize a resizable window. |
| `RestoreWindow` | Missing | R3 | Return a minimized or maximized window to its previous size. |

## Window controls and displays

After a resize to 520 by 320, minimizing keeps that logical size and reduces the drawable to zero.
After restore, the drawable dimensions must match the native client area in pixels.
In a larger window, check [render dimensions](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rcore.c#L803-L822) before, during and after drawing to a 64 by 32 target. Expect 64 by 32 inside the target and the window's drawable size again after `end_target`.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetWindowIcon` | Missing | R3 | Use one RGBA image as the application window icon. |
| `SetWindowIcons` | Missing | R3 | Supply icon images at several sizes for the OS to choose from. |
| `SetWindowTitle` | Missing | R3 | Change the title after `open_window` returns. |
| `SetWindowPosition` | Missing | R3 | Move the window to specified desktop coordinates. |
| `SetWindowMonitor` | Missing | R3 | Move the window to a chosen display. |
| `SetWindowMinSize` | Missing | R3 | Prevent the user from shrinking a window below the given size. |
| `SetWindowMaxSize` | Missing | R3 | Limit how far the user can enlarge a resizable window. |
| `SetWindowSize` | Missing | R3 | Resize the open window from the application. |
| `SetWindowOpacity` | Missing | R3 | Adjust the opacity of the entire window between transparent and opaque. |
| `SetWindowFocused` | Missing | R3 | Request keyboard focus for the window. |
| `GetWindowHandle` | Missing | R3 | Expose a native handle with a lifetime tied to the open window. |
| `GetScreenWidth` | Mapped | R3 | `window_size` returns the logical client width first. |
| `GetScreenHeight` | Mapped | R3 | `window_size` returns the logical client height second. |
| `GetRenderWidth` | Partial | R3 | `drawable_size` returns window pixels. A query must also reflect the active target's `Texture.width`. |
| `GetRenderHeight` | Partial | R3 | `drawable_size` returns window pixels. A query must also reflect the active target's `Texture.height`. |
| `GetMonitorCount` | Missing | R3 | Count the displays attached to the system. |
| `GetCurrentMonitor` | Missing | R3 | Identify which display contains the window. |
| `GetMonitorPosition` | Missing | R3 | Return a display's origin on the virtual desktop. |
| `GetMonitorWidth` | Missing | R3 | Report the active display mode's horizontal pixel count. |
| `GetMonitorHeight` | Missing | R3 | Report the active display mode's vertical pixel count. |
| `GetMonitorPhysicalWidth` | Missing | R3 | Report a display's physical width in millimeters. |
| `GetMonitorPhysicalHeight` | Missing | R3 | Report a display's physical height in millimeters. |
| `GetMonitorRefreshRate` | Missing | R3 | Return the selected display's current refresh rate in hertz. |
| `GetWindowPosition` | Missing | R3 | Read the window's position on the desktop. |
| `GetWindowScaleDPI` | Missing | R3 | Report per-axis scale factors for the window's current display. |
| `GetMonitorName` | Missing | R3 | Return the selected display's name as UTF-8 text. |

## Clipboard, event waiting, and cursor

A clipboard round trip through another application must preserve `café`.
Hiding the cursor must leave it free to cross the window boundary until the caller locks it.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetClipboardText` | Partial | R3 | `set_clipboard_text(text)` copies UTF-8 text. Gap: exchange with another application not observed. |
| `GetClipboardText` | Partial | R3 | `clipboard_text()` returns owned text to release with `free(text)`. Gap: exchange with another application not observed. |
| `GetClipboardImage` | Partial | R3 | `clipboard_image()` returns an owned image from PNG, BMP, JPEG or GIF data. Gap: exchange with another application not observed. |
| `EnableEventWaiting` | Missing | R3 | Let the frame loop block until a new event arrives. |
| `DisableEventWaiting` | Missing | R3 | Resume polling each frame without waiting for input. |
| `ShowCursor` | Partial | R3 | `set_cursor_visible(true)` shows the cursor. A locked cursor stays hidden until it is freed. Gap: the cursor on a desktop not observed. |
| `HideCursor` | Partial | R3 | `set_cursor_visible(false)` hides the cursor and leaves it free to leave the window. Gap: the cursor leaving a desktop window not observed. |
| `IsCursorHidden` | Mapped | R3 | `cursor_hidden()` is true for a hidden or locked cursor. |
| `EnableCursor` | Partial | R3 | `set_cursor_locked(false)` frees the cursor and keeps the separate visible setting. Gap: pointer release on a desktop not observed. |
| `DisableCursor` | Partial | R3 | `set_cursor_locked(true)` hides the cursor and asks SDL for relative motion. Gap: pointer confinement on a desktop not observed. |
| `IsCursorOnScreen` | Partial | R3 | `pointer_in_window()` follows the enter and leave events of the window. Gap: a pointer leaving a desktop window not observed. |

## Frame lifetime and drawing modes

The [scoped loop scenario](../../../verification/scenarios/loop.md) in #97 verifies
`draw_frame` with automatic polling and current frame timing on Vulkan and
Direct3D 12. Both paths match the same 2D, 3D and overlay pixels. The fixture
checks one input edge per update, the FPS limit, close, minimize, restore,
resize and reopen. Early exits discard pending work, preserve the draw
diagnostic and allow the next frame. The explicit ownership and host event
fixtures pass on both renderers. #69 and #70 check both paths.

The [target scenario](../../../verification/scenarios/targets.md) expects the window tint to resume after offscreen drawing.
Pixel (192, 32) must read RGB (120, 48, 12).
The [3D scenario](../../../verification/scenarios/camera3.md) checks that a white 2D overlay remains visible over both triangles.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `ClearBackground` | Partial | R4 | `begin_frame` and `begin_target` take a clear color. A separate clear within a pass is missing. |
| `BeginDrawing` | Verified | R2 | `begin_frame` reports ready, skipped or failed and gives ready frames an owner. It always takes the clear color. [#63](https://github.com/markinspencer/mrknlib/issues/63) · [#93 review](https://github.com/markinspencer/mrknlib/issues/93) |
| `EndDrawing` | Partial | R2 | `end_frame(owner)` submits and presents. After successful presentation it applies optional pacing. `cancel_frame(owner)` discards queued drawing. With explicit frames the caller polls separately. The scoped `draw_frame` call presents on normal block completion. It polls first for a window from `open_window` and uses the host's last completed poll for a window from `open_window_for_host_events`. [#63](https://github.com/markinspencer/mrknlib/issues/63), [#73](https://github.com/markinspencer/mrknlib/issues/73), [#97](https://github.com/markinspencer/mrknlib/issues/97), [#99](https://github.com/markinspencer/mrknlib/issues/99) |
| `BeginMode2D` | Partial | R4 | `world_to_screen` maps individual points. A camera scope for all 2D draws is missing. |
| `EndMode2D` | Missing | R4 | Restore screen coordinates for subsequent 2D draws. |
| `BeginMode3D` | Partial | R6 | `begin_3d` supports only perspective views of the window. |
| `EndMode3D` | Mapped | R6 | `end_3d` returns to 2D drawing for overlays. |
| `BeginTextureMode` | Partial | R4 | `begin_target` redirects 2D drawing but always clears the target. |
| `EndTextureMode` | Mapped | R4 | `end_target` restores the window viewport and its saved effect. |
| `BeginShaderMode` | Partial | R4 | `begin_effect` uses a single prebuilt 2D effect. The caller cannot choose a shader. |
| `EndShaderMode` | Partial | R4 | `end_effect` restores ordinary drawing only for the prebuilt 2D effect. |
| `BeginBlendMode` | Missing | R4 | Choose a blend equation for a group of draws, including custom factors. |
| `EndBlendMode` | Missing | R4 | Restore alpha blending for later draws. |
| `BeginScissorMode` | Missing | R4 | Clip subsequent draws to a caller-defined rectangle. |
| `EndScissorMode` | Missing | R4 | Remove the rectangular clip from subsequent draws. |

## Stereo rendering

A centered near marker must appear at different horizontal positions in the two eye views.
After stereo ends, a single marker must appear at the window center.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `BeginVrStereoMode` | Missing | R8 | Apply separate eye views and projections to the scene. |
| `EndVrStereoMode` | Missing | R8 | Restore the single viewport and projection. |
| `LoadVrStereoConfig` | Missing | R8 | Derive the two eye projections and offsets from headset parameters. |
| `UnloadVrStereoConfig` | Missing | R8 | Release the resources associated with a stereo configuration. |

## Shader loading and bindings

In the [effect scenario](../../../verification/scenarios/effects.md), swapping red and blue changes the warm center from RGB (240, 84, 24) to (96, 84, 60).
The outer rectangles stay at (240, 168, 96).
A Jai binding must identify the same shader input on either renderer without exposing an OpenGL location.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadShader` | Missing | R4 | Load a shader from caller-selected stage files and resolve its default inputs. |
| `LoadShaderFromMemory` | Missing | R4 | Accept stage source held in memory and resolve its default inputs. |
| `IsShaderValid` | Missing | R4 | Distinguish a usable shader from a failed load or released shader. |
| `GetShaderLocation` | Missing | R4 | Find a shader parameter by name and report an unknown name. |
| `GetShaderLocationAttrib` | Missing | R6 | Resolve a named vertex input against the mesh layout. |
| `SetShaderValue` | Partial | R4 | `begin_effect` accepts only one fixed parameter of four floats. |
| `SetShaderValueV` | Missing | R6 | Supply an array of typed values to one shader parameter. |
| `SetShaderValueMatrix` | Missing | R6 | Pass a 4 by 4 matrix to the selected shader input. |
| `SetShaderValueTexture` | Missing | R4 | Bind a texture to a named sampler independently of the sprite image. |
| `UnloadShader` | Missing | R4 | Release a loaded shader without invalidating queued draws. |

## Camera projection and picking

In the [2D scenario](../../../verification/scenarios/camera.md), a 520 by 320 view centered at (18, 4) with zoom 2 maps (0, 0) to (224, 152).
The inverse must recover (0, 0). A center ray through a perspective view must point at its target.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GetScreenToWorldRay` | Partial | R3 | `screen_to_ray(camera, position, size)` with the size from `window_size()`, for perspective views. raylib also handles `CAMERA_ORTHOGRAPHIC`. Orthographic views remain. See the [camera guide](../../../modules/mrknlib/cameras.md). |
| `GetScreenToWorldRayEx` | Partial | R3 | `screen_to_ray(camera, position, size)` for perspective views. raylib also handles `CAMERA_ORTHOGRAPHIC`. Orthographic views remain. |
| `GetWorldToScreen` | Partial | R3 | `project_to_screen(camera, point, size)` with the size from `window_size()`, for perspective views. raylib also handles `CAMERA_ORTHOGRAPHIC`. Orthographic views remain. |
| `GetWorldToScreenEx` | Partial | R3 | `project_to_screen(camera, point, size)` for perspective views. Points behind the camera return `false`. raylib also handles `CAMERA_ORTHOGRAPHIC`. Orthographic views remain. |
| `GetWorldToScreen2D` | Mapped | R3 | `world_to_screen(camera, point, size)`. `Camera2.offset` starts at the middle of the viewport. |
| `GetScreenToWorld2D` | Mapped | R3 | `screen_to_world(camera, point, size)` |
| `GetCameraMatrix` | Mapped | R3 | `camera_matrix(camera)` with a `Camera3` |
| `GetCameraMatrix2D` | Mapped | R3 | `camera_matrix(camera, size)` with a `Camera2` |

## Frame timing and manual control

With a controlled clock, two successive frame boundaries at 1.00 and 1.02 seconds give a 0.02-second delta.
On a second poll with no events, a held key must stay down without another press.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetTargetFPS` | Mapped | R2 | `set_target_fps` adds or clears the limit for the open window. A call before the window opens has no effect, and closing the window clears the limit. [#73](https://github.com/markinspencer/mrknlib/issues/73) |
| `GetFrameTime` | Mapped | R2 | `frame_time` returns seconds between ready frames. The value updates when a frame becomes ready, not when it is presented. A read before `begin_frame` returns the previous frame's value. [#73](https://github.com/markinspencer/mrknlib/issues/73) |
| `GetTime` | Verified | R2 | `elapsed_time` returns monotonic seconds since opening the window. [#73](https://github.com/markinspencer/mrknlib/issues/73) · [#93 review](https://github.com/markinspencer/mrknlib/issues/93) |
| `GetFPS` | Verified | R2 | `fps` uses the latest ten completed presentation intervals. [#73](https://github.com/markinspencer/mrknlib/issues/73) · [#93 review](https://github.com/markinspencer/mrknlib/issues/93) |
| `SwapScreenBuffer` | Partial | R8 | `end_frame` combines submission and presentation. Callers cannot present separately. |
| `PollInputEvents` | Partial | R3 | `poll_events` covers window, keyboard, pointer, drop, gamepad and touch events. Gap: a real controller and a touch screen not observed. |
| `WaitTime` | Mapped | R3 | `wait_seconds` suspends the calling thread for at least the given fraction of seconds. Zero, negative and NaN return at once. |

## Random values

A four-value sequence drawn from 3 through 6 must contain each integer exactly once.
Repeating the same calls after reseeding must reproduce that order.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetRandomSeed` | Mapped | R3 | `set_random_seed` repeats the same values for the same seed. The numbers differ from raylib. |
| `GetRandomValue` | Mapped | R3 | `random_value` includes both ends in either order and covers the full `s32` range. |
| `LoadRandomSequence` | Mapped | R3 | `random_sequence` returns distinct integers. An impossible count returns an error. |
| `UnloadRandomSequence` | Mapped | R3 | `array_free` releases the array from `random_sequence`. |

## Application utilities

A screenshot of a red rectangle on blue must preserve the window dimensions and both colors.
With the log threshold at warning, a custom log destination must receive the warning and omit an informational message.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `TakeScreenshot` | Missing | R3 | Save the displayed image in the format selected by the file extension. |
| `SetConfigFlags` | Missing | R3 | Choose startup options before opening the window. |
| `OpenURL` | Partial | R3 | `open_url(url)` accepts only `http://`, `https://` and `mailto:`. Gap: launch not observed. |
| `SetTraceLogLevel` | Mapped | R3 | `set_trace_level` drops messages below a `Trace_Level` before formatting. |
| `TraceLog` | Mapped | R3 | `trace_log` formats and writes a message with its level. `FATAL` ends the program with code 1 unless a callback is set. |
| `SetTraceLogCallback` | Partial | R3 | `set_trace_callback` routes `trace_log` messages. Library diagnostics are returned as error strings and do not reach the callback. |
| `MemAlloc` | Mapped | R3 | `NewArray(size, u8)` from `Basic` allocates zeroed bytes with `context.allocator`. |
| `MemRealloc` | Mapped | R3 | `realloc` from `Basic` takes the old size and keeps the overlapping bytes. |
| `MemFree` | Mapped | R3 | `array_free` from `Basic` returns the buffer to `context.allocator`. |

## File contents and callbacks

Saving and reloading the bytes `00 FF 00` must preserve all three bytes.
A text loader for a virtual path must return its supplied text even when that path has no file on disk.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadFileData` | Mapped | R3 | `read_file(path)` returns the exact bytes and an error. An empty file succeeds. |
| `UnloadFileData` | Mapped | R3 | `array_free(data)` releases the bytes from `read_file`. |
| `SaveFileData` | Mapped | R3 | `write_file(path, data)` replaces the file and reports failure. |
| `ExportDataAsCode` | Mapped | R3 | `write_bytes_as_code(path, data)` writes a Jai `u8` array constant instead of a C header. |
| `LoadFileText` | Mapped | R3 | `read_text(path)` returns a string with its length and no C terminator. Newlines stay as stored. |
| `UnloadFileText` | Mapped | R3 | `free(text)` releases the string from `read_text`. |
| `SaveFileText` | Mapped | R3 | `write_text(path, text)` writes the exact text and reports failure. |
| `SetLoadFileDataCallback` | Partial | R3 | `set_read_file_callback(callback, user_data)` serves `read_file` and `copy_file_to`. [Asset loaders](../../../modules/mrknlib/files.md#supply-files-from-your-own-storage) such as `load_texture` and `load_sound` still read the disk. |
| `SetSaveFileDataCallback` | Mapped | R3 | `set_write_file_callback(callback, user_data)` serves `write_file` and `copy_file_to`. `null` clears it. |
| `SetLoadFileTextCallback` | Partial | R3 | `set_read_text_callback(callback, user_data)` serves `read_text` and `replace_in_file`. [Asset loaders](../../../modules/mrknlib/files.md#supply-files-from-your-own-storage) such as `load_obj` still read the disk. |
| `SetSaveFileTextCallback` | Mapped | R3 | `set_write_text_callback(callback, user_data)` serves `write_text`, `replace_in_file` and `write_bytes_as_code`. `null` clears it. |
| `FileRename` | Mapped | R3 | `File.file_move(old, new)` renames and returns false if `new` exists. |
| `FileRemove` | Mapped | R3 | `File.file_delete(path)` returns false for a missing file or a directory. |
| `FileCopy` | Mapped | R3 | `copy_file_to(source, destination)` replaces an existing file and creates missing directories. A missing source fails. |
| `FileMove` | Mapped | R3 | `move_file_to(source, destination)` replaces an existing file and creates missing directories. |
| `FileTextReplace` | Mapped | R3 | `replace_in_file(path, search, replacement)` saves the edit and returns the number of matches. |
| `FileTextFindIndex` | Mapped | R3 | `String.find_index_from_left(text, search)` on the result of `read_text` returns the byte index or -1. |

## File metadata and paths

For `assets/level.v2.png`, the file name is `level.v2.png`, the stem is `level.v2`, and the extension is `.png`.
Changing the working directory must leave the executable directory unchanged.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `FileExists` | Mapped | R3 | `File_Utilities.file_exists(path)`. It is also true for a directory, as in raylib. |
| `DirectoryExists` | Mapped | R3 | `File_Utilities.is_directory(path)` returns whether it is a directory and whether it exists. |
| `IsFileExtension` | Mapped | R3 | `has_extension(path, "png", "jpg")` ignores ASCII letter case and accepts a leading dot. |
| `IsFileHidden` | Mapped | R3 | `is_hidden(path)` reads the Windows attribute and reports a missing path. |
| `GetFileLength` | Mapped | R3 | `File_Utilities.file_modtime_and_size(path)` returns the length as its second result. |
| `GetFileModTime` | Mapped | R3 | `to_seconds(modified - APOLLO_TIME_FOR_JAN_1_1970)` gives Unix seconds from `File_Utilities.file_modtime_and_size(path)`. |
| `GetFileExtension` | Mapped | R3 | `String.path_extension(path)` returns the extension without its dot. `tprint(".%", extension)` adds it. |
| `GetFileName` | Mapped | R3 | `String.path_filename(path)`. |
| `GetFileNameWithoutExt` | Mapped | R3 | `String.basename(path)`. |
| `GetDirectoryPath` | Mapped | R3 | `String.path_strip_filename(path)` keeps the trailing separator. |
| `GetPrevDirectoryPath` | Mapped | R3 | `parent_directory(path)` stops at a drive root or network share. |
| `GetWorkingDirectory` | Mapped | R3 | `get_working_directory()`. Release the string with `free`. |
| `GetApplicationDirectory` | Mapped | R3 | `String.path_strip_filename(System.get_path_of_running_executable())`. |
| `MakeDirectory` | Mapped | R3 | `File.make_directory_if_it_does_not_exist(path, recursive = true)`. |
| `ChangeDirectory` | Mapped | R3 | `set_working_directory(path)` returns false and changes nothing on failure. |
| `IsPathFile` | Mapped | R3 | `directory, exists := File_Utilities.is_directory(path)`, then `exists && !directory`. |
| `IsPathDirectory` | Mapped | R3 | `File_Utilities.is_directory(path)`. A missing path is false. |
| `IsPathAbsolute` | Mapped | R3 | `path_is_absolute(path)` accepts drive roots and any path that starts with two separators. |
| `IsFileNameValid` | Mapped | R3 | `file_name_is_valid(name)` also rejects device names, a trailing dot or space and names over 255 UTF-16 units. |

## Directory scans and dropped files

With `a.png`, `b.txt`, and `sub/c.png`, a recursive PNG scan must return the two PNG paths and count two files.
The same filter without recursion must return only `a.png`. The [unfiltered count](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rcore.c#L2999-L3050) is three because it includes `sub`. Counting only immediate files gives two.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadDirectoryFiles` | Mapped | R3 | `scan_directory(path, directories = true)`. |
| `LoadDirectoryFilesEx` | Mapped | R3 | `scan_directory(path, recursive, files, directories, extensions)` covers the extension, `*.*`, `FILES*` and `DIRS*` filters. |
| `UnloadDirectoryFiles` | Mapped | R3 | `release_paths(paths)` releases the list and its strings. |
| `IsFileDropped` | Partial | R3 | `dropped_files().count > 0` reports a drop in the current poll. Gap: a drop from Explorer not observed. |
| `LoadDroppedFiles` | Partial | R3 | `dropped_files()` borrows the UTF-8 paths until the next poll. Gap: a drop from Explorer not observed. |
| `UnloadDroppedFiles` | Mapped | R3 | No call needed. The next poll or `close_window` releases the paths. |
| `GetDirectoryFileCount` | Mapped | R3 | `paths.count` after `scan_directory(path, directories = true)`. |
| `GetDirectoryFileCountEx` | Mapped | R3 | `paths.count` after `scan_directory` with the same filters. |

## Compression, encoding, and checksums

Base64 must encode the three bytes `00 FF 00` as `AP8A` and decode them without losing either zero.
A DEFLATE stream from an independent encoder must expand to the original bytes.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `CompressData` | Mapped | R3 | `compress_data` returns a raw DEFLATE stream owned by the caller. |
| `DecompressData` | Mapped | R3 | `decompress_data` returns the bytes or an error. The size limit defaults to 64 MiB. |
| `EncodeDataBase64` | Mapped | R3 | `encode_base64` returns padded text. Its count excludes a terminator. |
| `DecodeDataBase64` | Mapped | R3 | `decode_base64` returns the bytes and rejects invalid text. |
| `ComputeCRC32` | Mapped | R3 | `crc32` returns a `u32`. |
| `ComputeMD5` | Mapped | R3 | `md5` returns `[16] u8` in the standard byte order. |
| `ComputeSHA1` | Mapped | R3 | `sha1` returns `[20] u8` in the standard byte order. |
| `ComputeSHA256` | Mapped | R3 | `sha256` returns `[32] u8` in the standard byte order. |

## Event recording and playback

Record a key press and release on separate frames, then stop before a second press.
After export and reload, playback must reproduce the first two transitions at their recorded frames and omit the later press.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadAutomationEventList` | Mapped | R3 | `load_input_events(path)` reads the [mrknlib format](../../../modules/mrknlib/recording.md#files) or names the bad line. It cannot read raylib `.rae` files. |
| `UnloadAutomationEventList` | Mapped | R3 | `array_free(events)`. |
| `ExportAutomationEventList` | Mapped | R3 | `save_input_events(path, events)` writes a [text format](../../../modules/mrknlib/recording.md#files) of its own. It is not raylib's `.rae`. |
| `SetAutomationEventList` | Partial | R3 | `start_recording_input()` always starts a new list. `stop_recording_input()` returns it. A caller cannot choose an existing list as the destination. |
| `SetAutomationEventBaseFrame` | Mapped | R3 | `start_recording_input(first_frame)` numbers the first poll after the start. |
| `StartAutomationEventRecording` | Mapped | R3 | `start_recording_input()` also writes the input that is held at the start. |
| `StopAutomationEventRecording` | Mapped | R3 | `stop_recording_input()` returns the events. `close_window` ends a recording and keeps them until then. |
| `PlayAutomationEvent` | Partial | R3 | `play_input_event(event)` replays every input event and the close request. Gap: window maximize, minimize and resize, and the screenshot. `set_target_fps(fps)` covers the frame rate action. |

## Keyboard and text input

The [input scenario](../../../verification/scenarios/input.md) expects two taps before one poll to yield two presses, a release, and no held key.
A repeat event adds no new press.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `IsKeyPressed` | Mapped | R3 | `key_state(key).pressed` covers every raylib key that Windows can send. |
| `IsKeyPressedRepeat` | Mapped | R3 | `key_repeat_count(key) > 0` reports repeats apart from presses. |
| `IsKeyDown` | Mapped | R3 | `key_state(key).held` reports a key that is down at the end of the poll. |
| `IsKeyReleased` | Mapped | R3 | `key_state(key).released` reports a release during the poll. |
| `IsKeyUp` | Mapped | R3 | `!key_state(key).held` reports a key that is up. |
| `GetKeyPressed` | Mapped | R3 | `next_pressed_key()` returns each press in order with `ok` false at the end. The queue has no size limit. |
| `GetCharPressed` | Partial | R3 | `next_character()` returns Unicode code points in order after one `set_text_input(true)` call. Gap: accents, emoji and input methods typed in Windows not observed. |
| `GetKeyName` | Partial | R3 | `key_name(key)` asks SDL for the name on the active layout. Gap: a layout other than US not observed. |
| `SetExitKey` | Mapped | R3 | `set_exit_key(key)` marks the window for closing on a press. The default is no exit key. `.NONE` turns it off. |

## Gamepads

With two controllers connected, pressing a button on the second must leave the first idle.
Disconnecting the second must clear its held state and mark it unavailable.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `IsGamepadAvailable` | Partial | R3 | `gamepad_connected(slot)` covers slots 0 to 7. Unplugging a pad leaves the other slots alone. Gap: a real controller not observed. |
| `GetGamepadName` | Partial | R3 | `gamepad_name(slot)` returns SDL's name in temporary storage. An empty slot gives an empty string. Gap: a real controller not observed. |
| `IsGamepadButtonPressed` | Partial | R3 | `gamepad_button_state(slot, button).pressed`. `press_count` counts several presses in one poll. Gap: a real controller not observed. |
| `IsGamepadButtonDown` | Partial | R3 | `gamepad_button_state(slot, button).held`. Gap: a real controller not observed. |
| `IsGamepadButtonReleased` | Partial | R3 | `gamepad_button_state(slot, button).released` also reports buttons held while the pad is unplugged. Gap: a real controller not observed. |
| `IsGamepadButtonUp` | Partial | R3 | `!gamepad_button_state(slot, button).held`. Gap: a real controller not observed. |
| `GetGamepadButtonPressed` | Partial | R3 | `next_pressed_gamepad_button()` returns every press of the poll in order with its slot. Gap: a real controller not observed. |
| `GetGamepadAxisCount` | Partial | R3 | `gamepad_axis_count(slot)` counts which of the six named axes the pad has. Gap: a real controller not observed. |
| `GetGamepadAxisMovement` | Partial | R3 | `gamepad_axis(slot, axis)` returns -1 to 1 for sticks and 0 to 1 for triggers. Gap: a real controller not observed. |
| `SetGamepadMappings` | Mapped | R3 | `add_gamepad_mappings(text)` returns the number of accepted lines and an error for the first bad one. A plugged-in device becomes usable at the next poll. |
| `SetGamepadVibration` | Partial | R3 | `vibrate_gamepad(slot, left, right, seconds)` takes strengths from 0 to 1 and up to 65.535 seconds. Gap: the motors of a real controller not observed. |

## Mouse buttons, motion, and wheel

In the [input scenario](../../../verification/scenarios/input.md), motion to (42.5, 83.25) must preserve both fractions and the held left button.
A wheel event with horizontal movement 2 and vertical movement -3 must give -3 for the dominant axis.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `IsMouseButtonPressed` | Mapped | R3 | `mouse_button_state(button).pressed` covers the five buttons Windows reports. `MOUSE_BUTTON_FORWARD` and `MOUSE_BUTTON_BACK` have no Windows source. |
| `IsMouseButtonDown` | Mapped | R3 | `mouse_button_state(button).held` covers the five buttons Windows reports. |
| `IsMouseButtonReleased` | Mapped | R3 | `mouse_button_state(button).released` covers the five buttons Windows reports. |
| `IsMouseButtonUp` | Mapped | R3 | `!mouse_button_state(button).held` covers the five buttons Windows reports. |
| `GetMouseX` | Mapped | R3 | `x, y := pointer_position()` then `cast(s32) x`. |
| `GetMouseY` | Mapped | R3 | `x, y := pointer_position()` then `cast(s32) y`. |
| `GetMousePosition` | Mapped | R3 | `pointer_position()` returns both coordinates after the pointer transform. |
| `GetMouseDelta` | Partial | R3 | `pointer_delta()` sums the motion of the poll and applies the scale. It keeps working while the cursor is locked. Gap: motion of a locked cursor on a desktop not observed. |
| `SetMousePosition` | Partial | R3 | `set_pointer_position(x, y)` takes window units before the transform. Gap: movement of the system pointer not observed. |
| `SetMouseOffset` | Mapped | R3 | `set_pointer_transform(offset = .{x, y})` sets the offset. One call sets both offset and scale. |
| `SetMouseScale` | Mapped | R3 | `set_pointer_transform(scale = .{x, y})` sets the scale. One call sets both offset and scale. |
| `GetMouseWheelMove` | Partial | R3 | `dominant_wheel_movement()` returns the signed axis with the larger magnitude. Gap: a horizontal wheel not observed. |
| `GetMouseWheelMoveV` | Partial | R3 | `wheel_movement()` returns the sum of the poll. Right and up are positive. raylib negates the horizontal axis on Windows. Gap: a horizontal wheel not observed. |
| `SetMouseCursor` | Partial | R3 | `set_cursor_shape(shape)` selects a `Cursor_Shape`. Gap: SDL's dummy driver cannot create system cursors, so only `.DEFAULT` was observed. |

## Touch and gestures

With two fingers down, lifting the first must leave one contact with the second finger's original ID.
Spreading two fingers must trigger a pinch only when pinch recognition is enabled.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GetTouchX` | Partial | R3 | `cast(s32) touch_contacts()[0].x` after checking the count. The mouse is not a contact. Gap: a touch screen not observed. |
| `GetTouchY` | Partial | R3 | `cast(s32) touch_contacts()[0].y` after checking the count. The mouse is not a contact. Gap: a touch screen not observed. |
| `GetTouchPosition` | Partial | R3 | `touch_contacts()[index]` holds `x` and `y` in window units before the pointer transform. Gap: a touch screen not observed. |
| `GetTouchPointId` | Partial | R3 | `touch_contacts()[index].id` stays the same until the finger lifts. Gap: a touch screen not observed. |
| `GetTouchPointCount` | Partial | R3 | `touch_contacts().count` has no upper limit. Gap: a touch screen not observed. |
| `SetGesturesEnabled` | Mapped | R3 | `set_enabled_gestures(gestures)` takes a combination of `Gesture` members. The default is every gesture. |
| `IsGestureDetected` | Partial | R3 | `current_gesture().kind == .TAP`. The left mouse button makes one-finger gestures. Gap: a touch screen not observed. |
| `GetGestureDetected` | Partial | R3 | `current_gesture().kind`. Gap: a touch screen not observed. |
| `GetGestureHoldDuration` | Partial | R3 | `current_gesture().hold_seconds` counts from the landing. Gap: a touch screen not observed. |
| `GetGestureDragVector` | Partial | R3 | `current_gesture().drag` is a fraction of the window size. Gap: a touch screen not observed. |
| `GetGestureDragAngle` | Partial | R3 | `current_gesture().drag_angle` is in radians, measured in window units, during the drag and after a swipe. Gap: a touch screen not observed. |
| `GetGesturePinchVector` | Partial | R3 | `current_gesture().pinch` goes from the first finger to the second as a fraction of the window size. Gap: a touch screen not observed. |
| `GetGesturePinchAngle` | Partial | R3 | `current_gesture().pinch_angle` is in radians, measured in window units. Gap: a touch screen not observed. |

## Camera controls

A camera at (0, 0, 5) faces the origin. Moving forward one unit without rotating or zooming must place the eye at (0, 0, 4).
The custom mode must leave the pose unchanged.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `UpdateCamera` | Partial | R3 | `update_camera(*camera, mode, frame_time())` covers the keyboard, the mouse, the first gamepad and all five modes. Gap: a real controller not observed. See the [camera guide](../../../modules/mrknlib/cameras.md). |
| `UpdateCameraPro` | Mapped | R3 | `move_camera(*camera, forward, right, up, yaw, pitch, roll, zoom)` with angles in radians |
