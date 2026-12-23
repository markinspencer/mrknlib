# Own a frame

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
