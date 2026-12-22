# Draw your first frame from a separate Jai project

Build a pointer that changes color when you click. Add a sprite, fix two errors,
then run a small indexed scene. The two projects below use the current public
module. The [design trial](#try-the-proposed-calls-for-t-058) needs a separate
experimental module.

## Start the pointer

On a Windows x64 desktop, use the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [graphics setup](../../README.md#set-up-window-and-graphics-tools) for your renderer.
Use Jacket 0.47.0, SDL 3.4.22 and DXC. Vulkan also needs the Vulkan SDK.

Start PowerShell in the library root. This creates a new project under
`$env:TEMP` with its own [main.jai](../../examples/external/pointer/main.jai).
For Direct3D 12 set `$backend = 'd3d12'`. Keep the whole shader directory,
including its manifests.

```powershell
$lib = $PWD.Path
$example = 'pointer'
$backend = 'vulkan'
$modules = Join-Path $lib 'modules'
$project = Join-Path $env:TEMP ("First $example " + [guid]::NewGuid())

powershell.exe -NoProfile -File "$lib\tools\build-shaders.ps1" -Backend $backend
if ($LASTEXITCODE) { throw 'Shader build failed' }
$folder = if ($backend -eq 'vulkan') { 'shaders' } else { 'dxil' }
New-Item -ItemType Directory -Path "$project\build" -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath "$lib\build\$folder" -Destination "$project\build" -Recurse -ErrorAction Stop
Copy-Item -LiteralPath "$lib\examples\external\$example\main.jai" -Destination $project -ErrorAction Stop
Set-Location -LiteralPath $project
if ($example -eq 'scene') {
    Copy-Item -LiteralPath "$lib\assets\fonts\6x13.bdf" -Destination . -ErrorAction Stop
    powershell.exe -NoProfile -File "$lib\examples\external\make-tile.ps1"
    if ($LASTEXITCODE) { throw 'Tile generation failed' }
}
```

Build and run from the project folder. Repeat this block after every edit.
Check that `sources.txt` names your project's `main.jai` and the selected
`mrknlib\module.jai`.

```powershell
jaic main.jai -import_dir "$modules" -exe demo.exe -deps_file sources.txt - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Jai build failed' }
.\demo.exe
$LASTEXITCODE
```

Move the pointer to (120, 90) in the client. At 100% display scale expect
a blue 64 by 40 rectangle covering columns 88 through 151 and rows 70 through 109.
Click once to turn it orange. Drag to (295, 151). The rectangle stays orange
until the next click. Close the window for exit code 0.

The caller owns the loop. Poll once, even when minimized. A failed
`begin_frame` with an empty message means skip this iteration. Only
a successful begin needs `end_frame`. An error from presentation also
ends that frame. Read diagnostics before the next temporary storage reset.

## Add a sprite and fix two errors

Edit the project copy of `main.jai`. Insert the following after
`defer m.close_window();`. Leave the zero scale in place for the first run.

```jai
    tile: m.Texture;
    tile, error = m.load_texture("tile.bmp");
    if error return error;
    defer m.release_texture(tile);

    scale := m.Vec2.{0, 24};
```

After `draw_rectangle`, before `end_frame`, try the draw. The current
module returns a boolean. Read the reason immediately. A rejected draw
leaves earlier work intact, so retry once in the same frame.

```jai
        if !m.draw_sprite(tile, .{16, 16}, scale = scale) {
            error = m.draw_sprite_error();
            if scale.x != 0 return error;
            print("%\n", error);
            scale.x = 24;
            if !m.draw_sprite(tile, .{16, 16}, scale = scale) return m.draw_sprite_error();
        }
```

Build and run again. Expect exit code 1 and `Could not open tile.bmp`.
The path starts at the working directory. Fix the missing file by running
the [tile generator](../../examples/external/make-tile.ps1) there once.
Relaunch the same binary.

```powershell
powershell.exe -NoProfile -File "$lib\examples\external\make-tile.ps1"
if ($LASTEXITCODE) { throw 'Tile generation failed' }
.\demo.exe
$LASTEXITCODE
```

Expect `Both sprite scale factors must be positive.` once. The retry draws
a 48 by 48 tile at (16, 16). The top row is yellow and coral. The bottom row
is blue and mint. Click and drag again. Close the window for exit code 0.

For normal use, start with `scale := m.Vec2.{24, 24};` and keep just the
last draw and its error check. Omit `scale` to draw the original 2 by 2
image. Positions are logical window units from the top left. The default
origin is the top-left texel. Scale multiplies the source dimensions.

## Move to an indexed scene

Run `Set-Location -LiteralPath $lib`. Repeat the setup and build blocks
with `$example = 'scene'`. Keep the pointer project for comparison.
[The scene](../../examples/external/scene/main.jai) uses the same loop
and draws a measured label with the [bundled font](../../assets/fonts/README.md).

1. Find the solid mint square, the four-color square and four smaller copies.
   Each textured square has yellow at the upper left.
2. Scroll up one notch. The camera moves closer and the squares grow.
   The label stays centered. At scale 2, `Scroll to zoom` measures 168 by 26.
   Its left edge moves from 236 to 316 when you resize from 640 by 360 to
   800 by 480. Minimize and restore. Confirm the zoom persists.
3. Close the window. Expect exit code 0. Run both projects with the other
   renderer and compare captures at the same size, position and zoom.

This single-window host reads SDL events itself for the wheel, Escape and
close. Calling `m.poll_events()` as well would drain events the host needs.
In the current API the host gives up the library's input snapshots.

The quad uses four positions in world units, normalized UVs and six
zero-based indices. Create it once. The renderer copies the input arrays.
Draw the same mesh with a white pixel and tint for the solid square, then
with the tile at the default identity transform. Each instance supplies
its own transform. Mesh tints must be opaque. End the view before drawing
the label in window units.

Each successful load or creation gets a matching `defer`. Jai releases
the font, textures and mesh before closing the window. On a scene draw
error, this version reports the cause after those defers run. Closing the window
discards any unfinished frame.

Keep the command, compiler version, revision, `sources.txt`, diagnostics,
exit codes and client captures for each renderer. Keep the
[Release 1 reference](first-use-reference.md) separate. Return to
`$lib` and remove only your disposable project folders after saving the evidence.

## Try the proposed calls for T-058

These calls ran in disposable copies only. The checked-in library still
uses the preceding API. A reviewer needs the trial module directory
from T-057. It contains a `mrknlib` subdirectory. From the library root, repeat
the setup block with `$example = 'pointer'`. Wait to generate the tile
until step 4.

1. Before building, set `$modules = Read-Host 'Full path to the trial module directory'`.
   Keep the imports, window, polling and close code in the pointer.
2. Replace the begin call with `owner, start_error := m.begin_frame(.{17, 24, 39, 255});`.
   Replace the two tests after it. Return a nonempty `start_error`.
   Sleep and continue on `!owner.id`.
   Finish a successful frame with `ok, error = m.end_frame(owner);`.
   Build and confirm that the rectangle follows the pointer.
3. Add the texture load, release and zero scale from the sprite exercise.
   Use `ok, error = m.draw_sprite(tile, .{16, 16}, scale = scale);`.
   On rejection, save the original message and call
   `cancelled, issue := m.cancel_frame(owner);`. Report both messages if
   cancellation fails. For the known bad scale, print the original message,
   set `scale.x = 24;` and continue the loop. Propagate any other error.
4. Build with the tile missing. Check the path in the diagnostic and run
   the tile generator as before. Expect the same scale error once, then
   the same tile and working pointer in the same window. Try the other
   renderer. Record each lookup or guess before comparing with the attempts.

A skipped begin has no owner. A successful begin has exactly one end or
cancellation. A stale owner cannot finish a later frame. Keep the owner
in the loop and put fallible scene drawing in `draw`. All drawing errors
from that function reach a single cancellation path.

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
| Looked up the shader destination and guessed which folder to launch from. Both the shader tree and the relative BMP path depend on it. | T-064 must run a relocated shader package from another directory. T-073 must explain where application assets live. |
| `renderer_info()` returns a description. The trial used separate builds and native diagnostics to confirm the renderer. | T-065 must identify an active renderer and pixel extent without parsing its label. |
| Looked up the empty error on a skipped begin. Guessed whether cleanup after a return could affect the next frame. | T-066 must preserve the cause, reject stale cleanup and recover from unfinished views, effects and targets. |
| Expected the mesh result pair for sprites. The current API needed an immediate second lookup. | T-067 must return the cause directly and preserve compatible draws around a rejection. |
| Had to decide who consumes wheel and close events. | T-068 must give the host every event once and match ordinary input snapshots. |
| Looked up tint alpha, UV origin, and texture placement before the instance list. Solid draws still needed a white pixel. | T-070 must allow omission, reject invalid explicit textures and preserve pixels, depth and batches. |
| Looked up the measurement units before centering the overlay. This demo uses unlit geometry and nearest sampling. | T-071 and T-072 cover optional lighting and filtering. T-073 must show the complete external workflow with the same loop. |

T-058 records the fresh reader's result and repeats the exercise after
any correction. T-069 repeats it against the implemented public API.
