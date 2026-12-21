---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-007, T-012]
owner: Pointer example worker
question:
reviewer:
---

## Outcome

A new user can read one short program and run it without understanding SDL or Vulkan.

## Scope

Build the pointer example as a separate mrknlib consumer. Keep interaction in the sample, and counters and stress tests in separate fixtures. Document the runnable scenario and prerequisites.

## Acceptance checks

- [ ] Build from a clean checkout with the documented command. Move the pointer and click. Inspect the centered rectangle and verify one color change per click.
- [ ] Repeat after resizing and restoring, including a non-default display scale where available. Escape and window close must each terminate cleanly.
- [ ] Inspect the sample imports for backend leakage. Add the commands, controls, failure case and proof location to the verification guide.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The example worker owns examples/pointer.jai and the root README in
mrkn-r1-c on codex/t013-pointer. The scenario worker owns the verification
guide and pointer scenario in mrkn-r1-a on codex/t013-scenario. The test
worker in mrkn-r1-b on codex/t013-interaction exercises the actual sample
and saves local evidence. Use the assignment above ce3ed91. Serialize tests
on the desktop and independently verify the merged sample before pushing.

## Progress and verification
