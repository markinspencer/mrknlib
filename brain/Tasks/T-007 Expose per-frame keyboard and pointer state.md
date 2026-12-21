---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-006]
owner:
question:
reviewer:
---

## Outcome

The caller can query keys, buttons and pointer position once per frame.

## Scope

Pump events in one place. Define pressed, held and released states, focus loss and pointer coordinates.

## Acceptance checks

- [x] Hold and release a key across several updates. Observe exactly one press and one release, with held state in between.
- [x] Click near all four corners before and after resizing. Verify positions in logical window units and confirm focus loss clears held inputs.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified keyboard and pointer snapshots on Windows at b86b26f.

## Progress and verification

The [input scenario](../../verification/scenarios/input.md) passed on
Windows x64 with SDL 3.4.22 at 100% scale. Across five runs, Escape had
one press, remained held through repeat and idle polls, then had one
release. A tap in one poll preserved both edges. Losing focus released
the held key and button. A late repeat did not reactivate them.

All eight clicks reached the expected logical coordinates at 400 by 240
and 520 by 320. A separate Win32 probe targeted only the fixture window
and suppressed live motion for those clicks. The background fixture
received translated key messages with window ID zero and ignored them.
The focused transitions used scripted SDL events for the real window ID.
Physical keyboard input and nondefault scale were not exercised.

The worker committed 4cacfc4. Three deliberate changes to tap handling,
pointer axes and focus cleanup each failed the matching check. See
`verification/runs/T-007/input/`. Independent reviewer review_input
passed the clean export of b86b26fd727bb518f3f26e3728146cee9efc5797.
The reviewer repeated the clicks and input checks, challenged foreign
events and stale state, and ran window recovery, consumer and privacy
checks. The board and all 15 tests passed. See the local evidence in
`verification/runs/T-007/review/`.
