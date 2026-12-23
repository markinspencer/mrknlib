# Verify the scoped game loop on Windows

Use a connected Windows x64 desktop at 100% scale. Prepare the toolchain
and build the introductory project outside the library checkout.
[Toolchain setup](../../README.md#set-up-window-and-graphics-tools) · [Introductory project](first-use.md#run-your-first-loop)

Run the example on Vulkan and Direct3D 12. The gold square moves to the
right at 100 units per second with a 30 FPS limit. Hold Space and expect
one change to white. Release and press Space again to return to gold.
Minimize and restore. Check that drawing resumes. Close the window and
expect exit code 0. Run again and exit with Escape.

## Run the public API fixture

From the library root in the same configured PowerShell session, build and
run the same [fixture](../fixtures/loop.jai) once per backend. Keep the
desktop available for the fixture's resize and minimize operations.

```powershell
$run = New-Item -ItemType Directory -Path "verification/runs/loop-$(Get-Date -Format yyyyMMdd-HHmmss)"
foreach ($backend in 'vulkan', 'd3d12') {
    $out = New-Item -ItemType Directory -Path "$($run.FullName)/$backend"
    $package = Join-Path $PWD "build/$($run.Name)-$backend"
    .\tools\build-project.ps1 -Source verification/fixtures/loop.jai -Backend $backend -OutputDirectory $package
    & "$package/loop.exe" $out.FullName > "$out/loop.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $backend/loop.log" }
}
```

Expect the selected renderer, the final `PASS` line and exit code 0
from each run.

| Check | Expected result |
| --- | --- |
| Mixed drawing | `explicit.bmp` and `scoped.bmp` match each other and the same RGB reference at every pixel. A 24 by 16 orange rectangle starts at (8, 12), a teal 3D triangle sits in the center and a white 12 by 6 overlay covers part of it. |
| Conflicting ownership | A scoped call during an explicit or scoped frame reports failure. The outer frame presents. The queued key reaches the next valid update once, and repeated reads within one update retain the same edge. |
| Scope exits | A caller `return`, `continue` or `break` discards the magenta frame. A draw error reaches the surrounding caller. Leaving a view open reports a failure. A deferred view close inside the body runs before presentation. |
| Recovery | `retained.bmp` shows the prior scene. `recovered.bmp` matches it after the next successful call. |
| Minimize and resize | Minimizing during a frame skips presentation. Calls made while minimized wait briefly, read events and skip the body. FPS stays at the previous sample. `restored.bmp` matches the resized 400 by 240 reference. |
| Close and reopen | The query leaves the pending close request queued. The next scoped call processes it and leaves the window alive until the caller closes it. The reopened window starts with zero delta and FPS. `reopened.bmp` matches the original scene. |
| Timing | At an 8 FPS cap, the first update has zero delta and the next updates measure the interval between successive ready frames. Successful calls take at least 124 ms and FPS reaches a positive value no greater than 8. |
| Host mode | The scoped call fails during and outside a host event poll. The host still receives and forwards the queued key. Explicit ownership remains available. |

Inspect the captures on each renderer. Repeat with Vulkan validation and
the API dump layer, then with the Direct3D 12 debug layer if installed.
In the Vulkan log expect ten successful presentations and 22 draws. The
intervals bounded by `BEGIN abandoned frames` and `BEGIN skipped frames`
and their corresponding `END` markers have zero acquire, draw, submit or
present calls. Keep the exact command, compiler and SDL versions, renderer,
logs and images. Record any unavailable diagnostic layer.
[Native diagnostics](renderers.md) · [R2 scope](release-2.md)

Run the existing explicit ownership and SDL forwarding checks on the same
builds. Keep their expected results and imagery.
[Frame ownership and recovery](frame-recovery.md) · [Ordinary and host input](input.md)
