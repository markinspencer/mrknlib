# Other frame loops

Most games draw between `begin_drawing()` and `end_drawing()`, as on the
[start page](README.md#your-first-program). This page has more ways.
`draw_frame` and `begin_frame` read events and time in the same way.

| Way | Use it when |
| --- | --- |
| `begin_drawing`, `end_drawing` | This is the normal way. |
| [`draw_frame`](#draw-a-frame-with-a-block) | An error in the middle must stop the frame. |
| [`begin_frame`, `end_frame`](#own-a-frame-explicitly) | You decide yourself when a frame is shown or thrown away. |
| [`swap_screen_buffer`](#show-a-picture-in-the-middle-of-a-frame) | The player must see a picture before the frame is over. |
| [`CUSTOM_FRAME_CONTROL`](#control-every-step-yourself) | Your program itself shows the picture, waits and reads the events. |

## Draw a frame with a block

`draw_frame` takes the background color and a block of code. It reads the
events, runs the block and shows the frame.

```jai
#import "Basic";
#import "mrknlib";

run :: () -> string {
    ok, error := init_window(400, 240, "A frame in a block");
    if !ok return error;
    defer close_window();
    set_target_fps(60);

    x: float32 = 16;
    while !window_should_close() {
        reset_temporary_storage();
        _, frame_error := draw_frame(DARKBLUE, #code {
            if is_key_pressed(.SPACE) x = 16;
            x += 100 * get_frame_time();
            drawn, reason := draw_rectangle(.{x, 100, 32, 32}, GOLD);
            if !drawn return reason;
        });
        if frame_error return frame_error;
    }
    return "";
}

main :: () {
    error := run();
    if error print("%\n", error);
}
```

The block can use the variables around it. `break`, `continue` and `return` work
as usual and throw the frame away. The window then keeps its last picture. Read
an error before you reset temporary storage.

`draw_frame(background, body)` returns a `LoopFrameStatus` and an error.

| Status | Meaning |
| --- | --- |
| `.PRESENTED` | The frame is on the screen. |
| `.SKIPPED` | The window showed nothing, and that is no error. The call waited 16 ms, unless your program reads the SDL events itself. |
| `.CLOSED` | The player wants to close the window. It stays open until `close_window()`. |
| `.FAILED` | The error says why. |

While the window is minimized, the block does not run. With Vulkan the window can miss
a frame while its size changes.

Only `.FAILED` comes with an error. It fails without reading events if no window
is open or another frame has begun. In the block, end every camera, clip, blend
mode, render texture and 3D view that you begin.

If your game must go on while the window is minimized, use an explicit frame. If
your program reads the SDL events itself, `draw_frame` leaves them alone and
does not wait. See [host events](events.md).

The [loop example](../../examples/external/loop/main.jai) is a complete project.

### Go on after an error

Put the frame into a procedure and return the error of the call that failed. The
frame is thrown away, and you can try again with better values.

```jai
draw_player :: (player: Texture2D) -> string {
    _, error := draw_frame(DARKBLUE, #code {
        draw_rectangle(4, 4, 16, 16, GOLD);
        ok, reason := draw_texture(player, 24, 16);
        if !ok return reason;
    });
    return error;
}
```

With an unloaded texture this returns the reason, and neither the rectangle nor
the texture appears. The next call with a loaded texture shows both.

## Own a frame explicitly

1. Call `poll_input_events()` once in every pass.
2. Call `begin_frame(background)`. It returns an owner and an error.
3. Draw if `owner.status` is `.READY`.
4. Call `end_frame(owner)` to show the frame or `cancel_frame(owner)` to throw
   it away.

```jai
draw_preview :: (target: RenderTexture2D) -> string {
    owner, error := begin_frame(BLACK);
    if owner.status != .READY return error;
    defer cancel_frame(owner);

    ok: bool;
    ok, error = begin_texture_mode(target);
    if !ok return error;
    clear_background(SKYBLUE);
    draw_rectangle(4, 4, 16, 16, GOLD);
    end_texture_mode();

    ok, error = draw_texture(target.texture, 24, 16);
    if !ok return error;
    ok, error = end_frame(owner);
    return error;
}
```

The `defer` throws the frame away on every early return. After `end_frame` it
does nothing.

| Status of the owner | Meaning |
| --- | --- |
| `.READY` | Draw and end the frame. |
| `.SKIPPED` | The window is minimized. There is no error. Try again in the next pass. |
| `.FAILED` | The error says why the frame could not begin. |

`end_frame(owner)` returns `ok, error, presented`. `presented` is false without
an error when the window is minimized.
If a camera, clip, blend mode, render texture or 3D view is still open, the frame is
thrown away and the error names the missing call. The next frame starts without any
of them.

`cancel_frame(owner)` returns `ok, error`. Nothing is drawn, and a render texture
keeps the picture from before. One exception: a successful `update_texture`,
`gen_texture_mipmaps` or `load_image_from_texture` during the frame can carry out
the drawings into render textures so far. Those stay.

An owner works once. `end_frame` and `cancel_frame` return an error for an owner
that is not ready, is already used or belongs to another frame. The current
frame goes on. Closing the window ends an open frame.

`begin_frame(background, rectangle_batch_limit = 1)` gives every rectangle its
own draw command. Use it only to measure.

## Show a picture in the middle of a frame

`swap_screen_buffer()` shows at once what you have drawn since `begin_drawing`. Most games
never need it, because `end_drawing` shows the picture. It helps when something in the frame
takes long and the player must see why:

```jai
draw_level :: (level: *Level) {
    begin_drawing();
    if !level.ready {
        clear_background(BLACK);
        draw_text("Building the level", 40, 40, 40, GOLD);
        swap_screen_buffer();
        build(level);
    }
    clear_background(SKYBLUE);
    draw(level);
    end_drawing();
}
```

- After the call the frame goes on with an empty black picture. Draw everything again that
  the next picture needs.
- Open modes stay open: cameras, 3D views, clips, blend modes, shaders and both eyes.
- If you drew nothing since the last picture, the window keeps it. `end_drawing` then shows
  nothing new either.
- The call reads no events and does not wait for the limit of `set_target_fps`.
- It waits for the monitor like `end_drawing`, unless `.VSYNC_HINT` is off. So every
  picture takes its time: at 60 Hz a pass with one more picture takes 33 instead of 17
  milliseconds, and `get_frame_time` contains both.
- Between `begin_texture_mode` and `end_texture_mode` and in a frame of `draw_frame` or
  `begin_frame` it returns an error and shows nothing. Outside of a frame it does nothing.

raylib shows only the drawings that it has already sent to the graphics card, so a picture in
the middle of a frame is often incomplete there. Afterwards it draws over an older picture.

## Control every step yourself

`end_drawing` does four things: it shows the picture, waits for the frame limit, measures the
time and reads the events. A program that wants to do this itself imports the module with a
switch:

```jai
#import "Basic";
#import "mrknlib"()(CUSTOM_FRAME_CONTROL = true);

main :: () {
    init_window(800, 450, "Every step myself");
    defer close_window();

    before := get_time();
    seconds: float64;
    x: float64;
    while !window_should_close() {
        poll_input_events();
        if !is_key_down(.SPACE) x += 200 * seconds;
        if x > get_screen_width() x = 0;

        begin_drawing();
        clear_background(RAYWHITE);
        draw_circle(cast(s32) x, 200, 50, RED);
        draw_text("Hold SPACE to stop", 20, 20, 20, DARKGRAY);
        end_drawing();

        swap_screen_buffer();

        wait_time(1.0 / 60 - (get_time() - before));
        now := get_time();
        seconds = now - before;
        before = now;
    }
}
```

| Step | Without the switch | With the switch |
| --- | --- | --- |
| Show the picture | `end_drawing()` | `swap_screen_buffer()` |
| Wait for the next frame | `set_target_fps(60)` and `end_drawing()` | `wait_time(seconds)`. `set_target_fps` has no effect. |
| Time of the last frame | `get_frame_time()`, `get_fps()` | Subtract two readings of `get_time()`. The two calls return 0. |
| Read keys, mouse and window | `end_drawing()` | `poll_input_events()` |

- Call `poll_input_events` once in every pass. Without it Windows thinks that the program hangs.
  While the window is minimized the call waits, unless `.WINDOW_ALWAYS_RUN` is set.
- Drawings of several frames add up until `swap_screen_buffer` shows them. If you never call it,
  the window stays empty and the memory grows.
- `take_screenshot` saves the picture that the window shows, so call it after `swap_screen_buffer`.
- `update_camera` and `draw_fps` use `get_frame_time`. With the switch the keys do not move the
  camera. Take the [form with your own numbers](cameras.md#move-the-camera-yourself).
- `draw_frame` and `begin_frame` work as without the switch.

All files of a program must import mrknlib in the same way. Otherwise Jai makes two libraries out
of it, and the types and the window of one are unknown to the other.

raylib needs a build of its own with `SUPPORT_CUSTOM_FRAME_CONTROL` for this.

## Frame statistics

`frame_stats()` describes the last frame that ended. `rectangle_calls` counts the
rectangles you asked for. `native_draws` counts the draw commands, 0 after
`cancel_frame`.

See the [loop checks](../../verification/scenarios/loop.md), the
[recovery checks](../../verification/scenarios/frame-recovery.md) and the
[checks for pictures in a frame](../../verification/scenarios/frame-control.md).
