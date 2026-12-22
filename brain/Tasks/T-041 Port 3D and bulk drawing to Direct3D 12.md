---
status: Complete
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-040]
owner:
question:
reviewer:
---

## Outcome

The same mesh and benchmark consumers can run on Direct3D 12.

## Scope

Match depth conventions, input layouts, instancing, culling and resource lifetime. Reuse the portable scene fixtures.

## Acceptance checks

- [x] Compare the M6 fixed camera and mixed overlay scene against Windows Vulkan, including near-plane and winding cases.
- [x] Run M7 workloads on both backends. Check images, visibility and actual draw savings. Report timing differences without assuming numerical parity.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Both renderers and all three independent reviews passed on 5b04aaa.

## Progress and verification

### Matched Windows geometry

dx_depth (`249afca`), dx_mesh (`a6078d9`) and dx_3d_checks
(`9133286`) verified the combined Direct3D renderer blob
`b791d0dd250af658108b44e748b5a97988771391`. The same public calls
now draw on either backend. Direct3D 12 uses a D32 depth buffer,
strict less-than depth testing and a separate input slot for
80-byte instances. Both paths split at 1,024 copies. The 2D
overlay resumes without depth testing. Native resources stay
private. The Direct3D 12 vertex stages invert Y.

Repeat the [geometry comparison](../../verification/scenarios/geometry.md)
and [benchmark](../../verification/scenarios/benchmark.md).
Local evidence under `verification/runs/T-041/` includes the worker
reports in draw, meshes and checks. The workers compared 51 images
with 16,850,944 RGB pixels per backend. They exercised shader and
depth allocation failures, stale handles and queued releases.
All 113 traced mesh releases followed completion. The initial
failure probe for a mapped vertex buffer used a mesh with no
transient upload. The corrected probe used instancing and all
14 fault controls passed.

### Independent review

Reviewed `5b04aaa175c9837af0493aa5cfd1590d2fbbf184`
against `de095df43b0f99855041feab565af6a2f15407e6`.

- review_3d_frames, `native/verdict.txt`, PASS. The 51 images
  matched on both renderers. Checked the near-plane cut, winding,
  depth ties in both orders, texture orientation, clipped triangles,
  the cabin with its label and sprite, resize and restore. The six
  benchmark scenes took 22,200 scalar draws, 28 instanced and 19
  culled. A 10,000-object scene went from 10,000 calls to ten
  indexed draws. With one tenth visible, culling retained 1,000
  instances in one draw. Native traces matched the pixels and
  confirmed splits at 1,023, 1,024 and 1,025 copies.
- review_3d_lifetime, `lifetime/verdict.txt`, PASS. Checked 126
  mesh retirements, 112 submissions, 18 depth images and recovery
  across 14 fault cases plus simulated device removal. The 48
  earlier 2D images and four target readbacks matched T-040.
- review_3d_data, `offline/verdict.txt`, PASS. The external API,
  253 SDK layout checks, shader builds, diagnostics, captured
  images and native arguments passed. Recalculated 912 timing
  values per renderer and repetition. The reporter rejected mixed
  renderer inputs. The board and 15 workspace tests passed.

Vulkan synchronization and object lifetime checks were clean.
Direct3D debug support returned `0x887A002D`. Available HRESULT,
fence and reference checks passed. No hardware reset was used.

### Timings

See `checks/timed/` and `native/timed/` for the two repetitions.
Windows 11 x64 build 26200, i7-9700K, RTX 2060, driver
32.0.16.1088, Jacket 0.47.0 with optimization, 800 by 600 at
60 Hz, Vulkan FIFO and Direct3D 12 Present(1,0). Diagnostics
were off for timing. Each renderer and repetition had 14,580
measured frames with 15 warm-ups, 90 measured frames per path
and case, three rounds and reversed launch orders. Kept outliers.
CPU queue time spans begin_3d through end_3d. Frame time includes
begin_frame through end_frame, waits and presentation.

Median paired changes in milliseconds at 10,000 objects follow.
Positive values mean more time. Instancing compares to scalar
drawing in a full view. Culling compares to unculled instancing
with one tenth visible.

| Renderer and run | Instancing CPU median | Instancing frame median | Instancing frame p95 | Culling CPU median | Culling frame median | Culling frame p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Vulkan worker | +0.60825 | +0.07935 | +0.03905 | +0.15400 | -0.04185 | +0.09700 |
| Vulkan review | -0.09478 | +0.12003 | -0.02360 | +0.46680 | -0.00748 | +0.18785 |
| Direct3D 12 worker | +0.51315 | +0.08533 | +1.28290 | +0.36173 | -0.03518 | -0.91110 |
| Direct3D 12 review | -0.11048 | -0.02508 | +1.04220 | +0.18008 | -0.02010 | -0.55455 |

CPU results varied with the run. The Direct3D 12 frame p95 rose
in all twelve full-view instancing pairs. The review
found a wider spread even after subtracting CPU queue time.
The median change in average frame time stayed below 0.011 ms
in both sets. Culling the full view removed no objects and raised
the Direct3D 12 queue p95 by 0.43600 and 0.46285 ms, more than
either path varied between rounds. Skipping invisible instances
in the sparse view reduced submissions and added CPU work. These measurements do
not establish a frame rate improvement. GPU duration, scanout
and CPU clock changes were unavailable.
