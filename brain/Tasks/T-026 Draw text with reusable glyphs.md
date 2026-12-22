---
status: Complete
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-025]
owner:
question:
reviewer:
---

## Outcome

The measured text can be drawn alongside shapes and sprites.

## Scope

Cache glyph images, draw text with documented alignment and tint, and own font resources through queued frames.

## Acceptance checks

- [x] Overlay measured bounds on a multiline sample. Inspect baseline, glyph positions and clipping at two sizes using the same fixture as measurement.
- [x] Draw a repeated string over many frames. Verify stable cache use after warm-up and correct fallback as new glyphs arrive.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified text layout, rendering, warm cache and queued release on Windows Vulkan.

## Progress and verification

Use [the text scenario](../../verification/scenarios/text.md) to
build the shaders, compile `verification/fixtures/text.jai`, run
`build/text-check.exe` with a fresh output directory and inspect the
Vulkan trace. Run both PowerShell blocks. The [measurement scenario](../../verification/scenarios/measure.md)
uses the same bundled BDF. Local evidence is in `verification/runs/T-026/`.

Two independent reviews caught premature rounding at different steps.

- review_text_gpu and review_text_api held `1e1bf624892f58907b9e182e2f8597a387b0a01c`.
  After 1,290,557 newlines and 5,592,407 spaces, A landed at (-4,-6)
  instead of (-2,-5). Eleven pixels differed. The layout now adds the
  integer pen and baseline in parts to the origin before converting
  to screen coordinates. See `native`, `api-review` and `checks-fix`.
- text_recheck_gpu and text_recheck_api held `1cc9059247bc50ce60e0e7abedb08d33c768755d`.
  Rounding the scale or the product of width and scale erased visible
  rows and columns. The enlarged A lost all 55 white pixels. A 63-pixel
  glyph at scale 266,307 lost a column even with an exact input scale.
  See `native-recheck`, `api-recheck`, `api-edge` and `checks-edge`.
  The renderer keeps precision through clipping. Above scale 256 it
  submits a sprite per visible bitmap cell, including transparent
  cells for custom effects. This can increase geometry. The usual
  path submits one sprite per visible glyph.

The standard fixture now compares the scrolled A to a directly placed
A and checks the 5 by 11 corner at scale 16,777,217. On the corrected
build both matched. The worker tested 37 checkerboard scales through
2,147,483,647. Independent readbacks reproduced the earlier failures
and matched the expected strips, adjacent scales and signed offsets
above 2^53 on the correction.

### Independent review of the corrected merge

text_edge_gpu and text_edge_api both passed
`a867828c9463747a86f36f344d99ff74036b3eb3`, compared with `b25aaef` and
both held revisions. See `native-final/verdict.txt` for device checks
and `api-final/verdict.txt` for independent checks of the API, CPU
callers, capture pixels and traces.

The public example stayed centered through four sizes, minimize and
restore. A missing shader failed with a diagnostic. A one-bit change
to é failed at (69,42) and changed exactly five pixels. After restoring
the BDF, all nine 320 by 160 images matched again. Bounds at scales
1 and 2 measured 36 by 26 and 72 by 52. Baseline rows were 51 and 64,
then 62 and 88. The extra Z, missing snowman, malformed byte and é
produced Z??é with two substitutions.

Across 69 presentations the native draw counts matched the reported
counts. Batching changed 23 draws to 3 and 28 to 5 with identical
pixels. The 96 by 91 atlas uploaded on frame 2 and again on reopening
at 69. A queued release left it live through the submission and fence
wait. An alternate 130-glyph font added one page on frame 65 of 80.
The 8,192-glyph probe recovered from a forced second-page allocation
failure without drawing a prefix. All 18,432 target texels matched.

Twelve more readbacks with alpha, solid shapes, sprites and text
matched all 65,207 texels each across six scales with both batch
settings. Custom effects included transparent glyph cells. Thirty-nine
earlier graphics captures matched. External callers, CPU-only
measurement without Vulkan, overflow checks, 152 guide links,
the board and 15 tests passed. Validation included synchronization
and object lifetime on Windows x64 with an RTX 2060 at 100% scale.
Other display scales and hardware remain untested. No timing claim.
