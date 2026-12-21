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
