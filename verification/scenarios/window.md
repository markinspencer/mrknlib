# Verify the window lifecycle on Windows

## Build and run the fixture

Use a connected Windows x64 desktop. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run these
commands from the project root in the same PowerShell session.

```powershell
jaic verification/fixtures/window.jai -import_dir modules -exe build/window.exe
if ($LASTEXITCODE -ne 0) { throw 'Window fixture build failed' }
.\build\window.exe
$LASTEXITCODE
```

Leave the two windows alone while the [fixture](../fixtures/window.jai) runs.
It finds each window by title and checks the process ID before sending Windows
messages. Each transition has a five-second timeout.

## Check the output

1. Expect a video initialization error naming `mrknlib-missing`. The fixture
   selects a missing driver in its own process, checks for zero sizes and a
   closed state, then clears the override and retries without calling cleanup.
2. Look for `opened` at 400 by 240. A second open must fail and leave the
   resizable window usable. Check for `resized` at 520 by 320. Each visible
   drawable must match the Windows client area in pixels.
3. Check for `minimized true` with the last logical size and the last drawable,
   although Windows reports a client area of 0 by 0. On restore, expect 520 by 320
   logical units and a drawable that matches the client area again.
4. Expect `closed` after the close request. The request must survive another
   poll. Explicit shutdown must destroy the native window and clear both
   sizes. A second shutdown must be safe.
5. Check for `reopened` at 360 by 200 in the same process. The second window
   must accept a close request while minimized. Expect a second `closed`,
   `PASS window lifecycle`, and exit code `0`.

A missing display, a timeout, or any `FAIL` leaves the check incomplete.
If SDL reports `No displays available`, reconnect to the Windows desktop
and rerun the fixture. An offscreen driver cannot verify native window events.

Record the revision, Windows build, display scale, tool versions, commands,
output, and exit codes. Keep logs in the [local run folder](../README.md#add-a-product-scenario).
The fixture closes its own windows. If it hangs, stop only this fixture process.

Use the [renderer information scenario](renderer-info.md) to compare the
window's current drawable with the renderer's swapchain extent during resize,
minimize and restore.

Use the [host-owned SDL check](input.md#check-host-owned-sdl) to verify
resize, minimize, restore, quit and reopen with the application reading SDL
and keeping its own audio and gamepad subsystems active.
