# Draw and present a frame

Use `draw_frame` for a game loop on the window's main thread. Write the loop
and pass a Jai `#code` block for one iteration. The block can read and change
the caller's local variables. This loop uses `open_window`.

```jai
m.set_target_fps(30);
x: float32 = 16;
while !m.window_should_close() {
    reset_temporary_storage();
    _, diagnostic := m.draw_frame(m.DARKBLUE, #code {
        if m.key_state(.ESCAPE).pressed break;
        x += cast(float32) (100 * m.frame_time());
        ok, error := m.draw_rectangle(x, 100, 32, 32, m.GOLD);
        if !ok return error;
    });
    if diagnostic return diagnostic;
}
```

This excerpt runs in a function that returns a string. It opens the window
before the loop and uses a deferred `close_window()` on exit.
[Complete introductory project](../../examples/external/loop/main.jai) · [First-use guide](../../verification/scenarios/first-use.md#run-your-first-loop)

`draw_frame(background: Color, body: Code) -> Loop_Frame_Status, string`
starts a frame, runs the block with current input and timing, and presents
when the block completes normally. Read and handle the returned diagnostic.
Use the status when your caller needs to track whether a frame presented.

The opener decides who reads SDL events. With `open_window`, each call polls
once before drawing. With `open_window_for_host_events`, your application
polls, and each call draws from the last completed poll without reading the
queue. [Host event guide](events.md)

| Status | Meaning |
| --- | --- |
| `.PRESENTED` | The block completed and the frame presented. |
| `.SKIPPED` | The drawable was unavailable before drawing or the renderer skipped presentation. With `open_window`, the call sleeps for 16 ms before returning. With host-managed events it returns without a delay and the host paces the retry. |
| `.CLOSED` | A window close request is pending. The caller still owns the open window. |
| `.FAILED` | The diagnostic explains the rejected call or the frame failure. |

Only failure has a diagnostic. While minimized or without a drawable extent,
the call skips the block. With `open_window` it still polls, and the next
ready frame sees its own snapshot. If updates must run while drawing is
skipped, poll in the host or use explicit polling and frame ownership below.
`window_should_close()` queries the close flag. It leaves event processing
to the next poll or automatic scoped call.

A call fails before polling if no window is open, a frame is active, or a
host-managed window has no completed poll. Inside the block, issue draw
calls and close any 3D view, target or effect you open. Caller defers inside the block run
as it exits. `break`, `continue` and `return` transfer control to the
surrounding Jai code and discard the frame. Keep the loop's temporary
storage policy in the caller and read diagnostics before resetting it.

## Recover in a drawing block

Return a failed draw's diagnostic from the function containing the block.
The scope discards earlier draws on that exit. The caller can read the
error and call the function again with corrected inputs.

```jai
draw_sprite_frame :: (sprite: m.Texture, scale: m.Vec2) -> string {
    _, diagnostic := m.draw_frame(m.DARKBLUE, #code {
        ok, error := m.draw_rectangle(4, 4, 16, 16, m.GOLD);
        if !ok return error;
        ok, error = m.draw_sprite(sprite, .{24, 16}, scale = scale);
        if !ok return error;
    });
    return diagnostic;
}
```

Try this with a live sprite and a scale of `.{0, 1}`. Expect the positive
scale diagnostic and the previously presented image. Call it again with
`.{1, 1}` and expect both the rectangle and the sprite.
[Scoped loop checks](../../verification/scenarios/loop.md)

## Own a frame explicitly

Use explicit ownership when you need updates independent of drawable frames
or decide when to present or cancel. It works with either window opener.

On the window's main thread, poll events before calling
`begin_frame(background: Color, rectangle_batch_limit: s32 = 0) -> Frame_Owner, string`.
Use the returned owner's `status` to choose what to do.

| Status | Meaning | Caller action |
| --- | --- | --- |
| `.READY` | The frame is open and the diagnostic is empty. | Queue draws. Finish with `end_frame(owner)` or `cancel_frame(owner)`. |
| `.SKIPPED` | The open window is minimized or has no drawable or logical extent. The diagnostic is empty. | Keep polling and try again on a later iteration. |
| `.FAILED` | The diagnostic explains why the frame could not begin. | Report or handle the diagnostic. |

Only a ready owner can finish its frame. Pass the owner back as returned.
Keep the value local to the calling iteration. Its generation is reserved
for ownership checks and stays distinct across close and reopen.
A nested begin fails and the first owner can still finish its frame.
Calling begin before opening a window or with a negative rectangle
batch limit returns `.FAILED` with a diagnostic.

`end_frame(owner: Frame_Owner) -> bool, string` consumes a current owner
once. It returns true after presentation, false with an empty string for
a skipped presentation, or false with a diagnostic on failure. Leaving a
3D view, target or effect open discards the frame and reports the missing
scope end. The next ready frame starts with window drawing, the default
effect and no 3D view.

`cancel_frame(owner: Frame_Owner) -> bool, string` consumes a current
owner and discards its queued draws even when a scope is open or the
window changed size. It submits and presents no work. It leaves earlier
submissions running and keeps the last submitted target contents. A
fresh target whose first write was discarded stays unreadable. Released
resources stay released and retire after any earlier GPU use.

With a default, skipped, failed, stale or consumed owner, either finish
call returns false with a diagnostic and preserves the current frame
and counters. Closing the window discards an unfinished frame and
resets the counters.

## Recover on an early return

Use one `defer` immediately after a ready begin. It discards pending draws
on any early return. After `end_frame(owner)` consumes the owner, the defer
has no effect. The caller can handle an error and begin again on the
same window.

```jai
draw_target_frame :: (target: m.Texture) -> bool, string {
    owner, error := m.begin_frame(.{17, 24, 39, 255});
    if owner.status != .READY return false, error;
    defer m.cancel_frame(owner);

    ok: bool;
    ok, error = m.begin_target(target, .{17, 83, 211, 255});
    if !ok return false, error;
    m.draw_rectangle(4, 4, 16, 16, .{240, 168, 96, 255});
    ok, error = m.end_target();
    if !ok return false, error;

    ok, error = m.draw_sprite(target, .{24, 16});
    if !ok return false, error;
    return m.end_frame(owner);
}
```

Return the error from the operation that failed. With explicit
cancellation, keep that message primary and include any cancellation
error as additional context. Frame ownership errors and scope begin and
end errors use fixed strings. Draw and presentation diagnostics can use
temporary storage. Read them before the next `reset_temporary_storage()`.
Use a persistent allocator with `copy_string(error)` to retain them past
the reset. See the [2D drawing scope rules](README.md#2d-drawing-scopes).

`frame_stats()` reports the most recently finished frame's counters.
Cancellation counts its `draw_rectangle()` calls, including clipped,
invalid and wrong-scope rectangles, and reports zero native draws.
A rejected owner or a skipped or failed begin preserves the prior
counters. A skipped or failed end with a current owner includes the
work done before it finished.

See the [recovery checks](../../verification/scenarios/frame-recovery.md)
for complete examples of cancellation, resize and resource retirement.
