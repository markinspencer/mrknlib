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
`poll_events()` loop processes them without interference from the desktop.

## Check the output

1. Look for `ready windows`, the SDL version, and the display scale.
   A missing display or a different video driver leaves this check incomplete.
2. Check that Escape stays up before the first poll. The press must appear
   on both reads of the next snapshot. The repeat and held frames must
   show only `held true`. Expect one release, then an idle frame.
3. Check that the Escape tap reports both a press and a release with
   `held false`. Escape must leave the window open.
4. Check the four clicks at 400 by 240 logical units. Expect X values of
   1 and 398 and Y values of 1 and 238. After resizing to 520 by 320,
   expect X values of 1 and 518 and Y values of 1 and 318. Each click
   must produce both transitions once. The right button stays idle.
5. Look for `pointer 42.5 83.25` while the left button stays down. Focus loss
   must release the left button and Escape. A late repeat or button release
   must leave both idle.
6. Check that A and the right button work after focus returns. Closing the
   window must clear both states and reset the pointer. Expect `PASS input`
   and exit code `0`.

Record the revision, Windows build, tool versions, commands, output, and exit
codes in the [local run folder](../README.md#add-a-product-scenario). A
`FAIL` line identifies a failed check. The fixture closes its own window.
If it hangs, stop only this fixture process.
