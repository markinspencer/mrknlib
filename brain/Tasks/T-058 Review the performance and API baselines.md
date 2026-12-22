---
status: Ready
priority: High
milestone: M10 Baselines
depends_on: [T-056, T-057, T-077]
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
- [ ] Reject a missing sample or a changed workload. Confirm a change in source syntax alone does not invalidate equivalent work. Check that a slower paced run cannot be hidden by a faster serialized run.
- [ ] Ask a fresh reviewer to extend the T-057 pointer example with a sprite and correct a bad input using only the proposed guide. Record where names, defaults or cleanup were surprising. Revise the proposed calls and repeat before accepting the design.
- [ ] Record a fresh reviewer's verdict, commands, revision, baseline hashes and remaining limits. Resolve failures and repeat the affected checks before M11.
- [ ] Repeat the distinct-mesh control and explain whether lookup cost is measurable. Review a timing, label and asset example against the [tracker](../Plans/Parity.md). Identify the Release 2 targets and the remaining gaps before changing the API.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Consumer checks](../../verification/scenarios/consumer.md)

## Human input

## Checkpoint

## Progress and verification
