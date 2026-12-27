# Cameras, picking and camera movement

A 2D camera moves, turns and zooms everything you draw inside
`begin_mode_2d`. The 3D calls build picking rays and move a 3D camera.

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
| `Call end_mode_2d() before end_texture_mode().`, `Call end_mode_2d() before begin_3d().` | End the camera first. |
| `Frame discarded. Call end_mode_2d() before the frame ends.` | `end_drawing` shows nothing, because `end_mode_2d` is missing. This error is also printed once. |

With a zoom of 0 nothing appears. The two position calls return (0, 0) when the
result is not a finite number, for example `get_screen_to_world_2d` with a zoom
of 0. The matrix call returns the identity matrix and `false`.

## Viewport size of the 3D calls

The 3D conversions take the size of the viewport and work without a window.
For the window, use its current size:

```jai
window_viewport :: () -> Vector2 {
    return .{xx get_screen_width(), xx get_screen_height()};
}
```

Then `screen_to_ray(camera, get_mouse_position(), window_viewport())` is
raylib's `GetScreenToWorldRay`. For a render texture, pass its size. Angles of a
3D camera are in radians.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    camera := Camera3D.{position = .{0, 0, 5}, target = .{0, 0, 0}, fov_y = 1.5707963};
    size := Vector2.{200, 100};
    pixel, visible := project_to_screen(camera, .{1, 0, 0}, size);
    if visible print("%\n", pixel);

    ray, ok := screen_to_ray(camera, .{100, 50}, size);
    if ok print("%\n", ray.direction);
}
```

This prints `{110, 50}` and `{0, 0, -1}`.

## 3D camera

| Call | Result |
| --- | --- |
| `project_to_screen(camera, world, size)` | Screen position of a 3D point, then `ok` |
| `screen_to_ray(camera, screen, size)` | `Ray` through a screen position, then `ok` |
| `camera_matrix(camera)` | View matrix, then `ok` |

A `Ray` has a `position` and a `direction`. The ray starts at the camera and
its direction has length 1, so `ray.position + ray.direction * distance` is the
point at that distance.

`project_to_screen` returns `false` for a point behind the camera or level with
it. Points outside the viewport, nearer than `near` or past `far` still return
a position and `true`. The renderer does not draw them. Compare the result with
the viewport before you place a label.

Positions match where `begin_3d` draws in a viewport of the same shape. These
calls accept and reject the same cameras as `begin_3d`.

`camera_matrix` is the view only. X points right, Y points up
and the camera looks along -Z, as with `look_at_matrix`.

## Move a camera yourself

```jai
seconds := get_frame_time();
move_camera(*camera, forward = 3 * seconds, yaw = 0.5 * seconds);
```

Every amount defaults to zero.

| Argument | A positive amount |
| --- | --- |
| `forward`, `right` | Moves along the ground |
| `up` | Moves along `camera.up` |
| `yaw` | Turns right |
| `pitch` | Looks down |
| `roll` | Leans right |
| `zoom` | Moves away from the target. A negative amount moves closer. |

The turns come first, in the order pitch, yaw, roll. Then come forward, right,
up and zoom. Turns keep `position` and move `target`. Zoom keeps `target` and
stops 0.001 in front of it.

Pitch stops 0.001 radians before straight up or straight down along
`camera.up`. A camera that starts closer than that is moved to the limit.

The ground ignores one coordinate. It is Z if `up` leans mostly toward Z, X if
it leans mostly toward X, and otherwise Y. "Mostly" means more than 0.7071 of
its length. The step keeps its full length when you look down. A camera that
looks straight along the ignored coordinate does not move forward.

## Move a camera from the keyboard, mouse and gamepad

```jai
update_camera(*camera, .FIRST_PERSON, get_frame_time());
```

Call it once per frame. `seconds` is the time to move for. Pass a fixed step if
your game uses one. Call `disable_cursor()` so the pointer cannot leave the
window.

| Input | Effect | `.FREE` | `.FIRST_PERSON` | `.THIRD_PERSON` | `.ORBITAL` |
| --- | --- | --- | --- | --- | --- |
| W, S, A, D | 5.4 units per second | Along the view | Along the ground | Along the ground | |
| Space, left Ctrl | 5.4 units per second along `up` | Yes | | | |
| Arrow keys | Look, 0.03 radians per second | In place | In place | Around the target | |
| Q, E | Lean left or right, 0.03 radians per second | Yes | Yes | Yes | |
| Left stick of gamepad 0 | 5.4 units per second once pushed past 0.25 | Along the view | Along the ground | Along the ground | |
| Pointer motion | Look, 0.003 radians per unit | In place | In place | Around the target | |
| Right stick of gamepad 0 | Look, up to 0.36 radians per second | In place | In place | Around the target | |
| Middle button and motion | Pan, 2 units per second at any pointer speed | Yes | Looks | Looks | |
| Wheel | 1 unit per step, up is closer | Yes | | Yes | Yes |
| Keypad plus, minus | 2 units closer or away per press | Yes | | Yes | Yes |
| None | Circles the target at 0.5 radians per second | | | | Yes |

`.CUSTOM` changes nothing. Use it when you move the camera yourself.

Pointer motion does not depend on `seconds`. It comes from `get_mouse_delta()`,
so `set_mouse_scale` changes the look speed. Opposite keys held together cancel.

W and the left stick together move at twice the speed. The right stick has no
dead zone, so a worn stick can turn the view slowly. Only the pad in
[slot 0](gamepads.md#slots) counts.

## Failures

The 3D conversions return `false` with zero, the identity matrix or a default
`Ray`.

| Call | Returns `false` for |
| --- | --- |
| All 3D calls | A target at the camera, an `up` that is zero or parallel to the view, a field of view outside 0 to π, distances that break `0 < near < far`, or any NaN or infinity |
| `project_to_screen` | Also a bad size, a point behind the camera or level with it, or a result that overflows |
| `screen_to_ray` | Also a bad size |
| `camera_matrix(camera)` | Also an offset that overflows |

`move_camera` and `update_camera` return nothing. They leave the camera exactly
as it was if:

- the target is at the camera, or `up` is zero or parallel to the view
- any amount, `seconds` or part of the pose is NaN or infinite
- the result would overflow or lose its view direction. An example is a zoom
  onto the target a million units from the origin, where 0.001 is too small for
  `float32`.

## Differences from raylib

- `GetWorldToScreenEx` returns a mirrored position for a point behind the
  camera and infinity for one level with it.
- raylib starts a second camera while one is active and accepts infinite values.
  `GetScreenToWorld2D` returns NaN for a zoom of 0.
- raylib accepts every 3D camera and size. A target at the camera gives a view
  matrix of zeros.
- raylib works in `float32`. A million units from the origin,
  `GetWorldToScreenEx` can be wrong by more than half a pixel in a 200 by 100
  viewport.
- Its ray directions also lose accuracy because they pass through a projection
  with its own near and far distances. With the defaults of 0.05 and 4000,
  components in the checks were off by about 0.0001.
- `UpdateCameraPro` takes degrees and can change a camera when every amount is
  zero, through rounding. `move_camera` leaves it alone unless its pitch is
  past the limit.
- raylib compares `up` with 0.7071 without scaling it to length 1. With an `up`
  of (0, 0, 0.5) it treats Y as height.
- `UpdateCamera` turns by up to 0.006 radians per frame for the right stick, so
  the view turns faster at a higher frame rate. `update_camera` turns by 0.36
  radians per second, which is the same at 60 frames per second.
- raylib can zoom onto the target and lose the view direction for good.
- `Camera3D` has no orthographic projection yet.

## raylib to Jai

The 2D calls have raylib's names. `size` is the viewport and `window` is
`window_viewport()` from above.

| raylib | Jai |
| --- | --- |
| `GetCameraMatrix` | `camera_matrix(camera)` |
| `GetWorldToScreen` | `project_to_screen(camera, point, window)` |
| `GetWorldToScreenEx` | `project_to_screen(camera, point, size)` |
| `GetScreenToWorldRay` | `screen_to_ray(camera, position, window)` |
| `GetScreenToWorldRayEx` | `screen_to_ray(camera, position, size)` |
| `UpdateCamera(&camera, mode)` | `update_camera(*camera, mode, get_frame_time())` |
| `UpdateCameraPro(&camera, movement, rotation, zoom)` | `move_camera(*camera, movement.x, movement.y, movement.z, yaw, pitch, roll, zoom)` with `rotation.x`, `rotation.y` and `rotation.z` in radians |
| `CAMERA_CUSTOM`, `CAMERA_FREE`, `CAMERA_ORBITAL`, `CAMERA_FIRST_PERSON`, `CAMERA_THIRD_PERSON` | `Camera_Mode.CUSTOM`, `.FREE`, `.ORBITAL`, `.FIRST_PERSON`, `.THIRD_PERSON` |

See the [camera math scenario](../../verification/scenarios/camera-math.md) for
the checks and the [3D guide](3d.md) for drawing.
