# Cameras, picking and camera movement

These calls convert between world and screen positions, build picking rays and
move a 3D camera. They take plain values and allocate nothing. Only
`update_camera` reads input. The others work without a window. Angles are in
radians.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    camera := Camera3.{position = .{0, 0, 5}, target = .{0, 0, 0}, fov_y = 1.5707963};
    size := Vec2.{200, 100};
    pixel, visible := project_to_screen(camera, .{1, 0, 0}, size);
    if visible print("%\n", pixel);

    ray, ok := screen_to_ray(camera, .{100, 50}, size);
    if ok print("%\n", ray.direction);
}
```

This prints `{110, 50}` and `{0, 0, -1}`.

## Viewport size

Every conversion takes the viewport size. No call reads the window. For the
window, pass `window_size()` and read it again after each poll, so a resize
takes effect:

```jai
window_viewport :: () -> Vec2 {
    width, height := window_size();
    return .{cast(float32) width, cast(float32) height};
}
```

Then `screen_to_ray(camera, pointer, window_viewport())` is
`GetScreenToWorldRay`. For a render target, pass its size in texels. Screen
positions start at the top left of the viewport. X grows to the right and Y
grows downward, as in `pointer_position()`.

## 2D camera

| Field | Meaning | Default |
| --- | --- | --- |
| `center` | World point the camera follows | (0, 0) |
| `zoom` | Logical units per world unit | 1 |
| `rotation` | Turn of the world on screen, clockwise when positive | 0 |
| `offset` | Where `center` appears, measured from the middle of the viewport in logical units | (0, 0) |

```text
screen = size / 2 + offset + rotate(world - center) * zoom
```

| Call | Result |
| --- | --- |
| `world_to_screen(camera, world, size)` | Screen position, then `ok` |
| `screen_to_world(camera, screen, size)` | World position, then `ok` |
| `camera_matrix(camera, size)` | `Matrix` that maps world points to screen points, then `ok` |

Because `offset` starts at the middle, the view stays centered after a resize.
raylib measures it from the top left. To port a raylib camera:

```jai
camera := Camera2.{
    center = target,
    zoom = zoom,
    rotation = degrees * PI / 180,
    offset = raylib_offset - size / 2
};
```

`rotation` turns the same way as `Camera2D.rotation` and as `rotation(radians)`
for a `Transform2`. The draw calls take no camera. Convert each point and
multiply lengths by `zoom`. A rectangle drawn with `draw_rectangle` stays level
under a rotated camera.

The conversions use `float64` inside. A matrix stores `float32`, so far from
the origin its results are less exact. Prefer the conversions there.

### Update positional literals

`rotation` and `offset` follow `zoom`. On Windows x64, `Camera2` grew
from 12 to 24 bytes. Recompile callers. If you saved raw structs, read
the old center and zoom separately and give the new fields their defaults.

Jacket rejects `Camera2.{.{18, 4}, 2}` because it lacks the two new
fields. Name the fields you set.

```jai
camera := Camera2.{center = .{18, 4}, zoom = 2};
```

Code that names its fields or assigns them needs no change and gets the same
results as before.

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

`camera_matrix` for a `Camera3` is the view only. X points right, Y points up
and the camera looks along -Z, as with `look_at_matrix`.

## Move a camera yourself

```jai
seconds := cast(float32) frame_time();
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
update_camera(*camera, .FIRST_PERSON, frame_time());
```

Call it once after each poll. `seconds` is the time to move for. Pass a fixed
step if your game uses one. Lock the cursor with `set_cursor_locked(true)` so
the pointer cannot leave the window.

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

Pointer motion does not depend on `seconds`. It comes from `pointer_delta()`,
so the scale from `set_pointer_transform` changes the look speed. Opposite keys
held together cancel.

W and the left stick together move at twice the speed. The right stick has no
dead zone, so a worn stick can turn the view slowly. Only the pad in
[slot 0](gamepads.md#slots) counts.

## Failures

The conversions return `false` with zero, the identity matrix or a default
`Ray`.

| Call | Returns `false` for |
| --- | --- |
| All 2D calls | A zoom or size at or below zero, any NaN or infinity, or a result that overflows |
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
- raylib accepts every camera and size. A zoom of zero gives NaN from
  `GetScreenToWorld2D`. A target at the camera gives a view matrix of zeros.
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
- `Camera3` has no orthographic projection yet.

## raylib to Jai

`size` is the viewport and `window` is `window_viewport()` from above.

| raylib | Jai |
| --- | --- |
| `GetWorldToScreen2D`, `GetScreenToWorld2D` | `world_to_screen(camera, point, size)`, `screen_to_world(camera, point, size)` |
| `GetCameraMatrix2D` | `camera_matrix(camera, size)` |
| `GetCameraMatrix` | `camera_matrix(camera)` |
| `GetWorldToScreen` | `project_to_screen(camera, point, window)` |
| `GetWorldToScreenEx` | `project_to_screen(camera, point, size)` |
| `GetScreenToWorldRay` | `screen_to_ray(camera, position, window)` |
| `GetScreenToWorldRayEx` | `screen_to_ray(camera, position, size)` |
| `UpdateCamera(&camera, mode)` | `update_camera(*camera, mode, frame_time())` |
| `UpdateCameraPro(&camera, movement, rotation, zoom)` | `move_camera(*camera, movement.x, movement.y, movement.z, yaw, pitch, roll, zoom)` with `rotation.x`, `rotation.y` and `rotation.z` in radians |
| `CAMERA_CUSTOM`, `CAMERA_FREE`, `CAMERA_ORBITAL`, `CAMERA_FIRST_PERSON`, `CAMERA_THIRD_PERSON` | `Camera_Mode.CUSTOM`, `.FREE`, `.ORBITAL`, `.FIRST_PERSON`, `.THIRD_PERSON` |

See the [camera math scenario](../../verification/scenarios/camera-math.md) for
the checks and the [README](README.md#3d-camera) for drawing.
