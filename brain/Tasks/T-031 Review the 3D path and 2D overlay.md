---
status: Complete
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-030]
owner:
question:
reviewer:
---

## Outcome

A fresh reviewer can reproduce a model view with a text and sprite overlay.

## Scope

Check the public model example, coordinate conventions, depth and return to 2D drawing.

## Acceptance checks

- [x] Compare expected and observed camera positions, winding, texture orientation and depth in a fixed view and a resized view.
- [x] Reload the model and switch between 3D and 2D repeatedly. Check overlay state and resource retirement.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

M6 passed independent review. No open findings or active claims.

## Progress and verification

### Independent review

m6_scene, m6_lifetime and m6_api passed
`f3dfb8d2edd383d78d87fb7d53e57e41841a8ad1` against M5
`96e8580fd4c6abaef87434d739c3df066c264a60`. All three clean
exports matched. Local commands and evidence are in
`verification/runs/T-031/{scene,lifetime,api}/verdict.txt`.
Reproduce the [camera](../../verification/scenarios/camera3.md),
[mesh](../../verification/scenarios/mesh.md) and
[model](../../verification/scenarios/model.md) checks on Windows.

### Fixed and resized views

- The public model looked from (3,2.5,5) at the origin with a
  60-degree vertical field. At 640 by 400 and 800 by 480 the
  peak projected to (257.18,123.94) and (324.62,148.73).
  The same seven front-facing triangles were visible. The door
  stayed on the left and the windows on the right. Clearing
  depth early exposed the ground across 12,116 and 17,446 pixels.
- A second client rolled the camera 90 degrees, mapped the facade
  onto a sloping roof and drew the overlay across the cabin. All
  2,048 sprite pixels and 488 lit glyph pixels matched at both
  sizes. Restore preserved the resized image. Continuous projection
  differed at up to four boundaries per image. Using the RTX 2060's
  reported 1/256 pixel grid accounted for all 3,357,696 pixels in
  14 captures, including the depth controls and eight reloads.
  See `scene/raycheck.txt` and `api/pixels.log`.

### Reloads, transitions and retirement

- After one discarded frame, `lifetime/cycle.jai` alternated
  valid reloads with invalid faces, wiped scratch space and
  switched twice per frame between 3D and 2D. All 1,437,696
  pixels matched across eight frames at 480 by 288 and 576 by 384.
  Stale handles failed before and after submission. The mixed
  views preserved ordering, reset depth and restored overlays.
- The reload trace had 48 native draws, 18 transfer waits, nine
  meshes, nine textures, nine font atlases, two depth images and
  one 1,068-byte dynamic buffer. All 48 allocations were freed.
  Each submitted frame waited for its three distinct fences before
  retirement. Peak explicit device allocations totaled 971,136
  bytes. See `lifetime/final-audit.txt`.
- Earlier frame interruptions, four suspended intervals, shader
  failures, renderer restart, window reopen and simulated allocation
  and submission failures passed. The lifetime review checked 43
  Vulkan instances under synchronization and object lifetime
  validation. No warnings or hazards. The inactive window ignored
  Windows Escape messages. Addressed SDL replay and close passed.
  No physical key, device loss or full exhaustion test.

### API, compatibility and cost

- Ordinary CPU data and typed mesh handles kept the public client
  free of backend objects. File parsing, command capture and Vulkan
  retirement are separate. All 32 examples and fixtures compiled.
  Standalone and external consumers, malformed files, private names,
  earlier layouts, guide links, 50 tasks and all 15 tests passed.
- Ten SPIR-V modules validated. The six from M5 and the effect
  manifest remained byte-identical. Four 3D DXIL stages compiled.
  The signature check caught a deliberate input mismatch. Runtime
  coverage here is Windows Vulkan only. Direct3D 12 belongs to M9.
- The public replay used four native draws and 2,280 streaming
  bytes. Each mesh currently uses one indexed draw and 80 vertex
  push bytes. Linear resource lookups, per-draw commands and upload
  waits warrant measurement in M7. These counts do not establish
  a timing improvement.
