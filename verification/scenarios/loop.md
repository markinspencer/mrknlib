# Verify the scoped game loop on Windows

Use a connected Windows x64 desktop at 100% scale. Prepare the toolchain
and build the introductory project outside the library checkout.
[Toolchain setup](../../README.md#set-up-window-and-graphics-tools) · [Introductory project](first-use.md#run-your-first-loop)

Run the example on Vulkan and Direct3D 12. The gold square moves to the
right at 100 units per second with a 30 FPS limit. Hold Space and expect
one change to white. Release and press Space again to return to gold.
Minimize and restore. Check that drawing resumes. Close the window and
expect exit code 0. Run again and exit with Escape.

## Run the host example

Build the [host example](../../modules/mrknlib/events.md#run-the-host-example)
outside the library checkout and run it on both renderers at 100% scale.

1. Look for a light blue 48 by 48 square moving right from the left edge at
   Y 160 on a dark blue 640 by 360 client. The top row is empty.
2. Tap Space once. Expect exactly one gold 32 by 32 mark at (16, 16), even
   though each poll drives two draws. Further taps add marks 48 pixels apart.
3. Turn the wheel up one notch. The square grows to 56 by 56.
4. Minimize. The process waits between polls and submits no GPU work. Restore
   and check that the marks remain and the square moves again.
5. Close the window for exit code 0. Run again and exit with Escape.

To check an action on a skipped draw, queue a Space tap and a minimize for
the same poll. After restoring, expect one more mark. Save a client capture
for each step and compare every pixel with the expected marks and square.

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
| Reported discards | The library logs the reason of a discarded frame once: one message for five frames with an open camera, a second one for an open 3D view, and a third one after a presented frame. `end_frame` logs nothing. |
| Minimize and resize | Minimizing during a frame keeps the render size of 320 by 192 and skips presentation. Calls made while minimized wait briefly, read events and skip the body. FPS stays at the previous sample. `restored.bmp` matches the resized 400 by 240 reference. |
| Close and reopen | The query leaves the pending close request queued. The next scoped call processes it and leaves the window alive until the caller closes it. The reopened window starts with zero delta and FPS. `reopened.bmp` matches the original scene. |
| Timing | At an 8 FPS cap, the first update has zero delta and the next updates measure the interval between successive ready frames. Successful calls take at least 124 ms and FPS reaches a positive value no greater than 8. |
| Host poll states | A scoped host call fails before the first completed poll, during a poll and after reopening. Each rejection leaves the queued key for the host and keeps forwarded presses. A nested poll fails. Explicit frames still present and cancel. |
| Host snapshot | Two Space taps forwarded in one poll give both following draws `press_count == 2`. A key queued after `end_poll()` reaches neither draw. The host receives it once on the next poll, which clears the taps. An empty poll clears that press. |
| Host scope exits | The scope exit and recovery checks above repeat on a host window. |
| Host skips and close | A window minimized during or before a scoped call returns `.SKIPPED` without running a later body. The snapshot and queue stay intact. At least one of 20 skipped calls returns within 8 ms. A forwarded close returns `.CLOSED` and leaves the window alive. |
| Host pacing | After reopening, presented frames at an 8 FPS cap take at least 124 ms. |

Inspect the captures on each renderer, including the six in `host`. They
match the same RGB references as the ordinary window. Repeat with Vulkan
validation and the API dump layer, then with the Direct3D 12 debug layer.
R2b requires both diagnostics. Expect ten presentations and 22 draws from
the ordinary window, then eight presentations and 24 draws from the host
window. Keep the exact command, compiler and SDL versions, renderer, logs
and images. Record any unavailable diagnostic layer.
[Native diagnostics](renderers.md#inspect-diagnostics) · [R2 scope](release-2.md)

Use the `BEGIN` and `END` markers in the log to check native work.

- Each `abandoned frames` interval has zero acquire, draw, submit or present
  calls. The next frame on that window has one submission, one presentation
  and three draws. Require both results so that a broken trace cannot pass.
- The `skipped frames` interval and both `host skip` intervals have no
  acquire, draw, submit or present calls.
- Trace thread sleeps with a debugger breakpoint on `ntdll!NtDelayExecution`.
  `library skip at presentation` has one 16 ms sleep from `loop.exe` and
  `library skips at frame start` has four. The matching `host` intervals
  have no main-thread sleeps or timed waits.

For Direct3D 12, print from the submit, present and draw calls in a
disposable copy of the [device module](../../modules/mrknlib/d3d12/module.jai).

Run the existing explicit ownership and SDL forwarding checks on the same
builds. Keep their expected results and imagery.
[Frame ownership and recovery](frame-recovery.md) · [Ordinary and host input](input.md)
