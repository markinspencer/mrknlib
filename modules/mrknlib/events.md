# Share the SDL event queue with a host

When mrknlib reads events, call `open_window` and use [`draw_frame`](frames.md)
to poll automatically once per iteration. For [explicit ownership](frames.md#own-a-frame-explicitly),
call `poll_events()` yourself before drawing. Both forms use the mrknlib import.

If your application already reads SDL events, open the window with
`open_window_for_host_events`. The host stays the only reader of the queue
and draws with the same `draw_frame` block. The three calls of the poll have
their own module.

```jai
#import "mrknlib";
sdl_events :: #import "mrknlib/sdl_events";
```

Run these steps on the SDL main thread for each update.

1. Call `sdl_events.begin_poll()`.
2. Drain the SDL queue in order. Pass each event to
   `sdl_events.forward_event(*event)`. Your own code can use the same event.
   [SDL_PollEvent](https://wiki.libsdl.org/SDL3/SDL_PollEvent)
3. Call `sdl_events.end_poll()`, then apply the snapshot's actions once.
4. Call `draw_frame` as often as you need. Every draw before the next poll
   reads the same snapshot.

## Run the host example

The [host example](../../examples/external/host-events/main.jai) polls once
for every two frames. It starts its own SDL gamepad subsystem and reads the
mouse wheel itself. From the library root, with the [graphics tools](../../README.md#set-up-window-and-graphics-tools)
configured, build it in a separate project. Set `$backend = 'd3d12'` to
select Direct3D 12.

```powershell
$lib = $PWD.Path
$backend = 'vulkan'
$project = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("Host events " + [guid]::NewGuid()))
Copy-Item -LiteralPath "$lib/examples/external/host-events/main.jai" -Destination $project.FullName
Push-Location -LiteralPath $project.FullName
try {
    & "$lib/tools/build-project.ps1" -Source .\main.jai -Backend $backend
    .\build\main.exe
    if ($LASTEXITCODE) { throw 'Host event example failed' }
} finally {
    Pop-Location
}
```

| Control | Action |
| --- | --- |
| Space | Add one gold mark per tap. The tap after the twelfth mark clears the row. |
| Mouse wheel | Resize the moving blue square |
| Escape or close | Exit with code 0 |

Its `update` procedure polls and counts Space taps once. Its `draw`
procedure moves the square by `frame_time()` on each frame. The loop
connects them.

```jai
while true {
    reset_temporary_storage();
    update(*scene);
    if m.key_state(.ESCAPE).pressed return "";

    for 1..DRAWS_PER_POLL {
        status, diagnostic := draw(*scene);
        if status == .FAILED return diagnostic;
        if status == .CLOSED return "";
        if status == .SKIPPED {
            SDL.SDL_WaitEventTimeout(null, 16);
            break;
        }
    }
}
```

Count actions after `end_poll()`, outside the drawing block. A tap then
counts once whether the host draws twice, once or not at all.

In this mode `draw_frame` returns `.SKIPPED` without a delay, so the host
must wait before it tries again. `SDL_WaitEventTimeout(null, 16)` returns
when an event arrives or after about 16 ms. With a null event pointer it
leaves the event in the queue for the next poll.
[SDL_WaitEventTimeout](https://wiki.libsdl.org/SDL3/SDL_WaitEventTimeout)

## Polling and input state

- Start a poll even when the queue is empty. A successful `begin_poll()`
  clears `pressed`, `released`, `press_count`, key repeats, unread keys and
  characters, gamepad presses, pointer motion, wheel movement and dropped files
  once. A tap becomes a hold or ends, and a swipe ends. Held buttons and keys,
  gamepad axes, touch contacts, the last pointer coordinates and the
  [input settings](input.md#rules-for-every-call) carry into the new poll. The
  completed snapshot stays available through repeated reads and draws until the
  next poll.
- `draw_frame` needs a completed poll. Before the first `end_poll()` and
  during a poll it returns `.FAILED` with a diagnostic. The rejected call
  leaves the SDL queue, the snapshot and any current frame alone. Events
  queued after `end_poll()` wait for the next poll.
- Forward a close request to end drawing. The next `draw_frame` returns
  `.CLOSED` and skips its block. The window stays open until `close_window()`.
- Forward each event once, as you read it. Mrknlib borrows the event pointer
  through the call. Reuse the SDL event buffer after the call and your
  own processing. Copy any SDL event data you need beyond its SDL lifetime.
- Mrknlib updates its keyboard, text, mouse, wheel, dropped file,
  [gamepad](gamepads.md) and [touch](gestures.md) state and its close flag. The
  [input guide](input.md) lists the calls that read the first five. An event for
  another window leaves that state alone. `SDL_EVENT_QUIT` is a process-wide
  close request. Handle events for other windows in your host loop.
- Forward the gamepad added, removed and remapped events with the button and
  axis events. Mrknlib opens and closes its own reference to each pad, so your
  host can open the same pad for itself.
- Keep the timestamp of touch and mouse events. Gestures measure time with it.
- The three adapter calls return `false` for a closed or ordinary window.
  A nested `begin_poll()` returns `false` and preserves the active poll.
  `forward_event` and `end_poll()` require an active poll, and
  `forward_event(null)` returns `false`. A `true` result from `forward_event`
  also covers events that leave mrknlib state alone.
- Play [recorded events](recording.md) after `end_poll()`. They change the completed
  snapshot. `play_input_event` and `start_recording_input` are refused during a poll.
- Leave `poll_events()` out of the host loop. If called with a host-managed
  window, it returns without draining SDL or clearing the snapshot. Closing
  the window ends any active poll. A reopened window needs its own completed
  poll before `draw_frame`.
- [Explicit frames](frames.md#own-a-frame-explicitly) also work with
  host-managed events.

## SDL lifetime

The host owns SDL initialization for its own subsystems and calls `SDL_Quit()`
at shutdown. Open the mrknlib window after any SDL setup your host needs.
Mrknlib takes one SDL video reference and one SDL gamepad reference for its
window even if the host already started both. Explicitly call `close_window()`
before releasing your SDL subsystems or calling `SDL_Quit()`. In host mode
mrknlib closes its gamepads, releases its two references and leaves the host's
references with the host. This allows
closing and reopening the mrknlib window while the host's audio and gamepad
subsystems stay active. [SDL_Init](https://wiki.libsdl.org/SDL3/SDL_Init)

Run the [input and host-event fixtures](../../verification/scenarios/input.md)
and the [scoped loop checks](../../verification/scenarios/loop.md) for both
renderers on Windows.
