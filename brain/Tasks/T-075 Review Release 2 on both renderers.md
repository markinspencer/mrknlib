---
status: Ready
priority: High
milestone: M13 Mesh drawing and release verification
depends_on: [T-074]
owner:
question:
reviewer:
---

## Outcome

Give maintainers an independently checked Release 2 decision with a reproducible candidate, performance comparisons and known limitations.

## Scope

Have a fresh reviewer audit the exact combined Windows candidate, all indexed tasks, earlier milestone verdicts and T-074 evidence. This is a local assessment. Publication is separate.

## Acceptance checks

- [ ] Independently reproduce the external build and a large-mesh comparison on each renderer. Inspect pixels, frame percentiles and memory placement. Confirm old sources and documented defaults still work.
- [ ] Check the complete ticket graph and any in-scope fixes. Reject a missing backend, stale evidence, unexplained mismatch or unmeasured performance claim. Confirm an opt-in visual difference cannot conceal a default regression.
- [ ] Record the reviewer, exact revision, commands, evidence paths, accepted limits and verdict. Resolve findings and repeat affected checks with fresh review. Leave publication and any external game changes outside the release.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Windows checks](../../verification/scenarios/windows.md) · [Benchmark checks](../../verification/scenarios/benchmark.md) · [Consumer checks](../../verification/scenarios/consumer.md)

## Human input

## Checkpoint

## Progress and verification
