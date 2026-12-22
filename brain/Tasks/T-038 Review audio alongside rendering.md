---
status: In progress
priority: Normal
milestone: M8 Audio
depends_on: [T-037]
owner: M8 independent reviewers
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

Review M8 on main after a6bb9fc against M7 approval 61d2aed.
Use fresh isolated copies in verification/runs/T-038. m8_scene
owns native rendering, responsive input and output failure in
native. m8_mixer checks the received signal and active shutdown
in output. m8_design checks public callers, ownership, measured
costs and debt in design. No source edits. Resolve any blocking
finding and repeat the affected reviews before starting M9.

## Progress and verification
