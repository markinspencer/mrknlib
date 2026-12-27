# Verify keyboard and pointer input on Windows

## Run the fixture

Use a connected Windows x64 desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run these
commands from the project root in the same PowerShell session.

```powershell
jaic verification/fixtures/input.jai -import_dir modules -exe build/input.exe
if ($LASTEXITCODE -ne 0) { throw 'Input fixture build failed' }
.\build\input.exe
$LASTEXITCODE
```

The [fixture](../fixtures/input.jai) resizes its own window and checks the
[public input queries](../../modules/mrknlib/README.md#input). Its SDL filter
excludes live keyboard, pointer, and focus events from the fixture queue.
It adds scripted events directly with `SDL_PeepEvents` so the normal
`poll_input_events()` loop processes them without interference from the desktop.

Run the same executable with `--host-events` to replay the same events through
the host-owned queue reader. Expect identical output for both modes. To run
both checks on Direct3D 12, append `- mrkn_backend=d3d12` to the build command.
Use the default build or `- mrkn_backend=vulkan` for Vulkan.

## Check the output

1. Look for `ready windows`, the SDL version, and the display scale.
   A missing display or a different video driver leaves this check incomplete.
2. Check that Escape stays up before the first poll. Both reads of the next
   snapshot must show `press_count 1` and `pressed true`. The repeat and
   held frames must show only `held true` with zero presses. Expect one
   release, then an idle frame.
3. Check that the Escape tap reports one press and a release with
   `held false`. Escape must leave the window open.
4. Check the four clicks at 400 by 240 logical units. Expect X values of
   1 and 398 and Y values of 1 and 238. After resizing to 520 by 320,
   expect X values of 1 and 518 and Y values of 1 and 318. Each click
   must produce both transitions once. The right button stays idle.
5. Check `Escape taps` and `left taps`. The fixture queues two complete
   taps per control before one poll, then three before the next. Expect
   `press_count 2`, then `press_count 3`, with `pressed true held false released true`.
   Reading the same snapshot again must preserve the count. Events for a
   different window must leave both counts at zero and the pointer at (120, 90).
6. Check that two downs without an intervening release count as one press
   per control. Another down in the next poll must leave each control held
   with zero new presses. Look for `pointer 42.5 83.25` while the left button
   stays down.
7. Focus loss must release Escape and the left button without adding presses.
   A and the right button went down earlier in that poll. Expect one press
   and a release for each. A late Escape repeat or left button release must
   leave those controls idle.
8. Check that A and the right button work after focus returns. Closing the
   window must clear both states and reset the pointer. Expect `PASS input`
   and exit code `0`.

Use the [pointer example](pointer.md#check-clicks-between-polls) to check
the rendered color after several clicks in a single poll.

Record the revision, Windows build, tool versions, commands, output, and exit
codes in the [local run folder](../README.md#add-a-product-scenario). A
`FAIL` line identifies a failed check. The fixture closes its own window.
If it hangs, stop only this fixture process.

## Check host-owned SDL

The [host events fixture](../fixtures/host_events.jai) exercises the
[SDL host event loop](../../modules/mrknlib/events.md). The [loop fixture](loop.md)
covers scoped drawing from host polls. Use the same Windows
desktop and build setup. The disk audio driver gives the fixture a host-owned
audio device and writes to the local run directory.

```powershell
New-Item -ItemType Directory -Path verification/runs -Force | Out-Null
$run = New-Item -ItemType Directory -Path ("verification/runs/host-events-" + [guid]::NewGuid().ToString("N"))
$previousDriver = $env:SDL_AUDIO_DRIVER
$previousOutput = $env:SDL_AUDIO_DISK_OUTPUT_FILE
try {
    $env:SDL_AUDIO_DRIVER = 'disk'
    foreach ($backend in 'vulkan', 'd3d12') {
        $env:SDL_AUDIO_DISK_OUTPUT_FILE = Join-Path $run.FullName "audio-$backend.raw"
        $exe = "build/host-events-$backend.exe"
        jaic verification/fixtures/host_events.jai -import_dir modules -exe $exe - "mrkn_backend=$backend"
        if ($LASTEXITCODE -ne 0) { throw "Host event fixture build failed for $backend" }
        & "./$exe" 2>&1 | Tee-Object (Join-Path $run.FullName "host-events-$backend.log")
        if ($LASTEXITCODE -ne 0) { throw "Host event fixture failed for $backend" }
    }
} finally {
    $env:SDL_AUDIO_DRIVER = $previousDriver
    $env:SDL_AUDIO_DISK_OUTPUT_FILE = $previousOutput
}
```

1. Expect a startup error for the missing video driver. Audio and gamepad stay
   initialized through the failure and throughout the successful window opens
   and closes. The fixture opens and checks the same disk audio device on both
   sides of window cleanup. SDL logs its disk driver banner as an error-level
   message even on a successful run.
2. Look for seven scripted events received once in queue order. The host
   checks the wheel and relative-motion payloads and the gamepad add, button
   and remove IDs. Mrknlib reports the A key and the absolute pointer position.
   It also logs that it could not open gamepad 301, because no such device exists.
3. Expect the unrelated window's close and a close for the former mrknlib window
   to leave the current window open. The active window's own close request and
   SDL quit each set the close flag. Explicit cleanup destroys only the
   mrknlib window. Calling the ordinary poller during a host poll leaves
   the queue and snapshot alone.
4. Check 400 by 240 on reopen and 520 by 320 after resize. Minimize keeps
   520 by 320 logical units and the drawable size from before. Restore reports
   the same size. The host sees each corresponding native event.
   Expect `PASS host SDL event stream and lifetime` and exit code `0`.

The fixture injects input, controller and close events. Resize, minimize and
restore are native window operations. Physical controllers, mouse hardware and
audible playback need a separate run.
