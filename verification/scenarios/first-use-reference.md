# First-use historical reference

## Replay the Release 1 examples on Windows

Use the [observed results](../reference/release-1.md) and [RGB hashes](../reference/release-1-rgb.tsv)
to compare a new caller with Release 1. Run each version against its own module,
shaders, and assets. Match the inputs and settings before comparing outputs.

### Export Release 1

Start in the current checkout in PowerShell 7 with the x64 MSVC tools set up.
Use a connected Windows desktop at 100% scale.

```powershell
$ErrorActionPreference = 'Stop'
$revision = '761be0835c0f784cf1ea2663028c60ae75ad6a67'
$run = (New-Item -ItemType Directory "verification\runs\issue-55\replay-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$src = (New-Item -ItemType Directory "$run\Release 1").FullName
git archive --format=tar -o "$run\r1.tar" $revision
if ($LASTEXITCODE) { throw 'Release 1 export failed' }
tar -xf "$run\r1.tar" -C $src
if ($LASTEXITCODE) { throw 'Release 1 extraction failed' }
Set-Location -LiteralPath $src
```

Use the exported `README.md` for Jacket, SDL3, and Vulkan setup. Keep the
matching x64 `SDL3.dll` beside each graphical executable. Follow the exported
`verification/scenarios/consumer.md` in separate copies for the standalone import.
Return to `$src`. Use Python 3.12 or later for the disk audio fixture.

```powershell
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:SDL_WINDOW_ACTIVATE_WHEN_RAISED = '0'
$env:SDL_MOUSE_AUTO_CAPTURE = '0'
$env:SDL_AUDIO_DRIVER = 'disk'
$env:MRKN_D3D12_DEBUG = '1'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
Push-Location $run
try {
    python "$src\verification\fixtures\playback.py" generate
    if ($LASTEXITCODE) { throw 'Tone generation failed' }
} finally {
    Pop-Location
}
```

### Run each example

Run the following block from `$src`. Repeat with `$backend = 'd3d12'`.
Keep one log per program. Save the [client images](#capture-the-same-inputs)
before closing each window. The sound example uses the generated `left.wav`.

```powershell
$backend = 'vulkan'
$out = (New-Item -ItemType Directory "$run\$backend").FullName
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw "Shader build failed for $backend" }
$names = 'consumer', 'pointer', 'camera', 'shapes', 'texture', 'sprites', 'effects'
$names += 'targets', 'measure', 'text', 'camera3', 'mesh', 'model', 'sound'
foreach ($name in $names) {
    $exe = "$src\build\$name-$backend.exe"
    jaic "examples/$name.jai" -import_dir modules -exe $exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Build failed for $name" }
    if ($name -eq 'sprites') {
        Push-Location $out
        try {
            & { $ErrorActionPreference = 'Continue'; & $exe > missing.log 2>&1 }
            if ($LASTEXITCODE -ne 1 -or !(Select-String -Path missing.log -SimpleMatch 'verification/fixtures/texture.bmp')) {
                throw 'Expected the missing atlas diagnostic'
            }
        } finally {
            Pop-Location
        }
    }
    $options = @()
    if ($name -eq 'sound') {
        $env:SDL_AUDIO_DISK_OUTPUT_FILE = "$out\idle.raw"
        $options = @("$run\left.wav")
    }
    & { $ErrorActionPreference = 'Continue'; & $exe @options > "$out\$name.log" 2>&1 }
    if ($LASTEXITCODE) { throw "Check $out\$name.log" }
}
```

Repeat the sound launch with a nonexistent WAV and a fresh `no-file.raw` path.
For a separate run with `left.wav`, set `SDL_AUDIO_DRIVER` to `mrknlib-missing`.
Restore `disk` before the next launch. Log both failures and capture the idle pads.

### Capture the same inputs

Capture the client area only, with (0, 0) at the top left. Release 1's
`verification/fixtures/capture/module.jai` uses `PrintWindow` with
`PW_CLIENTONLY | PW_RENDERFULLCONTENT`. Match each owned window by title
and process ID. Wait for the expected pixels after each action.
A timeout or a stretched copy of an earlier frame fails the comparison.

1. For `pointer`, save one image per action below. Start at 640 by 360.
   Resize to 800 by 480 and repeat. Minimize, restore, and repeat at that size.
   Add (160, 120) to steps 1 through 11 in both larger runs.
   Keep step 12 at (8, 7). Expect one color change per left press.
2. For `camera`, move to (320, 180). Leave the other examples at their
   initial settings. Save the initial image of each drawing example.
3. For `targets`, `text`, `camera3`, `mesh`, and `model`, capture again at
   800 by 480. Minimize and restore. Require the same RGB after restoration.
   Use the resize checks in the exported `verification/scenarios/windows.md`.
4. Close each window. Check the exit code and logs against
   the [results](../reference/release-1.md).
   Compare the decoded RGB in top-to-bottom rows, three bytes per pixel,
   without alpha, headers, or padding. The manifest uses SHA-256 of these bytes.

| Step | Action | Center at 640 by 360 | Fill |
| --- | --- | --- | --- |
| 1, 2 | Move twice | (120, 90), (470, 255) | Blue |
| 3 | Press left | (470, 255) | Orange |
| 4, 5, 6 | Drag | (295, 151), (212, 111), (379, 213) | Orange |
| 7, 8 | Release, move | (379, 213), (191, 162) | Orange |
| 9, 10 | Press left, release | (191, 162) | Blue |
| 11, 12 | Move to the edge | (84, 245), (8, 7) | Blue |

### Check skipped frames and native work

Run these fixtures after each example block with the same `$backend` and `$out`.
The first fixture runs from its output folder. The second needs the shaders in `$src`.

```powershell
$frames = (New-Item -ItemType Directory "$out\frames").FullName
jaic verification/fixtures/frames.jai -import_dir modules -exe build/frames.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Frame build failed' }
Push-Location $frames
try {
    & { $ErrorActionPreference = 'Continue'; & "$src\build\frames.exe" $backend > frames.log 2>&1 }
    if ($LASTEXITCODE) { throw 'Frame check failed' }
} finally {
    Pop-Location
}
jaic verification/fixtures/instances.jai -import_dir modules -exe build/instances.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Instance build failed' }
& { $ErrorActionPreference = 'Continue'; .\build\instances.exe $out > "$out\instances.log" 2>&1 }
if ($LASTEXITCODE) { throw 'Instance check failed' }
```

Export a fresh copy for tracing. Run at the initial sizes.
For `pointer`, repeat steps 1 through 3. Keep the original builds and captures
for comparison. Use the exported `verification/scenarios/geometry.md` for native
draw counts and `frames.md` in the same folder for the suspension intervals.

- For Vulkan, add `VK_LAYER_LUNARG_api_dump` after validation in `VK_INSTANCE_LAYERS`,
  separated by a semicolon. Set `VK_APIDUMP_DETAILED` and `VK_APIDUMP_FLUSH` to `true`.
  Count `vkCmdDraw` and `vkCmdDrawIndexed` up to each successful `vkQueuePresentKHR`.
- For Direct3D 12, copy `modules` to a separate folder. Log the arguments at both
  `DrawInstanced` and both `DrawIndexedInstanced` sites in `mrknlib/d3d12/module.jai`.
  Log `ExecuteCommandLists` and the result of `Present`. Rebuild with `-import_dir`
  pointing at the copy. Count draws through each successful `Present`.
- Match traced images to the originals. Compare vertex or index counts and
  instance counts in order. Check for successful work before and after each
  suspension. Require zero Vulkan acquisitions and no submissions or
  presentations on either renderer during each suspension.

Keep logs, captures, and audio in the local run folder. Record unavailable
diagnostics. Investigate warnings, failed presentations, and incomplete shutdown.
Close the session to clear the environment overrides.

The #55 historical design trial records the experimental callers and their observations.
Complete the [public first-use trial](first-use.md) before consulting it.

## Try the proposed calls

Use the separate trial module from #55. From the library root, repeat the
pointer setup in a fresh project for the backend you want to try. Leave
`tile.bmp` absent until the missing-file check.

1. Before building, set `$modules = Read-Host 'Full path to the trial module directory'`.
   Select the parent of the trial's `mrknlib` subdirectory. From the trial
   project, build its shaders and executable, then launch from that directory.

   ```powershell
   & "$lib\tools\build-shaders.ps1" -Backend $backend
   jaic main.jai -import_dir "$modules" -exe demo.exe -deps_file sources.txt - "mrkn_backend=$backend"
   if ($LASTEXITCODE) { throw 'Trial build failed' }
   .\demo.exe
   ```

   Check `sources.txt` so you know which module the compiler used.
2. Keep the pointer's event poll, click behavior and close handling. In
   each iteration call `owner, start_error := m.begin_frame(.{17, 24, 39, 255});`.
   Return a nonempty `start_error` from `show`. A zero `owner.id` with an
   empty message means skip. Sleep and continue without drawing or cleanup.
   A nonzero ID gives this iteration ownership of the frame. After drawing
   the rectangle, call `ok, error = m.end_frame(owner);`. For the current
   owner, this closes the frame even if presentation skips or fails. Return
   a nonempty `error`. If `ok` is false and the message is empty, sleep and
   start the next iteration. Build and confirm that the rectangle follows
   the pointer.
3. Load the texture with `m.load_texture("tile.bmp")` in the prototype and
   use the sprite exercise's scale `m.Vec2.{0, 24}`.
   Register `defer m.release_texture(tile);` after a successful load. The
   existing window close defer comes first in the source so Jai releases
   the texture before closing the window. Move the rectangle into this
   file-level helper and add the sprite there.

   ```jai
   draw :: (tile: m.Texture, scale: m.Vec2, fill: m.Color) -> bool, string {
       x, y := m.pointer_position();
       m.draw_rectangle(x - 32, y - 20, 64, 40, fill);
       ok, error := m.draw_sprite(tile, .{16, 16}, scale = scale);
       return ok, error;
   }
   ```

   Call `ok, error = draw(tile, scale, fill);` before `end_frame(owner)`.
   If the draw succeeds, finish the frame as in step 2. If it fails, keep
   the draw diagnostic and call `cancelled, issue := m.cancel_frame(owner);`
   before leaving the iteration or running the resource defers. Cancellation
   discards the unsubmitted frame, including the queued rectangle. Use
   exactly one finish path for each successful begin. A stale owner cannot
   finish or cancel a later frame.

   If cancellation fails, return the original draw diagnostic with the
   cancellation diagnostic appended, for example with
   `tprint("% (%)", error, issue)`. Use a fallback message for either
   failure if its string is empty. Treat this as fatal.

   After a successful cancellation, check for the deliberately invalid
   input with `scale.x == 0 && scale.y == 24` and require the exact draw
   diagnostic `Both sprite scale factors must be positive.`. For this
   exercise alone, if both match, print the diagnostic, set `scale.x = 24;`
   and continue. The next drawable iteration calls `begin_frame` again
   and draws both shapes with a fresh owner. Return any other draw
   failure, even on the first iteration. A zero-scale draw reporting
   success fails the exercise. In ordinary code, start with
   `m.Vec2.{24, 24}` and return the draw failure directly after cleanup.
   Treat diagnostic text as a message for people.

   Print or copy diagnostics before the next `reset_temporary_storage()`.
   Keep that reset at the start of the loop. On a fatal return, let
   `show` run its defers and have `main` print the message before any
   reset. If a message must survive a reset, copy its bytes to storage
   that outlives the reset.
4. Build with the tile missing. Expect exit code 1 and a diagnostic
   naming `tile.bmp`. Run `& "$lib\examples\external\make-tile.ps1"` from
   the trial project to write the tile alongside `demo.exe`, then relaunch.
   Expect the exact scale error once, followed by the four-color 48 by
   48 tile at (16, 16) and the working pointer in the same window.
   Click and drag, then close for exit code 0. Repeat with the other
   renderer. Record each lookup or guess before reading the #55 attempts.

### Compare the two attempts

Both started with an empty Jai program. Each added a moving rectangle
before loading the same generated tile. Both gave identical images on
Vulkan and Direct3D 12 at four input positions and button states. Both
rejected the zero scale, discarded the frame and drew the corrected
sprite in the next drawable frame on the same window.

Choose the explicit owner. It lets the caller keep locals and distinguish
begin, draw and presentation failures at the point of failure. The callback
automates cleanup, but the application must pass state into the callback
and carry a rejection flag back to the loop for this retry policy.

<details>
<summary>Attempt A. The caller owns the frame.</summary>

```jai
#import "Basic";
m :: #import "mrknlib";

show :: () -> string {
    ok, error := m.open_window("Pointer", 640, 360);
    if !ok return error;
    defer m.close_window();

    tile: m.Texture;
    tile, error = m.load_texture("tile.bmp");
    if error return error;
    defer m.release_texture(tile);

    fill := m.Color.{56, 189, 248, 255};
    scale := m.Vec2.{0, 24};
    alternate := m.Color.{251, 146, 60, 255};
    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;
        if m.mouse_button_state(.LEFT).press_count % 2 == 1 swap(*fill, *alternate);

        owner, start_error := m.begin_frame(.{17, 24, 39, 255});
        if start_error return start_error;
        if !owner.id {
            sleep_milliseconds(16);
            continue;
        }
        x, y := m.pointer_position();
        m.draw_rectangle(x - 32, y - 20, 64, 40, fill);
        ok, error = m.draw_sprite(tile, .{16, 16}, scale = scale);
        if !ok {
            cancelled, issue := m.cancel_frame(owner);
            if !cancelled return tprint("% (%)", error, issue);
            if scale.x != 0 return error;
            print("%\n", error);
            scale.x = 24;
            continue;
        }
        ok, error = m.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

main :: () {
    error := show();
    if error {
        print("%\n", error);
        exit(1);
    }
}
```

</details>

<details>
<summary>Attempt B. The renderer calls the drawing procedure and owns cleanup.</summary>

```jai
#import "Basic";
m :: #import "mrknlib";

Pointer :: struct {
    fill: m.Color;
    tile: m.Texture;
    scale: m.Vec2;
    rejected: bool;
}

draw :: (pointer: *Pointer) -> string {
    x, y := m.pointer_position();
    m.draw_rectangle(x - 32, y - 20, 64, 40, pointer.fill);
    ok, error := m.draw_sprite(pointer.tile, .{16, 16}, scale = pointer.scale);
    pointer.rejected = !ok;
    if !ok return error;
    return "";
}

show :: () -> string {
    ok, error := m.open_window("Pointer", 640, 360);
    if !ok return error;
    defer m.close_window();

    tile: m.Texture;
    tile, error = m.load_texture("tile.bmp");
    if error return error;
    defer m.release_texture(tile);

    pointer := Pointer.{fill = .{56, 189, 248, 255}, tile = tile, scale = .{0, 24}};
    alternate := m.Color.{251, 146, 60, 255};
    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;
        if m.mouse_button_state(.LEFT).press_count % 2 == 1 swap(*pointer.fill, *alternate);

        ok, error = m.render_frame(.{17, 24, 39, 255}, *pointer, draw);
        if error && pointer.rejected && pointer.scale.x == 0 {
            print("%\n", error);
            pointer.scale.x = 24;
            continue;
        }
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

main :: () {
    error := show();
    if error {
        print("%\n", error);
        exit(1);
    }
}
```

</details>

### Apply the choice to the scene

The trial host called `m.begin_input()` once before its SDL loop and
`m.forward_event(*event)` for every event. It still processed wheel events
itself. After the loop it read `window_should_close()` and
`key_state(.ESCAPE).pressed`. Ordinary polling stayed unchanged.

The trial removed `scene.white` and its creation and release. Inside the
view, the mesh and instance data come first. Name the texture and tint.
The trial only tested texture omission on a scalar draw.

```jai
    ok, error = m.draw_mesh(scene.quad, transform = .{offset = .{-2, 0, 0}},
                            tint = .{65, 211, 175, 255});
    if !ok return error;
    ok, error = m.draw_mesh(scene.quad, texture = scene.tile);
    if !ok return error;
    ok, error = m.draw_mesh_instances(scene.quad, scene.copies, texture = scene.tile);
    if !ok return error;
```

Use the pointer trial's begin and skip checks. In the outer loop,
finish a successful begin this way.

```jai
        error = draw(*scene);
        if error {
            cancelled, issue := m.cancel_frame(owner);
            if !cancelled return tprint("% (%)", error, issue);
            return error;
        }
        ok, error = m.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
```

The chosen form produced four native draws for the solid square, textured
square, instance group and label together. Pixels matched the public scene
before and after a wheel event, resize and restore. The trial used a private
white texture. It did not establish device-loss behavior, safe cancellation
in every scope or a production event API.

### Lookups, guesses and remaining work

| What the caller had to find or guess | Release check |
| --- | --- |
| Looked up the shader destination and guessed which folder to launch from. Both the shader tree and the relative BMP path depend on it. | #61 must run a relocated shader package from another directory. #68 must explain where application assets live. |
| `renderer_info()` returns a description. The trial used separate builds and native diagnostics to confirm the renderer. | #62 must identify an active renderer and pixel extent without parsing its label. |
| Looked up the empty error on a skipped begin. Guessed whether cleanup after a return could affect the next frame. | #63 must preserve the cause, reject stale cleanup and recover from unfinished views, effects and targets. |
| Expected the mesh result pair for sprites. The current API needed an immediate second lookup. | #64 must return the cause directly and preserve compatible draws around a rejection. |
| Had to decide who consumes wheel and close events. | #65 must give the host every event once and match ordinary input snapshots. |
| Looked up tint alpha, UV origin, and texture placement before the instance list. Solid draws still needed a white pixel. | #81 must allow omission, reject invalid explicit textures and preserve pixels, depth and batches. |
| Looked up the measurement units before centering the overlay. This demo uses unlit geometry and nearest sampling. | #67 and #82 cover optional lighting and filtering. #68 must show the complete external workflow with the same loop. |

#56 records the fresh reader's result and repeats the exercise after
any correction. #66 repeats it against the implemented public API.
