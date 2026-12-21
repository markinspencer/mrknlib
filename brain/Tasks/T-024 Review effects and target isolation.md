---
status: Ready
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-023]
owner:
question:
reviewer:
---

## Outcome

A reviewer can verify custom drawing without state leaking to the next draw.

## Scope

Check a public consumer using an effect and a target. Keep backend-specific barriers and shader bindings private.

## Acceptance checks

- [ ] Inspect target output, the composed screen and the following default frame. Require the expected colors at all three stages.
- [ ] Run the invalid-binding and feedback cases with diagnostics. Verify subsequent drawing still passes M3 coverage.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
