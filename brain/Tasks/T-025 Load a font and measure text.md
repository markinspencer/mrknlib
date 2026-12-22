---
status: Complete
priority: Normal
milestone: M5 Fonts and text
depends_on: [T-024]
owner:
question:
reviewer:
---

## Outcome

A caller can obtain stable metrics before drawing a string.

## Scope

Use a redistributable test font with documented provenance. Define UTF-8 input, baseline, advance, newlines, missing glyphs and the supported layout subset. Defer complex shaping.

## Acceptance checks

- [x] Compare widths and baseline positions to known glyph metrics for a fixed font and size. Include spaces, a line break and an empty string.
- [x] Check one supported non-ASCII glyph, one missing glyph and malformed input. Record the defined fallback and ensure the input is consumed safely.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified font loading, metrics, fallback, release and attribution on Windows.

## Progress and verification

The [measurement example](../../examples/measure.jai) loads the
[bundled font](../../assets/fonts/README.md) without opening a window.
The 97-glyph subset keeps the public domain notice and the original
rows and metrics from misc-fixed 6x13 revision 1.115. The font has
an ascent of 11, descent of 2 and advance of 6. It includes é and
omits the snowman.

The [measurement scenario](../../verification/scenarios/measure.md)
checked widths including spaces and all baselines from the top of
the layout box. Empty text reserves one line. CR, LF and CRLF each
start a new line. A literal question mark counts as an ordinary glyph.
Every missing scalar and each malformed UTF-8 byte uses one question mark.

| Text | Scale | Width by height | Baselines |
| --- | --- | --- | --- |
| Empty | 1 | 0 by 13 | 11 |
| A followed by two spaces | 1 | 18 by 13 | 11 |
| `Café ?\nA B` | 1 | 36 by 26 | 11, 24 |
| `Café ?\nA B` | 2 | 72 by 52 | 22, 48 |
| `A\r\n\nAAA\r` | 1 | 18 by 52 | 11, 24, 37, 50 |

The temporary font advanced space by 3, question mark by 5 and é by
7. The missing snowman measured 5 with one substitution. Bytes
`E2 28 A1 C3 A9` measured 23 with two substitutions. Changing the
advance of A to 7 made the trailing spaces case fail at 19 instead
of 18. Restoring the original bytes recovered the passing run.

Independent review of `f31fb28ac7c5465ae0b558168dfdb30d0a418440`
used fresh Windows x64 exports. Commands and evidence are under local
`verification/runs/T-025/`.

- review_font_file passed in `file-review/verdict.txt`. Reconstructing
  from the pinned archive reproduced all 12,275 bytes. The full
  4,121-glyph source and an 8,192-glyph boundary case loaded. All 136
  malformed cases failed and recovered. SDL allocation counts returned
  to baseline after failed loads and forced allocation errors.
- review_measure passed in `measure-review/verdict.txt`. The external
  caller measured a separate font with ascent 14, descent 4 and four
  advances of 8, 9, 10 and 11 for one- through four-byte characters.
  At scale 3 its three-line case measured 75 by 162 with baselines
  42, 96 and 150. It exercised 38 live handles and 40 reloads. Stale
  copies stayed invalid. Clean and external callers, privacy checks,
  transforms, 129 links, the task checker and all 15 tests passed.
  This fresh review replaced an incomplete run without a verdict.

The API worker also confirmed the signed 64-bit dimension limits,
truncated input at a page boundary and no retained Jai registry storage
after the last release. The CPU example needs SDL3 for file loading
and allocation. It ran without Vulkan or a system font.

Use trusted horizontal bitmap fonts with the literal `STARTFONT 2.1`
header. Supply blank bitmap rows for space. The loader accepts ink in
that glyph and does not check quoting inside unused property strings.
The layout uses advances in input order with no shaping. This ticket
covers measurement only.
