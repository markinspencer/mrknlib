---
status: Complete
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-016]
owner:
question:
reviewer:
---

## Outcome

A fresh consumer can apply the documented coordinate conventions consistently.

## Scope

Verify the conventions against actual screen output and the M1 example.

## Acceptance checks

- [x] Independently compute one expected projected position. Compare the observed marker and inverse result after resizing and scaling.
- [x] Run the original rectangle example with no camera. Confirm its coordinates and input behavior are unchanged.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

M2 passed independent review at 05a7bfa. All reviewer processes exited and no product files changed during review. T-018 can start.

## Progress and verification

Three independent reviewers passed `05a7bfa6d592963b715a6e53118166ecf4d0a21e`
against the M1 baseline `3b6b91253ba9b155334350b9365dcce76d64822f`.
No blocking findings. Each reviewer saved a verdict in their folder.

M2 combines the [2D transforms](../../verification/scenarios/transforms.md)
and [camera](../../verification/scenarios/camera.md). The Windows review
used the same library as the original [pointer example](../../verification/scenarios/pointer.md).
Local commands, logs and captures are in `verification/runs/T-017/`.

- m2_windows calculated the projection of (38, -20) relative to a
  camera at (-24, 14). At zoom 1.5 the offset is (93, -51).
  The rendered center was (314, 82) at 442 by 266 and (397, 120)
  at 608 by 342. Both pointer positions mapped back to (38, -20).
  All 325,508 pixels matched, including the clipped second marker.
  See `windows/projection/`.
- m2_api built a separate Jai caller. Scaling (4, -7) by (-3, 2),
  turning clockwise and moving by (36, -8) gave (50, -20).
  Reversing the first two steps gave (15, 0) within 0.0001.
  Three camera and viewport combinations recovered the original
  point within tolerance in both builds. See `api/caller.log`.
- m2_audit confirmed the earlier T-015 and T-016 review records and
  reran the independent numerical checks. The 2,313 point results and
  20,188 camera conversions per build agreed with the previous evidence.
  See `audit/history.log` and `audit/cpu.log`.

All 49 pointer captures, 72 input results and seven batching images
matched M1. The 36 original pointer states and ten grouped click cases
passed. Each click toggled the rectangle once, including two clicks
between polls. Both native close and window-addressed Escape exited 0.
The 1,000-rectangle grid still used one native draw. No timing claim.

Controls and viewport updates belong to the caller. A single current
logical size keeps drawing and picking consistent after a resize. Large
offsets and near-singular transforms can still lose precision. The guide
describes the limits. Default and optimized callers, the task checker
and all 15 workspace tests passed. On Windows x64 with the RTX 2060,
Vulkan validation found no errors or warnings. Both displays ran at
100%. Physical keyboard input and other scales remain unverified.
