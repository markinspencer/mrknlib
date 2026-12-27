# Verify camera math and camera movement on Windows

Three console programs check the 2D and 3D conversions, picking rays and
camera movement. None opens a window on screen. Jacket's `Extensions/Raylib`
supplies raylib 6.2 for the comparisons.

| Program | Checks | Backends |
| --- | --- | --- |
| [camera_math.jai](../fixtures/camera_math.jai) | Conversions, matrices and rays | Runs on both |
| [camera_moves.jai](../fixtures/camera_moves.jai) | `update_camera` with amounts and the single steps | Runs on both |
| [camera_controls.jai](../fixtures/camera_controls.jai) | `update_camera` with a mode and queued events | Runs on Direct3D 12 |

The [camera scenario](camera.md) covers a real window and drawn pixels.

## Run the programs

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 setup](../../README.md#set-up-window-and-graphics-tools). Run this
from the project root in PowerShell. Vulkan cannot open a dummy window, so
`camera_controls` is only built for Vulkan.

```powershell
$previous = $env:SDL_VIDEO_DRIVER
$env:SDL_VIDEO_DRIVER = 'dummy'
try {
    foreach ($backend in 'd3d12', 'vulkan') {
        foreach ($name in 'camera_math', 'camera_moves', 'camera_controls') {
            jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - "mrkn_backend=$backend"
            if ($LASTEXITCODE) { throw "$name build failed for $backend" }
            if ($name -eq 'camera_controls' -and $backend -eq 'vulkan') { continue }
            & "./build/$name.exe"
            if ($LASTEXITCODE) { throw "$name check failed for $backend" }
        }
    }
} finally {
    $env:SDL_VIDEO_DRIVER = $previous
}
```

Expect `PASS camera math`, `PASS camera moves` and `PASS camera controls`, each
with exit code `0`. The first mismatch prints `FAIL` with the observed value
and exits with code `1`.

## Check the 2D camera

The viewport is 520 by 320 unless the table says otherwise. Every offset in the
table is counted from the middle of the viewport, so the fixture adds
(260, 160). Every row checks `get_world_to_screen_2d`, `get_screen_to_world_2d`
and `get_camera_matrix_2d`, within 0.0001. The last three rows leave out the
matrix, whose `float32` numbers are too coarse there. A turn of 90 degrees takes
(x, y) to (-y, x). The 3-4-5 turn is 36.869896 degrees, with cosine 0.8 and sine
0.6.

| Camera | World | Screen |
| --- | --- | --- |
| Target (18, 4), zoom 2 | (0, 0) | (224, 152) |
| Target (18, 4), zoom -2 | (0, 0) | (296, 168) |
| Offset (10, -20) | (3, 4) | (273, 144) |
| Quarter turn | (30, 0) and (0, 30) | (260, 190) and (230, 160) |
| Quarter turn back | (30, 0) | (260, 130) |
| Target (18, 4), zoom 2, quarter turn, offset (10, -20) | (0, 0), (28, 9), (18, 4) | (278, 104), (260, 160), (270, 140) |
| The same at 640 by 360 | (0, 0), (28, 9) | (338, 124), (320, 180) |
| Target (1, 2), zoom 5, 3-4-5 turn, offset (-7, 3), at 100 by 60 | (11, 2), (1, 12) | (83, 63), (13, 73) |
| Target (1e24, -1e24), zoom 2, turn 28.64789 degrees, offset (10, -20) | The target, to the screen only | (270, 140) exactly |
| Target (1e18, 0), zoom 2, 3-4-5 turn | (1e18, 100) | (140, 320) |
| Target (0, -1e18), zoom 2, 3-4-5 turn | (100, -1e18) | (420, 280) |

For the first world point of the combined camera, the difference from the
target is (-18, -4). It turns to (4, -18), doubles to (8, -36) and is added to
260 + 10 and 160 - 20.

NaN and both infinities in the zoom, the rotation, the offset and the target
must give (0, 0), and the identity matrix with `false`. A zoom of 0 must give
(0, 0) for `get_screen_to_world_2d`. A target at 3e38 with zoom 2 must fail for
the matrix and still map the target to (260, 160).

## Check projection

The camera sits at (0, 0, 5), looks at the origin and has a vertical field of
view of a quarter turn. In a 200 by 100 viewport, one unit at distance `d`
covers 50 / `d` pixels.

| Case | World | Pixel |
| --- | --- | --- |
| Target, +X, +Y | (0, 0, 0), (1, 0, 0), (0, 1, 0) | (100, 50), (110, 50), (100, 40) |
| Distance 10 | (10, 0, -5) | (150, 50) |
| 100 by 200 viewport | (1, 1, 0) | (70, 80) |
| Outside, nearer than the near plane, past the far plane | (60, 0, 0), (0.25, 0, 4.5), (0, 20, -95) | (700, 50), (125, 50), (100, 40) |
| From (0, -5, 0) with Z up | (1, 0, 2) | (110, 30) |
| X up | (1, 0, 0), (0, 1, 0) | (100, 40), (90, 50) |
| Up (0, 1, 7) | (1, 1, 0) | (110, 40) |
| A million units along X | 1 to the right of the target | (110, 50) |
| From (1000001, 0, 0) toward (3, 0, -4) | (1000008, 0, -1) | (150, 50) |

The [rendered 3D view](camera3.md#compare-every-pixel) gives the same answer
from the renderer. Its orange triangle has a corner at (224, 160) and a tip at
(256, 96) in 512 by 256. Its blue triangle has a corner at (320, 192). The teal
base starts at (80, 176), and at (24, 264) in 576 by 384.

Behind the camera expect `false` and the mirrored pixel: (100, 50) for (0, 0, 6)
and (-50, 150) for (3, 2, 6). Expect `false` and (0, 0) on the plane of the
camera, at the camera, for NaN and infinite points and for a pixel past the
`float32` range.

An orthographic camera at the same place with `fovy` 10 shows 10 pixels per unit
at 200 by 100 and 20 at 100 by 200. (1, 2, z) must appear at (110, 30) and
(70, 60) for z = 4.9, 0 and -5000. For z = 5, level with the camera, and z = 6,
behind it, the pixel stays (110, 30) with `false`.

From the origin toward (4, 0, -3), right is (0.6, 0, 0.8) and forward is
(0.8, 0, -0.6). The point (3, 0, 4) is 5 units to the right and exactly level with
the camera. The other two are one unit before and behind it.

| World | 90 degrees | Orthographic, `fovy` 10 |
| --- | --- | --- |
| (3.8, 0, 3.4) | (350, 50), `true` | (150, 50), `true` |
| (3, 0, 4) | (0, 0), `false` | (150, 50), `false` |
| (2.2, 0, 4.6) | (-150, 50), `false` | (150, 50), `false` |

Moved by the smallest `float32` step along X, the point must be in front on one side
and not on the other. For all 360 targets (x, 0, z) with whole numbers from -9 to
9, the points `n` (-z, 0, x) with `n` from 1 to 9 must never be in front.

## Check rays

The same camera at 200 by 100 has corners 2 across and 1 up for each unit
forward.

| Pixel | Direction before scaling to length 1 |
| --- | --- |
| Middle | (0, 0, -1) |
| Four corners | (±2, ±1, -1) |
| Right edge, top edge | (2, 0, -1), (0, 1, -1) |
| (250, 50), outside the viewport | (3, 0, -1) |
| Right edge at 100 by 200 | (1, 0, -2) |
| Top edge of the default camera, 45 degrees | (0, 0.38268343, -0.9238795) |
| Middle, from (1, 2, 3) toward (4, 6, 15) | (3, 4, 12) / 13 |

Points 2, 30 and 900 units along rays of three cameras must project back to
their pixel within 0.002. The points themselves are rounded to `float32`.

Rays of the orthographic camera all point along (0, 0, -1). They start on the near
plane: (0, 0, 4.95) in the middle, (10, 5, 4.95) at the top right. With the near
plane at 2 they start at z = 3, and a perspective ray still starts at the camera.

## Check the matrices, clip planes and rejected cameras

The camera at (0, 0, 5) gives the identity axes with offset (0, 0, -5). From
(4, 2, 1) toward -X, right is -Z and the offset is (1, -2, -4). From
(0, -5, 0) toward +Y with up (0, 1, 2), up becomes +Z. A camera at 3e38 on all
axes overflows the offset and must fail.

With planes at 1 and 3 and an aspect of 2, a vertical view of 90 degrees gives the
projection rows (0.5, 0, 0, 0), (0, 1, 0, 0), (0, 0, -2, -3), (0, 0, -1, 0). The
orthographic camera gives (0.1, 0, 0, 0), (0, 0.2, 0, 0), (0, 0, -1, -2),
(0, 0, 0, 1).

`set_clip_planes` must refuse a near plane of 0 or -1, planes that are equal or
in the wrong order, and NaN and infinity. The planes from before must stay.

The view matrix, the pixel and the ray must fail for a camera without values, a
zero up, up along or against the view, a `fovy` of 0, -1, NaN or infinity with
both projections, 180 degrees, an unknown projection, and NaN and infinities in
the position, target and up. A failed ray is all zeros. A size of 0 or -1 must
fail too.

## Compare conversions with raylib

The 3D rows use both projections and two pairs of planes, 0.05 and 4000, then 1
and 100.

| Comparison | Count | Tolerance | Reason |
| --- | --- | --- | --- |
| `GetCameraMatrix2D`, `GetWorldToScreen2D`, `GetScreenToWorld2D` | 90, 360, 360 | 0.0005 | raylib rounds screen values near 1000 to steps of 0.00006. Zoom 0.25 enlarges them 4 times in the world. |
| `GetCameraMatrix` | 432 | 0.00002 | Offsets reach about 55, where `float32` steps are 0.000004 |
| `GetCameraProjectionMatrix` | 216 | 0.00002 | Only with 0.05 and 4000, because raylib always uses these here |
| `GetWorldToScreenEx`, 10 units in front and behind | 4320 | 0.005 pixels | The same rounding, enlarged by up to 198 pixels per unit |
| `GetScreenToWorldRayEx`, planes at 0.05 and 4000 | 1080 | 0.0002, start 0.0005 | Rounding in raylib's inverse projection |
| `GetScreenToWorldRayEx`, planes at 1 and 100 | 1080 | 0.00001, start 0.0005 | The same calls with closer planes |

## Check movement

Start at (0, 0, 5) facing the origin. The tolerance is 0.000002. The amounts are
`movement` (forward, right, up), `rotation` (yaw, pitch, roll) in degrees and
`zoom`.

| Amounts | Position | Target |
| --- | --- | --- |
| Forward 1 | (0, 0, 4) | (0, 0, -1) |
| Right 3 | (3, 0, 5) | (3, 0, 0) |
| Up 2 | (0, 2, 5) | (0, 2, 0) |
| Yaw 3-4-5 | (0, 0, 5) | (3, 0, 1) |
| Pitch 3-4-5 | (0, 0, 5) | (0, -3, 1) |
| Roll 3-4-5 | (0, 0, 5) | (0, 0, 0), up (0.6, 0.8, 0) |
| Zoom 2, zoom -2 | (0, 0, 7), (0, 0, 3) | (0, 0, 0) |
| Zoom -5 or -9 | (0, 0, 0.001) | (0, 0, 0) |
| Pitch -170, then 230, three times each | (0, 0, 5) | (0, ±4.9999975, 4.995) |
| Yaw 90, forward 2, right 3, up 1, zoom 5 | (-3, 1, 8) | (7, 1, 8) |
| Roll 90, forward 2, right 3, up 1 | (1, -3, 3) | (1, -3, -2) |

Pitch and then roll must give up (0.8, 0.36, 0.48). The other order gives
another direction. Ground movement is checked with Y, Z and X up, with an up of
length 0.5, with a leaning camera, and where no ground direction lies ahead.

The single steps take radians. From (0, 3, 4) toward the origin the forward
direction is (0, -0.6, -0.8). Five units forward end at the origin, or at
(0, 3, -1) along the ground. A 3-4-5 yaw goes to the left and gives the target
(-3, 0, 1), or the position (3, 0, 4) around the target. A 3-4-5 pitch looks up at
(0, 3, 1), and with `rotate_up` the up direction becomes (0, 0.8, 0.6). A pitch of
126.87 degrees ends at (0, 4, 8), and with `lock_view` just before straight up.

These cases must leave every byte of the camera unchanged, for `update_camera`
and for every single step:

- a NaN or infinite amount
- a camera without values, a zero up, or up along or against the view
- NaN or infinity in the position, target or up

So must no amounts at all, a step that overflows, and a zoom that would land on
the target a million units from the origin.

The program then makes 1440 moves with `UpdateCameraPro` and 1560 single steps
with `CameraYaw`, `CameraPitch` and the others. They agree within 0.00001. In 444
of the moves raylib stops at a pitch limit. The view is then 0.001 radians from
`up`, which enlarges rounding in the right direction about 1000 times, so those
and the locked pitch steps allow 0.0005.

## Check the controls

`update_camera` takes its time from `get_frame_time()`. The program calls
`end_drawing()`, waits 200 milliseconds and calls it again. That gives a frame time
of about 0.2 seconds, which it reads and uses for the expected values. Below,
`t` is that time and `w` is 5.4 `t`. Each key stays down for three polls and must
move the same step in each. The leaning camera has up (0.6, 0.8, 0). The tolerance
is 0.000005.

| Input | Expected |
| --- | --- |
| W from (0, 3, 4) toward the origin | (0, -0.6, -0.8) `w` in `.FREE`, (0, 0, -1) `w` in `.FIRST_PERSON` and `.THIRD_PERSON` |
| D, A | ±`w` along X |
| Space, left Ctrl | ±`w` along Y in `.FREE`, nothing in the other two |
| Space on the leaning camera | (0.6, 0.8, 0) `w` in `.FREE` |
| Arrow keys | A turn of 0.03 `t` radians, in place or around the target |
| E, Q | The up direction leans by the same angle |
| Up arrow and E together | The lean goes around the new view |
| Up or down at the pitch limit | No change |
| Up and down together | The camera first looks down, then up, each up to its own limit. No change, except from the lowest view, where the down arrow has no room: it ends 0.03 `t` radians above it. |
| 214.50037 units of mouse motion to the right | Target (3, 0, 1), or position (-3, 0, 4) in `.THIRD_PERSON` |
| Quarter turn of the mouse with W held | Moves along the new view |
| Left stick at 0.25 or full, up, down, left and right | The same steps as W, S, A and D |
| Left stick just under 0.25 | No change |
| Right stick, full or half | A turn of 0.006 or 0.003 radians |
| Right stick with the left stick up | Moves along the new view |
| W with the right stick | Moves along the old view, then turns |
| Sticks of the second pad, or of a pad that was unplugged | No change |
| Middle button with motion (700, -2) | `.FREE` moves 2 `t` right and up. Other modes look. |
| Wheel up 2, down 1.5, right 3 with up 1 | Distance 3, 6.5 and 2 in `.FREE`, `.ORBITAL` and `.THIRD_PERSON` |
| Keypad minus, plus | Distance 7 and 3 once per press |
| `.ORBITAL` | A turn of 0.5 `t` radians around the target, also with Z up |
| `.CUSTOM` with any input | No change |

An idle camera, a camera without a view, and every mode without a window or before
the first frame must leave every byte unchanged.

Without a window, raylib still accepts mouse, wheel, keypad and gamepad input
through `PlayAutomationEvent`, but it reports no frame time. So the program
compares while its own frame time is still 0. It sends nine inputs and 16 stick
positions to both libraries and compares 2250 updates across all five modes within
0.00001. The values above cover the timed keys.

The whole list runs with `poll_input_events` and again from a host event loop.
