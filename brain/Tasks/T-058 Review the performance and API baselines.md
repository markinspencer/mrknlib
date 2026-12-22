---
status: Ready
priority: High
milestone: M10 Baselines
depends_on: [T-056, T-057]
owner:
question:
reviewer:
---

## Outcome

An independent reviewer can distinguish a renderer improvement from missing work or a change to the caller.

## Scope

Review the combined M10 fixtures and reference records before changing storage, scheduling or the public API.

## Acceptance checks

- [ ] Reproduce the clean consumer builds, large and small workloads and one baseline comparison on each backend. Inspect rendered frames and confirm the native work agrees with the recorded inputs.
- [ ] Try a missing sample and a changed consumer. Both must block acceptance. Confirm a slower paced run cannot be hidden by a faster serialized run.
- [ ] Record a fresh reviewer's verdict, commands, revision, baseline hashes and remaining limits. Resolve failures and repeat the affected checks before M11.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Consumer checks](../../verification/scenarios/consumer.md)

## Human input

## Checkpoint

## Progress and verification
