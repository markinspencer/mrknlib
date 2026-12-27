# Draw your first frame from a separate Jai project

Open a window and animate a square with automatic event polling and frame
presentation. Then try the explicit API with a pointer, a sprite and a small
indexed scene. Use the [frame owner exercise](#try-public-frame-ownership)
to test early returns with explicit ownership.

Use [Signal Ridge](../../examples/external/ridge/README.md) to build an external
3D project with the scoped loop, lit meshes and a measured overlay.

## Run your first loop

On a Windows x64 desktop, prepare [Jacket and MSVC](../../README.md#build-the-standalone-consumer)
and the [graphics tools](../../README.md#set-up-window-and-graphics-tools) for
your renderer. Use Jacket 0.47.0, SDL 3.4.22 and DXC. Vulkan also needs the
Vulkan SDK. For a read-only checkout, use only the environment setup steps.

From the library root, copy the [introductory source](../../examples/external/loop/main.jai)
to a separate project. Set `$backend = 'd3d12'` to select Direct3D 12.

```powershell
$lib = $PWD.Path
$backend = 'vulkan'
$intro = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("First loop " + [guid]::NewGuid()))
Copy-Item -LiteralPath "$lib/examples/external/loop/main.jai" -Destination $intro.FullName
Push-Location -LiteralPath $intro.FullName
try {
    & "$lib/tools/build-project.ps1" -Source .\main.jai -Backend $backend
    .\build\main.exe
    if ($LASTEXITCODE) { throw 'Introductory loop failed' }
} finally {
    Pop-Location
}
```

The gold square moves to the right. Hold Space to turn it white once, then
release and press Space again to turn it gold. Minimize and restore the
window and watch the square resume. Close the window. Run it again and
press Escape to exit.

Open `main.jai` in the new project. `draw_frame` polls once and runs its block
with the current input snapshot and frame time. The caller sets the 30 FPS
limit and advances the square at 100 units per second. The block draws
and returns to `draw_frame` to present. Escape leaves the loop from the
block and discards any pending drawing. The enclosing function closes the
window through its `defer`.

The [recovery fixture](loop.md#run-the-public-api-fixture) tries a bad draw
after queuing a magenta rectangle. It returns the draw diagnostic, keeps
the previous image visible and draws again on the same window. To retry
in your own code, [go on after the error](../../modules/mrknlib/frames.md#go-on-after-an-error)
with the window still open.

`draw_frame` polls automatically for a window opened with `init_window`. If
your application reads SDL events and draws with `draw_frame`, open the window
with `init_window_for_host_events`. Each call then draws from the last poll
your application completed. See the [host event guide](../../modules/mrknlib/events.md).

Use explicit frame ownership with either opener when you update while the
window is minimized or control when pending work presents.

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
Press and hold the left button to turn it orange. Drag to (295, 151) and
release. The rectangle stays orange until the next press. Close the window for
exit code 0.

The caller owns the loop. `window_should_close()` reports the close button and
Escape. `end_drawing()` shows the picture and reads the events for the next
round, also while the window is minimized. Read diagnostics before the next
temporary storage reset. [Other frame loops](../../modules/mrknlib/frames.md)

## Add a sprite and fix two errors

Edit the project copy of `main.jai`. Insert the following after
`defer m.close_window();`. Leave `sprite` empty for the first run.

```jai
    tile_path: string;
    tile_path, error = m.package_asset_path("tile.bmp");
    if error return error;
    tile: m.Texture2D;
    tile, error = m.load_texture(tile_path);
    if error return error;
    defer m.unload_texture(tile);

    sprite: m.Texture2D;
```

After `draw_rectangle`, before `end_drawing`, call `draw_texture` and capture
both results. A rejected draw returns a diagnostic and leaves earlier
work intact, so retry once in the same frame.

```jai
        ok, error = m.draw_texture(sprite, .{16, 16}, 0, 24);
        if !ok {
            if sprite.id return error;
            print("%\n", error);
            sprite = tile;
            ok, error = m.draw_texture(sprite, .{16, 16}, 0, 24);
            if !ok return error;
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

Expect `Load a texture before drawing it. This one is empty or already unloaded.`
once. The retry draws
a 48 by 48 tile at (16, 16). The top row is yellow and coral. The bottom row
is blue and mint. Click and drag again. Close the window for exit code 0.

For normal use, leave `sprite` out and draw `tile` with one call and its error
check. `m.draw_texture(tile, 16, 16)` draws the original 2 by 2 image.
Positions are logical window units from the top left. The rotation turns the
image around its top left corner. Scale multiplies the width and height.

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
close. Calling `m.poll_input_events()` as well would drain events the host needs.
This example reads its own events without maintaining mrknlib input snapshots.
For a host that also wants library snapshots, see the [event-forwarding guide](../../modules/mrknlib/events.md).

The quad uses four positions in world units, normalized UVs and six
zero-based indices. Create it once. The renderer copies the input arrays.
Draw the solid square with `draw_mesh(mesh, transform = pose, tint = mint)`.
It needs no texture handle or release, because the renderer uploads one white
pixel itself and uses it again.
Add `texture = tile` for the center square at the default identity
transform. Pass `instances = copies` and `texture = tile` to draw the
four smaller squares in one call. Each instance supplies its transform.
Mesh tints must be opaque. End the view before drawing the label in
window units.

Each successful load or creation gets a matching `defer`. The frame's
cancellation defer runs on a scene draw error before Jai releases the
font, textures and mesh and closes the window. The caller reports the
original draw diagnostic.

Keep the command, compiler version, library revision, package inventory, diagnostics,
exit codes and client captures for each renderer. Keep the
[historical reference](first-use-reference.md) separate. Return to
`$lib` and remove only your disposable project folders after saving the evidence.

## Try public frame ownership

Start from the pointer project above. Keep its click behavior and close
handling. Call `poll_input_events()` once per round, because `end_frame` reads
no events. Build with the public module. Open a window, handle
events and draw the rectangle on each ready frame. Minimize and restore
the window. Verify that a skipped begin has no diagnostic and the next
drawable iteration can present. Try to begin before opening the window
and verify the failed status and diagnostic.

Move the rectangle and the sprite draw into a helper that begins and
finishes its own frame with `begin_frame` and `end_frame(owner)`. Add a single
deferred `cancel_frame(owner)` after a ready begin. Return any draw error with
its original diagnostic. Use the empty `sprite` from the earlier exercise to
abandon a frame after queuing the rectangle. On that specific error, print the
message, set `sprite` to `tile` and try again on the same window. Check that
the previous image stays visible on the abandoned iteration and that the
rectangle and sprite both appear on the next successful one. Run this check
with the same caller on Vulkan and Direct3D 12.
