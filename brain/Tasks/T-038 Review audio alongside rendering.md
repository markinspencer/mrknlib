---
status: Ready
priority: Normal
milestone: M8 Audio
depends_on: [T-037]
owner:
question:
reviewer:
---

## Outcome

A reviewer can verify actual sound and drawing in the same run.

## Scope

Use a known fixture and inspect playback evidence. Do not count device initialization as sound output.

## Acceptance checks

- [ ] Verify audible output or captured device output for play, volume and stop. Compare the expected waveform envelope and silence after shutdown.
- [ ] Exercise device failure while a window remains responsive. Verify silent operation, cleanup and a successful later restart.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
