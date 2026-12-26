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
| `WindowShouldClose` | Partial | R3 | `window_should_close` covers quit and close requests. The caller checks Escape separately. |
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
| `SetClipboardText` | Missing | R3 | Copy text to the system clipboard. |
| `GetClipboardText` | Missing | R3 | Read text that another application copied. |
| `GetClipboardImage` | Missing | R3 | Retrieve clipboard pixels as an image. |
| `EnableEventWaiting` | Missing | R3 | Let the frame loop block until a new event arrives. |
| `DisableEventWaiting` | Missing | R3 | Resume polling each frame without waiting for input. |
| `ShowCursor` | Missing | R3 | Make a hidden pointer visible. |
| `HideCursor` | Missing | R3 | Hide the pointer without locking its position. |
| `IsCursorHidden` | Missing | R3 | Report the cursor's visibility state. |
| `EnableCursor` | Missing | R3 | Release the cursor so it can move freely. |
| `DisableCursor` | Missing | R3 | Lock the cursor for relative motion. |
| `IsCursorOnScreen` | Missing | R3 | Detect whether the cursor is inside the window. |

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
| `GetScreenToWorldRay` | Missing | R3 | Construct a 3D picking ray through a point on the window. |
| `GetScreenToWorldRayEx` | Missing | R3 | Construct the picking ray using an explicit viewport size. |
| `GetWorldToScreen` | Missing | R3 | Project a 3D point into window coordinates. |
| `GetWorldToScreenEx` | Missing | R3 | Project a 3D point into a viewport with caller-supplied dimensions. |
| `GetWorldToScreen2D` | Partial | R3 | `world_to_screen` handles center and zoom but lacks rotation and custom screen offsets. |
| `GetScreenToWorld2D` | Partial | R3 | `screen_to_world` inverts center and zoom but lacks rotation and custom screen offsets. |
| `GetCameraMatrix` | Missing | R3 | Return the 3D view matrix for a `Camera3`. |
| `GetCameraMatrix2D` | Partial | R3 | `compose` combines 2D transforms. The caller must build the camera transform. |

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
| `PollInputEvents` | Partial | R3 | `poll_events` covers window, keyboard, and pointer events but omits gamepads and touch. |
| `WaitTime` | Missing | R3 | Suspend the calling thread for a duration in seconds. |

## Random values

A four-value sequence drawn from 3 through 6 must contain each integer exactly once.
Repeating the same calls after reseeding must reproduce that order.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `SetRandomSeed` | Missing | R3 | Start a repeatable stream of random values from a given seed. |
| `GetRandomValue` | Missing | R3 | Draw an integer with both endpoints eligible. |
| `LoadRandomSequence` | Missing | R3 | Draw a requested number of distinct integers from an inclusive range. |
| `UnloadRandomSequence` | Missing | R3 | Release the storage for a sequence of random integers. |

## Application utilities

A screenshot of a red rectangle on blue must preserve the window dimensions and both colors.
With the log threshold at warning, a custom log destination must receive the warning and omit an informational message.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `TakeScreenshot` | Missing | R3 | Save the displayed image in the format selected by the file extension. |
| `SetConfigFlags` | Missing | R3 | Choose startup options before opening the window. |
| `OpenURL` | Missing | R3 | Ask the default browser to open a supplied URL. |
| `SetTraceLogLevel` | Missing | R3 | Suppress messages below the selected severity. |
| `TraceLog` | Missing | R3 | Emit a formatted message with its severity. |
| `SetTraceLogCallback` | Missing | R3 | Route library diagnostics to a caller-provided destination. |
| `MemAlloc` | Missing | R3 | Allocate a byte buffer with a defined owner. |
| `MemRealloc` | Missing | R3 | Resize a buffer while preserving the overlapping bytes. |
| `MemFree` | Missing | R3 | Return the buffer to its owning allocator. |

## File contents and callbacks

Saving and reloading the bytes `00 FF 00` must preserve all three bytes.
A text loader for a virtual path must return its supplied text even when that path has no file on disk.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadFileData` | Missing | R3 | Read arbitrary bytes and report the exact length. |
| `UnloadFileData` | Missing | R3 | Release the byte buffer returned by a file read. |
| `SaveFileData` | Missing | R3 | Write the requested byte range and report whether the write succeeded. |
| `ExportDataAsCode` | Missing | R3 | Export bytes as a source declaration that a program can include. |
| `LoadFileText` | Missing | R3 | Read a file into a string and account for the C terminator when converting to Jai. |
| `UnloadFileText` | Missing | R3 | Release the string returned by a text read. |
| `SaveFileText` | Missing | R3 | Write a string as file contents and report write errors. |
| `SetLoadFileDataCallback` | Missing | R3 | Let the caller supply binary content for a requested path. |
| `SetSaveFileDataCallback` | Missing | R3 | Route binary writes to the caller's storage. |
| `SetLoadFileTextCallback` | Missing | R3 | Let the caller supply text for a requested path. |
| `SetSaveFileTextCallback` | Missing | R3 | Route text writes to the caller's storage. |
| `FileRename` | Missing | R3 | Give an existing file a new name and report failure. |
| `FileRemove` | Missing | R3 | Delete a file and report a missing or inaccessible path. |
| `FileCopy` | Missing | R3 | Duplicate a file, creating the destination path when needed. |
| `FileMove` | Missing | R3 | Relocate a file, creating the destination path when needed. |
| `FileTextReplace` | Missing | R3 | Replace matching text in a file and persist the edit. |
| `FileTextFindIndex` | Missing | R3 | Return the first match position or indicate no match. |

## File metadata and paths

For `assets/level.v2.png`, the file name is `level.v2.png`, the stem is `level.v2`, and the extension is `.png`.
Changing the working directory must leave the executable directory unchanged.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `FileExists` | Missing | R3 | Check whether a file exists at a path. |
| `DirectoryExists` | Missing | R3 | Check whether a directory exists at a path. |
| `IsFileExtension` | Missing | R3 | Test a file name against the requested extension. |
| `IsFileHidden` | Missing | R3 | Read the OS hidden status of a file or directory. |
| `GetFileLength` | Missing | R3 | Return the file size in bytes. |
| `GetFileModTime` | Missing | R3 | Report when the file was last written. |
| `GetFileExtension` | Missing | R3 | Extract the final extension with its leading dot. |
| `GetFileName` | Missing | R3 | Extract the last path component including the extension. |
| `GetFileNameWithoutExt` | Missing | R3 | Extract the file name and remove its final extension. |
| `GetDirectoryPath` | Missing | R3 | Extract the directory containing the file. |
| `GetPrevDirectoryPath` | Missing | R3 | Find the parent of the supplied directory. |
| `GetWorkingDirectory` | Missing | R3 | Return the directory used for relative paths. |
| `GetApplicationDirectory` | Missing | R3 | Locate the directory containing the running executable. |
| `MakeDirectory` | Missing | R3 | Create a directory and any missing parents. |
| `ChangeDirectory` | Missing | R3 | Set the process working directory and report failure. |
| `IsPathFile` | Missing | R3 | Classify a path as a file. |
| `IsPathDirectory` | Missing | R3 | Classify a path as a directory. |
| `IsPathAbsolute` | Missing | R3 | Distinguish absolute paths from relative paths. |
| `IsFileNameValid` | Missing | R3 | Check a proposed file name against the host OS rules. |

## Directory scans and dropped files

With `a.png`, `b.txt`, and `sub/c.png`, a recursive PNG scan must return the two PNG paths and count two files.
The same filter without recursion must return only `a.png`. The [unfiltered count](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/rcore.c#L2999-L3050) is three because it includes `sub`. Counting only immediate files gives two.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadDirectoryFiles` | Missing | R3 | List immediate file and directory paths. |
| `LoadDirectoryFilesEx` | Missing | R3 | Filter paths by extension or entry type with optional recursion. |
| `UnloadDirectoryFiles` | Missing | R3 | Release the directory listing and its paths. |
| `IsFileDropped` | Missing | R3 | Report whether the window received a file drop. |
| `LoadDroppedFiles` | Missing | R3 | Retrieve the paths delivered by the drop. |
| `UnloadDroppedFiles` | Missing | R3 | Release the list of dropped paths. |
| `GetDirectoryFileCount` | Missing | R3 | Count immediate files and subdirectories without descending into them. |
| `GetDirectoryFileCountEx` | Missing | R3 | Count matching entries with optional recursion and directory inclusion. |

## Compression, encoding, and checksums

Base64 must encode the three bytes `00 FF 00` as `AP8A` and decode them without losing either zero.
A DEFLATE stream from an independent encoder must expand to the original bytes.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `CompressData` | Missing | R3 | Produce DEFLATE data with an explicit length and ownership. |
| `DecompressData` | Missing | R3 | Expand DEFLATE data and report the decoded length. |
| `EncodeDataBase64` | Missing | R3 | Convert binary input to Base64 text and report its size. |
| `DecodeDataBase64` | Missing | R3 | Decode Base64 text into bytes and return their count. |
| `ComputeCRC32` | Missing | R3 | Return a 32-bit CRC for the supplied bytes. |
| `ComputeMD5` | Missing | R3 | Return the 16-byte MD5 digest of the input. |
| `ComputeSHA1` | Missing | R3 | Return the 20-byte SHA-1 digest of the input. |
| `ComputeSHA256` | Missing | R3 | Return the 32-byte SHA-256 digest of the input. |

## Event recording and playback

Record a key press and release on separate frames, then stop before a second press.
After export and reload, playback must reproduce the first two transitions at their recorded frames and omit the later press.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `LoadAutomationEventList` | Missing | R3 | Read a recording from a file or create an empty event list. |
| `UnloadAutomationEventList` | Missing | R3 | Release the storage for a recording. |
| `ExportAutomationEventList` | Missing | R3 | Write recorded frames and events to a text file. |
| `SetAutomationEventList` | Missing | R3 | Select the destination list for the next recording. |
| `SetAutomationEventBaseFrame` | Missing | R3 | Set the starting frame number for recorded events. |
| `StartAutomationEventRecording` | Missing | R3 | Begin appending events to the selected list. |
| `StopAutomationEventRecording` | Missing | R3 | Stop appending events while keeping the recording available. |
| `PlayAutomationEvent` | Missing | R3 | Apply one recorded event to the running application. |

## Keyboard and text input

The [input scenario](../../../verification/scenarios/input.md) expects two taps before one poll to yield two presses, a release, and no held key.
A repeat event adds no new press.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `IsKeyPressed` | Partial | R3 | `key_state` reports `pressed` for supported physical keys. The key list omits the keypad. |
| `IsKeyPressedRepeat` | Missing | R3 | Expose repeat events that `key_state` currently ignores. |
| `IsKeyDown` | Partial | R3 | `key_state` reports `held` for the supported subset of keys. |
| `IsKeyReleased` | Partial | R3 | `key_state` reports `released` for the supported subset of keys. |
| `IsKeyUp` | Partial | R3 | Negating `held` from `key_state` covers the supported subset of keys. |
| `GetKeyPressed` | Missing | R3 | Read pending key codes in press order and signal an empty queue. |
| `GetCharPressed` | Missing | R3 | Read committed Unicode code points in order, independently of physical keys. |
| `GetKeyName` | Missing | R3 | Translate a key position into its name on the active keyboard layout. |
| `SetExitKey` | Partial | R3 | The caller can check `key_state` for a chosen key. The close query has no exit-key setting. |

## Gamepads

With two controllers connected, pressing a button on the second must leave the first idle.
Disconnecting the second must clear its held state and mark it unavailable.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `IsGamepadAvailable` | Missing | R3 | Report whether the selected controller is connected. |
| `GetGamepadName` | Missing | R3 | Return the name of the selected controller. |
| `IsGamepadButtonPressed` | Missing | R3 | Detect a button transition from up to down on one controller. |
| `IsGamepadButtonDown` | Missing | R3 | Read whether a controller button remains held. |
| `IsGamepadButtonReleased` | Missing | R3 | Detect a button transition from down to up on one controller. |
| `IsGamepadButtonUp` | Missing | R3 | Report whether a controller button is currently up. |
| `GetGamepadButtonPressed` | Missing | R3 | Identify the most recently pressed controller button. |
| `GetGamepadAxisCount` | Missing | R3 | Report how many axes the selected controller exposes. |
| `GetGamepadAxisMovement` | Missing | R3 | Read the position of a selected analog axis. |
| `SetGamepadMappings` | Missing | R3 | Import SDL controller mappings and report the result. |
| `SetGamepadVibration` | Missing | R3 | Set independent motor strengths for a duration in seconds. |

## Mouse buttons, motion, and wheel

In the [input scenario](../../../verification/scenarios/input.md), motion to (42.5, 83.25) must preserve both fractions and the held left button.
A wheel event with horizontal movement 2 and vertical movement -3 must give -3 for the dominant axis.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `IsMouseButtonPressed` | Partial | R3 | `mouse_button_state` reports `pressed` for five of seven buttons. |
| `IsMouseButtonDown` | Partial | R3 | `mouse_button_state` reports `held` for five of seven buttons. |
| `IsMouseButtonReleased` | Partial | R3 | `mouse_button_state` reports `released` for five of seven buttons. |
| `IsMouseButtonUp` | Partial | R3 | Negating `held` from `mouse_button_state` covers five of seven buttons. |
| `GetMouseX` | Partial | R3 | `pointer_position` gives raw logical X. The caller applies offset, scale, and integer conversion. |
| `GetMouseY` | Partial | R3 | `pointer_position` gives raw logical Y. The caller applies offset, scale, and integer conversion. |
| `GetMousePosition` | Partial | R3 | `pointer_position` returns both logical coordinates without configurable offset or scale. |
| `GetMouseDelta` | Partial | R3 | Comparing `pointer_position` snapshots gives displacement only while the pointer moves freely. |
| `SetMousePosition` | Missing | R3 | Move the pointer to a requested window position. |
| `SetMouseOffset` | Missing | R3 | Apply a configurable offset to pointer coordinates. |
| `SetMouseScale` | Missing | R3 | Scale horizontal and vertical pointer coordinates independently. |
| `GetMouseWheelMove` | Missing | R3 | Return the signed movement of the wheel axis with larger magnitude. |
| `GetMouseWheelMoveV` | Missing | R3 | Report horizontal and vertical scrolling together. |
| `SetMouseCursor` | Missing | R3 | Select the system cursor shape. |

## Touch and gestures

With two fingers down, lifting the first must leave one contact with the second finger's original ID.
Spreading two fingers must trigger a pinch only when pinch recognition is enabled.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `GetTouchX` | Missing | R3 | Read the horizontal position of the first active contact. |
| `GetTouchY` | Missing | R3 | Read the vertical position of the first active contact. |
| `GetTouchPosition` | Missing | R3 | Read window coordinates for a contact by index. |
| `GetTouchPointId` | Missing | R3 | Identify a contact across changes to its index. |
| `GetTouchPointCount` | Missing | R3 | Count the contacts currently touching the screen. |
| `SetGesturesEnabled` | Missing | R3 | Select which gestures the recognizer reports. |
| `IsGestureDetected` | Missing | R3 | Test for a specified gesture in the current input state. |
| `GetGestureDetected` | Missing | R3 | Identify the most recent recognized gesture. |
| `GetGestureHoldDuration` | Missing | R3 | Report the duration of a hold in seconds. |
| `GetGestureDragVector` | Missing | R3 | Return both components of a drag displacement. |
| `GetGestureDragAngle` | Missing | R3 | Report the direction of a drag as an angle. |
| `GetGesturePinchVector` | Missing | R3 | Return the two components of a pinch displacement. |
| `GetGesturePinchAngle` | Missing | R3 | Report the orientation of the two contacts in a pinch. |

## Camera controls

A camera at (0, 0, 5) faces the origin. Moving forward one unit without rotating or zooming must place the eye at (0, 0, 4).
The custom mode must leave the pose unchanged.

| raylib | Coverage | Target | Jai equivalent or remaining behavior |
| --- | --- | --- | --- |
| `UpdateCamera` | Missing | R3 | Update `Camera3` for free, orbital, first-person, third-person, or caller-controlled movement. |
| `UpdateCameraPro` | Missing | R3 | Apply explicit movement, rotation, and zoom to a `Camera3` pose. |
