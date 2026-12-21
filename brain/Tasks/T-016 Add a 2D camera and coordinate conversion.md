---
status: Complete
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-015]
owner:
question:
reviewer:
---

## Outcome

A developer can pan and zoom a scene and map pointer positions back to world coordinates.

## Scope

Provide forward and inverse conversion for a viewport. Keep controls out of the camera type.

## Acceptance checks

- [x] Draw markers at known world positions and inspect them before and after a pan and zoom. Verify screen-to-world round trips at corners and center.
- [x] Resize the viewport and check the pointer against the same markers. Document behavior for invalid zoom or empty viewports.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The camera and marker checks passed at d4dd34f. The M2 review can start.

## Progress and verification

The coordinator combined codex/t016-module at 9756de4 with
codex/t016-markers at 9c70b8f. The caller owns the camera, controls
and current logical viewport. Both directions return (0, 0) and false
for a nonpositive zoom or viewport dimension, nonfinite input or a
nonfinite output. Finite results outside the viewport remain valid.

The [camera checks](../../verification/scenarios/camera.md) matched
all 454,400 pixels across four views. With center (18, 4) and zoom 2,
the green marker at (100, 60) moved from (364, 232) to (424, 272) as
the viewport grew from 400 by 240 to 520 by 320. All 12 pointer checks
recovered the expected marker. Four corners and the center round-tripped
in every view within 0.0001 per axis. Ten deliberate defects failed.
Renaming a private helper passed.

The unmodified example matched the first replay image. In the replay,
(480, 260) hit the third marker at 640 by 360. After resizing to
800 by 480 that position missed and (560, 320) hit. An intentionally
inclusive right edge caused the expected color mismatch on frame 3.

Independent reviewers passed `d4dd34fd02c5a72316400fa7061a3348dd64dae9`.
Commands and evidence are in `verification/runs/T-016/`.

- review_camera in `review/` reproduced the images, 36 sample frames,
  native pointer input and close, Escape, missing shaders, unavailable
  video driver, the M1 pointer example and T-015 transforms. Vulkan
  validation with synchronization and object lifetime checks was clean on
  the RTX 2060. The keyboard replay used window-specific SDL events.
  Both Windows displays were at 100%. Physical input and other display
  scales remain untested.
- review_camera_math in `math/` checked a separate caller against exact
  rational values in default and optimized builds. All 20,188 conversions
  per build agreed, including 4,643 expected rejections. The maximum absolute error
  on ordinary inputs was below 0.000088 per axis. The clean consumer,
  private name probes, task check and all 15 workspace tests passed.
