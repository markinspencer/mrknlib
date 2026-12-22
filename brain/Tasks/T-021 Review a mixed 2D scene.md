---
status: Complete
priority: Normal
milestone: M3 Textures, sprites and shapes
depends_on: [T-020]
owner:
question:
reviewer:
---

## Outcome

An independent consumer can combine shapes, cameras and sprites.

## Scope

Check ordering, batching boundaries, texture lifetime and regressions from the first two milestones.

## Acceptance checks

- [x] Compare the same mixed scene in normal and reference submission modes. Check transparent edges at a texture switch and camera movement.
- [x] Repeat texture creation and retirement across frames. Verify resource counts settle after queued work completes.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Milestone 3 passed at df73d80. All three independent reviews found no blockers.

## Progress and verification

The three independent reviewers used clean copies of
`df73d8091013b32f937eea20743ff5bef61c3ce6`. Commands, callers, captures
and verdicts are under local `verification/runs/T-021/`.

### Camera, shapes and transparent sprites

m3_scene combined two textures, an atlas slice, a rotated tinted sprite,
a disk, an outline, lines and rectangles. The same scene ran with the
camera at (0, 0), panned to (24, -12) and zoomed to 2 at that position.
Each view matched in two runs of both modes. All 1,105,920 RGB pixels
matched exactly. Batching kept seven ordered draws from thirteen.

In the initial view, (191, 88) remained blue (54, 81, 243) through
the second texture. Its translucent neighbor at (192, 88) blended to
(117, 126, 180). Changing the transparent texel caused a mismatch at
(144, 80). The first expected image extended a line past world X 200
after the pan. Restoring the stated endpoint in the check fixed the
comparison with no change to drawing code. See `scene/mixed.jai`,
`scene/mixed/` and `audit/mixed.log`.

### Resource lifetime

m3_lifetime uploaded twelve two-row textures per round and released
groups before and after submission. Live texture images, descriptor
pools and sets each fell from 12 to 4 to 0. Traced Vulkan allocations
fell from 8,736 to 4,640 to 2,592 bytes, the original vertex buffer
allocation. All four rounds returned to that baseline before closing
the window. These figures exclude driver-internal memory.

Closing with unfinished work and reopening left all 50 previous IDs
invalid. All 67 submissions completed before their resources were
freed. The two sessions balanced 51 images, 51 descriptor pools and
sets, 57 views, 53 buffers, 104 allocations and six fences. See
`lifetime/bursts.jai`, `lifetime/settled.log` and `audit/strips.log`.

### Compatibility and cost

m3_audit recomputed the colors of the mixed scene and all 1,440,000
pixels of the retirement test independently. The reviewer matched
the earlier verdict hashes to the recorded revisions and checked the
worker files at integration. All 49 pointer images, 72 input results,
seven batching images, four camera images and 23 camera replay frames
agreed with M1 and M2. See `audit/provenance.log`, `audit/regressions.log`
and `scene/m2.log`.

Native objects remain private. The caller controls camera movement,
and the renderer preserves submission order and owns deferred release.
Texture slots keep peak capacity until shutdown. Lookup uses a linear
scan and uploads share the frame command buffer. The 1,000-rectangle
grid still uses one draw, but its vertex buffer grew from 72,000 to
216,000 bytes with the extra data for sprites and circles. Revisit these
costs in M7 before drawing any conclusions about speed.

Windows x64 on an RTX 2060 at 100% display scale passed synchronization
and object lifetime validation. Tests used targeted input, simulated
device loss and memory errors. The independent caller, shader recovery,
50-note board and all 15 workspace tests passed. See `scene/verdict.txt`,
`lifetime/verdict.txt` and `audit/verdict.txt` for commands and limits.
