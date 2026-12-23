# Share the SDL event queue with a host

When mrknlib reads events, call `open_window` and use [`draw_frame`](frames.md)
to poll automatically once per iteration. For [explicit ownership](frames.md#own-a-frame-explicitly),
call `poll_events()` yourself before drawing. Both forms use the mrknlib import.

If your application already reads SDL events, open the window with
`open_window_for_host_events`. On the SDL main thread, start one
`sdl_events.begin_poll()` per update, drain the SDL queue in order and
pass each event to `sdl_events.forward_event(*event)`. Finish the update
with `sdl_events.end_poll()` before reading the snapshot for that update.
The same SDL event remains available to your host code. [SDL_PollEvent](https://wiki.libsdl.org/SDL3/SDL_PollEvent)

```jai
#import "Basic";
m :: #import "mrknlib";
SDL :: #import "Extensions/SDL3";

main :: () {
    SDL.SDL_SetMainReady();
    if !SDL.SDL_Init(.GAMEPAD) {
        print("Gamepad startup failed (%).\n", to_string(SDL.SDL_GetError()));
        return;
    }
    defer SDL.SDL_Quit();

    ok, error := m.open_window_for_host_events("Host event loop", 640, 360);
    if !ok {
        print("%\n", error);
        return;
    }
    defer m.close_window();

    while !m.window_should_close() {
        reset_temporary_storage();
        if !m.sdl_events.begin_poll() return;

        event: SDL.SDL_Event;
        while SDL.SDL_PollEvent(*event) {
            if !m.sdl_events.forward_event(*event) return;
            if event.type == SDL.SDL_EVENT_MOUSE_WHEEL {
                print("Wheel % %\n", event.wheel.x, event.wheel.y);
            }
        }

        if !m.sdl_events.end_poll() return;
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;
        sleep_milliseconds(1);
    }
}
```

## Polling and input state

- Start a poll even when the queue is empty. A successful `begin_poll()`
  clears `pressed`, `released` and `press_count` once. Held buttons and keys
  and the last pointer coordinates carry into the new poll. The completed
  snapshot stays available through repeated reads until the next poll.
- Forward each event once, as you read it. Mrknlib borrows the event pointer
  through the call. Reuse the SDL event buffer after the call and your
  own processing. Copy any SDL event data you need beyond its SDL lifetime.
- Mrknlib updates its keyboard and mouse-button state, absolute pointer
  position and close flag. An event for another window leaves that state alone.
  `SDL_EVENT_QUIT` is a process-wide close request. Handle wheel and relative
  motion, controller events and events for other windows in your host loop.
- The three adapter calls return `false` for a closed or ordinary window.
  A nested `begin_poll()` returns `false` and preserves the active poll.
  `forward_event` and `end_poll()` require an active poll, and
  `forward_event(null)` returns `false`. A `true` result from `forward_event`
  also covers events that leave mrknlib state alone.
- Leave `poll_events()` out of the host loop. If called with a host-managed
  window, it returns without draining SDL or clearing the snapshot. Closing
  the window ends any active poll. A reopened window needs its own `begin_poll()`.

## SDL lifetime

The host owns SDL initialization for its own subsystems and calls `SDL_Quit()`
at shutdown. Open the mrknlib window after any SDL setup your host needs.
Mrknlib takes one SDL video reference for its window even if the host already
has video initialized. Explicitly call `close_window()` before releasing your
SDL subsystems or calling `SDL_Quit()`. In host mode mrknlib releases its
video reference and leaves the host's references with the host. This allows
closing and reopening the mrknlib window while the host's audio and gamepad
subsystems stay active. [SDL_Init](https://wiki.libsdl.org/SDL3/SDL_Init)

Run the [input and host-event fixtures](../../verification/scenarios/input.md)
for both renderers on Windows.
