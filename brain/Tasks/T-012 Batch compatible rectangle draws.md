---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-011]
owner:
question:
reviewer:
---

## Outcome

A thousand compatible rectangles can share native draw commands without changing the image.

## Scope

Group adjacent compatible draws in submission order. Instrument native draw count separately from API calls. Handle capacity boundaries without dropping geometry.

## Acceptance checks

- [x] Render 1 and 1,000 visible rectangles in a deterministic grid. Compare to the reference output and record submitted counts and actual native draw commands. Require fewer than 1,000 native draws for the large grid.
- [x] Force at least one batch split with a small capacity. Check both sides of the split, including overlapping colors, against unbatched output.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Both reviewers passed 5e027ee. The batched images match the original renderer.

## Progress and verification

The coordinator merged codex/t012-batching at 35db5d2 and codex/t012-grids
at b5dc83d on the local candidate. The counts worker used the original
74e66e9 renderer for comparison and confirmed identical images.

Independent review_batch rebuilt `5e027eefbbcc095f9fbd15323c843c2958c421b4`
from a clean export on Windows x64 build 26200 with Jacket 0.47.0 and
Vulkan on a GeForce RTX 2060. The [batching scenario](../../verification/scenarios/batching.md)
checked all 672,000 RGB pixels in seven 400 by 240 captures. Each reference
pair matched byte for byte. The Vulkan trace confirmed the public counters.

| Visible rectangles | Unbatched draws | Batched draws |
| --- | ---: | ---: |
| One tile | 1 | 1 |
| 40 by 25 grid | 1,000 | 1 |
| Five overlapping rectangles, limit two | 5 | 3 |

The large draw covered 6,000 vertices. The split used 12, 12 and 6 vertices
starting at 0, 12 and 24. Both translucent overlays matched across the
boundaries. A fully clipped rectangle counted as one call and zero draws.
Deliberately reversing the overlap order or disabling default batching
failed the image or count check. This measures native draws only.

Independent review_batch_stats also passed this revision. Nine capacity
settings, missing shader recovery, minimized frames and scratch reuse
passed. A disposable build substituted presentation results after successful
native calls. The counters included both attempts on retry. These checks
did not trigger real driver loss or exhaust memory.

The standalone consumer, rectangle, clear and frame scenarios passed,
with synchronization and lifetime validation active on the Vulkan runs.
The board accepted 50 notes and all 15 workspace tests passed. Local
proof is under `verification/runs/T-012/`, including `review/verdict.txt`,
`stats/verdict.txt`, `counts/`, `grids/` and `batch_code/`.
