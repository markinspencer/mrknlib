---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-058]
owner:
question:
reviewer:
---

## Outcome

A developer can add a timer or change text handling without editing unrelated window, input and mesh code.

## Scope

Keep one public `mrknlib` import. Separate cohesive window, input, timing, drawing and asset work as needed. Keep native types private and share the drawing rules across both renderers. Avoid empty modules and forwarding layers. Make this a behavior-preserving step before changing calls.

## Acceptance checks

- [ ] Build the terminal consumer and external callers against a clean checkout. Confirm all documented public declarations remain usable with the same arguments. Reject a caller that reaches private backend state through the public import.
- [ ] Replay the Release 1 examples on both renderers. Compare the same input sequence, captures, draw counts and error paths against the pinned [reference](../../verification/reference/release-1.md).
- [ ] Verify that selecting one renderer does not require the other at runtime. Check archive paths with spaces, close and reopen, and stable resource ownership. Record the resulting module boundaries and a focused before and after comparison.

## Context

[Release 2](../Plans/Release-2.md) · [Parity tracker](../Plans/Parity.md) · [External consumer](../../verification/scenarios/consumer.md) · [Renderers](../../verification/scenarios/renderers.md) · [Reference builds](../../verification/scenarios/first-use-reference.md)

## Human input

## Checkpoint

## Progress and verification
