---
status: Ready
priority: High
milestone: M12 External applications
depends_on: [T-064, T-065, T-066, T-067, T-068]
owner:
question:
reviewer:
---

## Outcome

A developer unfamiliar with the changes can build, inspect, recover and handle input using only public instructions.

## Scope

Have a fresh reviewer use the external project from T-057 on the combined revision. Include an ordinary pointer loop and a host that owns its SDL events.

## Acceptance checks

- [ ] Run from a clean path with spaces on both backends. Record setup commands and caller code eliminated. Verify no tool-tree copies, renderer text parsing, second event drain or forced window restart after an abandoned frame.
- [ ] Repeat the original caller and the failure examples. Inspect output, preserved input and diagnostics. Check unchanged shader defaults, sprite calls and resource lifetimes. Compare the existing workloads with T-056.
- [ ] Record the reviewer's commands, revision, findings and verdict. Resolve any undocumented requirement or compatibility regression and repeat before M13.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Pointer checks](../../verification/scenarios/pointer.md) · [Renderers checks](../../verification/scenarios/renderers.md)

## Human input

## Checkpoint

## Progress and verification
