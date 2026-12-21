---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-009, T-010]
owner:
question:
reviewer:
---

## Outcome

A separate Jai caller can clear a frame and draw a colored rectangle without native graphics types.

## Scope

Implement the smallest public frame and rectangle calls. Define logical coordinates, color, clipping and draw order. Verify actual pixels.

## Acceptance checks

- [x] Inspect a known-size image with an off-center rectangle. Check its interior color, background and edges against expected positions.
- [x] Draw a partially clipped rectangle, an empty one and two overlapping rectangles. Confirm clipping, no stray pixels and last-submitted coverage.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified the public rectangle API and displayed pixels on Vulkan at 51e7550.

## Progress and verification

The [rectangle checks](../../verification/scenarios/rectangles.md)
presented three 400 by 240 images on Windows x64 build 26200 at 100%
scale, using Vulkan on an RTX 2060 with driver 32.0.16.1088. The
coordinator inspected the captures. All 288,000 displayed pixels matched.
The first rectangle covered columns 37 through 137 and rows 29 through
81. The second image matched both clipped corners, opaque draw order
and the translucent overlap at RGB (95, 132, 135). Nonpositive and
offscreen extents left no marks. The empty frame cleared all geometry.
The native trace recorded one, five and zero draws respectively.
Four deliberate changes to edges, order, alpha and empty geometry
failed at the expected pixels.

Workers 4924bfd, 306c840 and 590cc95 checked the integrated sources.
Missing shaders and a malformed header produced diagnostics. The same
window recovered and drew 37 frames through buffer growth and resize.
The README example, frame interruption checks, caller scratch reuse and
reopen checks passed. Validation reported no lifetime or synchronization
faults. The captures check visible RGB and the effect of source alpha.
They do not measure stored attachment alpha.

Active lookups from a separate caller reproduced a visibility leak with
Jacket 0.47.0. The window and renderer now use file-private state.
Public renderer_info compiled while the qualified window and backend
lookups failed by name. See the [Jai note](../Jai%20toolchain.md) and
the local probes in `verification/runs/T-011/privacy/`.

Reviewer review_rect_vk passed the renderer and checked all four
interruption traces. Independent reviewer review_rect passed the
integrated revision 51e75505ae1c9755b19ef43642056f55c88b19c8 from a clean
export. All 20 images, native command counts, consumer, input, window,
frame and recovery checks passed. All 11 new Vulkan instances had
validation enabled. The board and 15 tests passed. See the local
`verification/runs/T-011/review/verdict.txt` and `review/audit.txt`
under the same ticket folder.
