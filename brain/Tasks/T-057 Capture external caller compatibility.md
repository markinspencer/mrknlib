---
status: Ready
priority: High
milestone: M10 Baselines
depends_on: [T-054]
owner:
question:
reviewer:
---

## Outcome

Give maintainers working Release 1 callers and a way to judge whether an API change actually removes work for an application.

## Scope

Capture a minimal external pointer program and a separate indexed scene with an overlay, controller events, instancing and explicit cleanup. Reproduce the integration problems with generated data. Include a solid part backed by a white texture, a normal-grouped model and a debug label derived from the renderer description. Keep the original source and reference outputs available for every later comparison.

## Acceptance checks

- [ ] Build unchanged consumers against `aac9329` from a path containing spaces. Run both renderers. Record build commands, required file copies, input transitions, diagnostics, pixels and native draws. Reproduce a failed asset load and a skipped frame.
- [ ] List the exact caller work that the proposed shortcuts remove. Compare representative Jai call sites with the current forms, including errors and shutdown. Check existing positional calls, inferred literals and imports for overload ambiguity.
- [ ] Define the [compatibility checks](../Plans/Release-2.md#compatibility) for each example. Keep the original callers runnable without a game checkout. Record source hashes so later work cannot quietly rewrite the reference.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Pointer checks](../../verification/scenarios/pointer.md) · [Geometry checks](../../verification/scenarios/geometry.md)

## Human input

## Checkpoint

## Progress and verification
