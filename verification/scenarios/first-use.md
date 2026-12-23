# Draw your first frame from a separate Jai project

Build a pointer that changes color when you click. Add a sprite, fix two errors,
then run a small indexed scene. The two projects below use the current public
module. Use [frame owner checks](#try-public-frame-ownership) to test
early returns. The historical [design trial](#try-the-proposed-calls)
needs the separate experimental module from #55.

## Start the pointer

On a Windows x64 desktop, use the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [graphics setup](../../README.md#set-up-window-and-graphics-tools) for your renderer.
Use Jacket 0.47.0, SDL 3.4.22 and DXC. Vulkan also needs the Vulkan SDK.
For a read-only library, use only the toolchain environment setup steps.

In the same configured PowerShell session, start in the library root to record
its path. The commands below create a separate project outside the library
checkout with its own [main.jai](../../examples/external/pointer/main.jai).
Set `$backend = 'd3d12'` to build for Direct3D 12.

```powershell
$lib = $PWD.Path
$example = 'pointer'
$backend = 'vulkan'
$project = Join-Path $env:TEMP ("First $example " + [guid]::NewGuid())
New-Item -ItemType Directory -Path $project -ErrorAction Stop | Out-Null
Copy-Item -LiteralPath "$lib\examples\external\$example\main.jai" -Destination $project -ErrorAction Stop
if ($example -eq 'scene') {
    $assets = New-Item -ItemType Directory -Path "$project\assets" -ErrorAction Stop
    Copy-Item -LiteralPath "$lib\assets\fonts\6x13.bdf" -Destination $assets.FullName -ErrorAction Stop
    & "$lib\examples\external\make-tile.ps1" -OutputDirectory $assets.FullName
}
Set-Location -LiteralPath $project
```

Use the library builder from the project folder. Repeat the build after edits.

```powershell
& "$lib\tools\build-project.ps1" -Source .\main.jai -Backend $backend
.\build\main.exe
$LASTEXITCODE
```

The first command produces the executable, SDL3 and the matching shaders
under `build`. The launch works by path from any directory. Use
`-OutputDirectory 'My package'` to keep a second build in another folder.

Move the pointer to (120, 90) in the client. At 100% display scale expect
a blue 64 by 40 rectangle covering columns 88 through 151 and rows 70 through 109.
Click once to turn it orange. Drag to (295, 151). The rectangle stays orange
until the next click. Close the window for exit code 0.

The caller owns the loop. Poll once, even when minimized. After
`begin_frame`, use the returned owner's status to decide whether to
draw, skip this iteration or report a failure. A ready owner can be
passed to `end_frame(owner)` or `cancel_frame(owner)`.
Read diagnostics before the next temporary storage reset.
[Frame ownership](../../modules/mrknlib/frames.md)

## Add a sprite and fix two errors

Edit the project copy of `main.jai`. Insert the following after
`defer m.close_window();`. Leave the zero scale in place for the first run.

```jai
    tile_path: string;
    tile_path, error = m.package_asset_path("tile.bmp");
    if error return error;
    tile: m.Texture;
    tile, error = m.load_texture(tile_path);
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

Build and run again. Expect exit code 1 and a diagnostic naming the
missing `assets/tile.bmp` beside the executable. Generate the source tile
in the project and rebuild to copy it into the package.

```powershell
& "$lib\examples\external\make-tile.ps1" -OutputDirectory .\assets
& "$lib\tools\build-project.ps1" -Source .\main.jai -Backend $backend
.\build\main.exe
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

The scene loads its font and tile from the package's `assets` directory.
Move `build` and launch `main.exe` by its new path. Pass an image filename
as the first program argument to override the packaged tile. A relative
override starts in the launch directory.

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
This example reads its own events without maintaining mrknlib input snapshots.
For a host that also wants library snapshots, see the [event-forwarding guide](../../modules/mrknlib/events.md).

The quad uses four positions in world units, normalized UVs and six
zero-based indices. Create it once. The renderer copies the input arrays.
Draw the same mesh with a white pixel and tint for the solid square, then
with the tile at the default identity transform. Each instance supplies
its own transform. Mesh tints must be opaque. End the view before drawing
the label in window units.

Each successful load or creation gets a matching `defer`. The frame's
cancellation defer runs on a scene draw error before Jai releases the
font, textures and mesh and closes the window. The caller reports the
original draw diagnostic.

Keep the command, compiler version, library revision, package inventory, diagnostics,
exit codes and client captures for each renderer. Keep the
[Release 1 reference](first-use-reference.md) separate. Return to
`$lib` and remove only your disposable project folders after saving the evidence.

## Try public frame ownership

Start from the pointer project above. Keep its event poll, click behavior
and close handling. Build with the public module. Open a window, handle
events and draw the rectangle on each ready frame. Minimize and restore
the window. Verify that a skipped begin has no diagnostic and the next
drawable iteration can present. Try to begin before opening the window
and verify the failed status and diagnostic.

Move the rectangle and the sprite draw into a helper that begins and
finishes its own frame. Add a single deferred cancellation after a ready
begin. Return any draw error with its original diagnostic. Use the
zero-scale sprite from the earlier exercise to abandon a frame after
queuing the rectangle. On that specific error, print the message, correct
the scale and try again on the same window. Check that the previous image
stays visible on the abandoned iteration and that the rectangle and
sprite both appear on the next successful one. Run this check with the
same caller on Vulkan and Direct3D 12.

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
