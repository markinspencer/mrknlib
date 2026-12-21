---
status: Ready
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-008]
owner:
question:
reviewer:
---

## Outcome

Frames can repeat and presentation can recover from a changing window size.

## Scope

Track in-flight work, acquire and present outcomes, safe resource reuse, zero-sized surfaces and partial teardown. Keep the initial strategy simple.

## Acceptance checks

- [ ] Run repeated frame cycles while resizing, minimizing and restoring. Confirm that zero-sized surfaces suspend drawing and a visible frame returns.
- [ ] Close with work in flight and repeat startup. Check validation output for lifetime and synchronization faults and record unavailable diagnostics.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
