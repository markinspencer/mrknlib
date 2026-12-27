# Cameras, picking and camera movement

A 2D camera moves, turns and zooms everything you draw inside
`begin_mode_2d`. A [3D camera](#3d-camera) shows a world with depth, tells you what
the mouse points at and moves with the keyboard, the mouse and a gamepad.

## 2D camera

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "A camera that follows the player");
    defer close_window();
    set_target_fps(60);

    player := Vector2.{100, 100};
    camera := Camera2D.{offset = .{400, 225}, zoom = 2};
    while !window_should_close() {
        if is_key_down(.RIGHT) player.x += 200 * get_frame_time();
        if is_key_down(.LEFT)  player.x -= 200 * get_frame_time();
        camera.target = player;

        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_2d(camera);
        draw_rectangle(0, 120, 1000, 20, DARKGREEN);
        draw_circle(player, 20, MAROON);
        draw_text("Start", 0, 90, 20, DARKGRAY);
        end_mode_2d();
        draw_text("Score 0", 10, 10, 20, BLACK);
        end_drawing();
        reset_temporary_storage();
    }
}
```

The player stays in the middle of the window and the world moves past. The score
is drawn after `end_mode_2d`, so it stays in its corner.

| Field | Meaning | Default |
| --- | --- | --- |
| `target` | The point in the world that the camera looks at | (0, 0) |
| `offset` | Where that point appears in the window, from the top left corner | (0, 0) |
| `rotation` | Turns the world clockwise, in degrees | 0 |
| `zoom` | Size of the world. 2 draws everything twice as large. | 1 |

```text
screen = rotate(world - target) * zoom + offset
```

| Call | What it does |
| --- | --- |
| `begin_mode_2d(camera)` | Draws through the camera from now on: rectangles, lines, circles, textures and text. |
| `end_mode_2d()` | Draws without a camera again. |
| `get_world_to_screen_2d(position, camera)` | The place in the window where a point of the world appears. |
| `get_screen_to_world_2d(position, camera)` | The point of the world at a place in the window. |
| `get_camera_matrix_2d(camera)` | The same as a `Matrix`, then `ok`. |

Widths and radii grow with the zoom. As in raylib, `draw_line` without `thick`
and `draw_circle_lines` without `thick` stay one unit wide.

To find what the mouse points at, turn its position into a point of the world:

```jai
pointer := get_screen_to_world_2d(get_mouse_position(), camera);
if check_collision_point_rec(pointer, enemy) draw_text("Enemy", 10, 40, 20, RED);
```

The camera does not move `clear_background` or a
[clip](drawing-modes.md#draw-inside-a-rectangle).

A render texture starts without a camera. After `end_texture_mode` the camera
from before is active again. A camera inside a render texture works in its
pixels.

### Errors

`begin_mode_2d` and `end_mode_2d` return `ok, error`. After an error the camera
stays as it was.

| Error | What to do |
| --- | --- |
| `Call begin_drawing() before begin_mode_2d().` | Start a frame first. |
| `Call end_mode_2d() before starting another camera.` | Only one camera is active at a time. |
| `The offset, target, rotation and zoom of a camera must be finite.` | One of them is infinite or not a number, often after a division by zero. |
| `Call begin_mode_2d() before end_mode_2d().` | There is no active camera. |
| `Call end_mode_2d() before end_texture_mode().`, `Call end_mode_2d() before begin_mode_3d().` | End the camera first. |
| `Frame discarded. Call end_mode_2d() before the frame ends.` | `end_drawing` shows nothing, because `end_mode_2d` is missing. This error is also printed once. |

With a zoom of 0 nothing appears. The two position calls return (0, 0) when the
result is not a finite number, for example `get_screen_to_world_2d` with a zoom
of 0. The matrix call returns the identity matrix and `false`.

## 3D camera

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "A camera in a 3D world");
    defer close_window();
    set_target_fps(60);
    disable_cursor();

    camera := Camera3D.{position = .{0, 2, 4}, target = .{0, 2, 0}, fovy = 60};
    while !window_should_close() {
        update_camera(*camera, .FIRST_PERSON);

        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_3d(camera);
        draw_triangle_3d(.{-1, 1, 0}, .{1, 1, 0}, .{0, 3, 0}, MAROON);
        end_mode_3d();

        place, in_front := get_world_to_screen(.{0, 3.2, 0}, camera);
        if in_front draw_text("Tree", xx place.x, xx place.y, 20, DARKGREEN);
        end_drawing();
        reset_temporary_storage();
    }
}
```

W, A, S, D and the mouse move you around the triangle. The label is drawn after
`end_mode_3d` and stays above it.

| Field | Meaning | Default |
| --- | --- | --- |
| `position` | Where the camera is | (0, 0, 0) |
| `target` | The point it looks at | (0, 0, 0) |
| `up` | Which way is up in the picture | (0, 1, 0) |
| `fovy` | Perspective: the vertical angle of view in degrees. Orthographic: the height of the view in units of the world. | 45 |
| `projection` | `.PERSPECTIVE` or `.ORTHOGRAPHIC` | `.PERSPECTIVE` |

Set `position` or `target`. A camera that looks at its own position shows
nothing, and `begin_mode_3d` returns an error. `Camera` is a second name for
`Camera3D`, as in raylib.

With `.PERSPECTIVE` far things are smaller. With `.ORTHOGRAPHIC` everything keeps
its size at any distance, as in a plan or an isometric game. `fovy = 10` then
shows 10 units from the bottom to the top of the picture.

What you can draw between `begin_mode_3d` and `end_mode_3d` is in the
[3D guide](3d.md).

### Near and far

A camera shows what is between 0.05 and 4000 units in front of it. Change that
with `set_clip_planes`:

```jai
set_clip_planes(1, 20000);
```

The planes hold for every camera until the next call. Every new window starts with
0.05 and 4000 again, so call `set_clip_planes` after `init_window`. Closing the
window sets them back too. An `init_window` that fails leaves them alone. A view
that has begun keeps the planes it started with. raylib's name is
`rlSetClipPlanes`.

Keep `near` as large as your scene allows. With a very small `near` and a large
`far`, surfaces that are close together flicker in the distance.

### From the world to the window and back

| Call | Result |
| --- | --- |
| `get_world_to_screen(position, camera)` | The place in the window where a point of the world appears, then `in_front` |
| `get_world_to_screen(position, camera, width, height)` | The same in a picture of this size, such as a render texture |
| `get_screen_to_world_ray(position, camera)` | A `Ray` that starts at the camera and goes through a place in the window, then `ok` |
| `get_screen_to_world_ray(position, camera, width, height)` | The same in a picture of this size |
| `get_camera_matrix(camera)` | The view as a `Matrix`, then `ok` |
| `get_camera_view_matrix(*camera)` | The same |
| `get_camera_projection_matrix(*camera, aspect)` | The projection as a `Matrix`, then `ok`. `aspect` is width divided by height. |

Find what the mouse points at with a ray:

```jai
ray, ok := get_screen_to_world_ray(get_mouse_position(), camera);
if ok print("% %\n", ray.position, ray.direction);
```

`ray.direction` has length 1, so `ray.position + ray.direction * distance` is the
point at that distance. The ray of an orthographic camera starts on the near
plane, right behind the place in the window.

`in_front` is false for a point behind the camera and for a point level with it. Do
not draw a label there. A point beside the window or beyond the near and far plane
still has a place, and `in_front` is true. The place without `in_front` depends on
the projection:

| Point | `.PERSPECTIVE` | `.ORTHOGRAPHIC` |
| --- | --- | --- |
| Level with the camera | (0, 0) | The same place as in front of it |
| Behind the camera | The mirrored place, as in raylib | The same place as in front of it |

The forms with a size work without a window.

## Move the camera with keyboard, mouse and gamepad

```jai
update_camera(*camera, .FREE);
```

Call it once per frame. It uses `get_frame_time()`, so the camera moves at the
same speed at any frame rate. Call `disable_cursor()` first, so that the pointer
cannot leave the window.

| Input | Effect | `.FREE` | `.FIRST_PERSON` | `.THIRD_PERSON` | `.ORBITAL` |
| --- | --- | --- | --- | --- | --- |
| W, S, A, D | 5.4 units per second | Along the view | Along the ground | Along the ground | |
| Space, left Ctrl | 5.4 units per second along `up` | Yes | | | |
| Arrow keys | Look, 0.03 radians per second | In place | In place | Around the target | |
| Q, E | Lean left or right, 0.03 radians per second | Yes | Yes | Yes | |
| Left stick of gamepad 0 | 5.4 units per second once pushed past 0.25 | Along the view | Along the ground | Along the ground | |
| Mouse | Look, 0.003 radians per unit | In place | In place | Around the target | |
| Right stick of gamepad 0 | Look, up to 0.006 radians per call | In place | In place | Around the target | |
| Middle button and mouse | Move sideways, 2 units per second | Yes | Looks | Looks | |
| Wheel | 1 unit per step, up is closer | Yes | | Yes | Yes |
| Keypad plus, minus | 2 units closer or away per press | Yes | | Yes | Yes |
| None | Circles the target at 0.5 radians per second | | | | Yes |

`.CUSTOM` changes nothing. Use it when you move the camera yourself.

As in raylib, the mouse and the right stick do not depend on the frame time. The
right stick turns faster at a higher frame rate. `set_mouse_scale` does not change
the speed of the mouse here. W and the left stick together move at twice the speed.

## Move the camera yourself

```jai
step := 3 * get_frame_time();
update_camera(*camera, .{step, 0, 0}, .{45 * get_frame_time(), 0, 0}, 0);
```

This form is raylib's `UpdateCameraPro`. The camera above walks forward and turns
right by 45 degrees per second.

| Argument | A positive amount |
| --- | --- |
| `movement.x` | Moves forward along the ground |
| `movement.y` | Moves right along the ground |
| `movement.z` | Moves along `up` |
| `rotation.x` | Turns right, in degrees |
| `rotation.y` | Looks down, in degrees |
| `rotation.z` | Leans right, in degrees |
| `zoom` | Moves away from the target. A negative amount moves closer. |

The turns come first, in the order y, x, z. Then come the movements and the zoom.

There is also one call for each step. **Their angles are in radians**, as in
raylib. Multiply degrees by `DEG2RAD`.

| Call | What it does |
| --- | --- |
| `camera_move_forward(*camera, distance, move_in_world_plane)` | Moves along the view, or along the ground with `true` |
| `camera_move_right(*camera, distance, move_in_world_plane)` | Moves to the right, along the ground with `true` |
| `camera_move_up(*camera, distance)` | Moves along `up` |
| `camera_move_to_target(*camera, delta)` | Changes the distance to the target. A negative amount moves closer. |
| `camera_yaw(*camera, angle, rotate_around_target)` | Turns left. With `true` the camera circles the target. |
| `camera_pitch(*camera, angle, lock_view, rotate_around_target, rotate_up)` | Looks up. `lock_view` stops before straight up and straight down. `rotate_up` turns `up` with the view. |
| `camera_roll(*camera, angle)` | Leans right |
| `get_camera_forward(*camera)`, `get_camera_right(*camera)`, `get_camera_up(*camera)` | The three directions of the camera, each with length 1 |

The ground ignores one coordinate. It is Z if `up` leans mostly toward Z, X if it
leans mostly toward X, and otherwise Y. Looking down does not make a step along
the ground shorter.

A camera never moves onto its target or past it. If a step would leave a distance
of zero or less, the camera stops 0.001 in front of the target. It can still get
closer than that with small steps.

## Errors of the 3D camera

`begin_mode_3d` and `set_clip_planes` return `ok, error`:

| Error | What to do |
| --- | --- |
| `Camera position and target must differ.` | Set `position` or `target`. |
| `Camera up must be nonzero and not parallel to the viewing direction.` | The camera looks straight along `up`. Choose another `up`, for example (0, 0, -1) for a view from above. |
| `Camera position, target and up must be finite.` | A number is infinite or not a number, often after a division by zero. |
| `fovy of a perspective camera must be between 0 and 180 degrees.` | Both ends are not allowed. |
| `fovy of an orthographic camera must be finite and above 0.` | It is the height of the view. |
| `Use the values of CameraProjection.` | `projection` holds another number. |
| `The clip planes must be finite and satisfy 0 < near < far.` | The planes stay as they were. |

The [3D guide](3d.md#errors-of-a-view) lists the errors about the order of calls.

For a camera that `begin_mode_3d` refuses, the other calls return `false` with
(0, 0), a `Ray` of zeros or the identity matrix. So do a width or height of 0 and
a place that is not a finite number. `get_camera_projection_matrix` looks only at
`fovy`, `projection` and `aspect`.

`update_camera` and the steps return nothing. They leave the camera as it was if
it has no view, if an amount is not a finite number, or if the result would have
no view.

## Differences from raylib

- raylib starts a second 2D camera while one is active and accepts infinite
  values. `GetScreenToWorld2D` returns NaN for a zoom of 0.
- raylib accepts every 3D camera and size, and gives matrices of zeros or NaN for
  a camera without a view.
- `GetWorldToScreen` does not tell you that a point is behind the camera. For a
  point level with a perspective camera, raylib gives infinity.
- The calculation here is more exact far away from the origin. raylib can be off by
  half a pixel a million units away.
- `GetCameraProjectionMatrix` of raylib always uses 0.05 and 4000. Here it follows
  `set_clip_planes`.
- raylib compares `up` with 0.7071 without scaling it to length 1. With an `up`
  of (0, 0, 0.5) it treats Y as height.
- raylib can zoom onto the target and lose the view for good.

## raylib to Jai

| raylib | Jai |
| --- | --- |
| `GetWorldToScreen`, `GetWorldToScreenEx` | `get_world_to_screen` |
| `GetScreenToWorldRay`, `GetScreenToWorldRayEx`, `GetMouseRay` | `get_screen_to_world_ray` |
| `UpdateCamera`, `UpdateCameraPro` | `update_camera` |
| `CAMERA_FIRST_PERSON` and the other modes | `.FIRST_PERSON` and so on |
| `CAMERA_PERSPECTIVE`, `CAMERA_ORTHOGRAPHIC` | `.PERSPECTIVE`, `.ORTHOGRAPHIC` |
| `CameraYaw`, `GetCameraForward` and the others | `camera_yaw`, `get_camera_forward` and so on |

The [camera math scenario](../../verification/scenarios/camera-math.md) and the
[camera view scenario](../../verification/scenarios/camera-views.md) describe the
checks.
