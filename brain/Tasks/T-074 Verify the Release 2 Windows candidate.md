---
status: Ready
priority: High
milestone: M13 Mesh drawing and release verification
depends_on: [T-073]
owner:
question:
reviewer:
---

## Outcome

Establish whether one Windows revision preserves Release 1 and delivers the planned performance and caller improvements on both renderers.

## Scope

Run the Windows checklist and all Release 2 scenarios on a clean candidate. Use the same host, binaries built from the same revision, settings and fixtures. Keep the report local and exclude private consumer assets.

## Acceptance checks

- [ ] Record source and toolchain identities, actual backend, hardware, diagnostics and exact commands. Build unchanged T-057 consumers and the T-073 example. Check failures, resize, shutdown, input and audio alongside rendered output.
- [ ] Run the full Windows checklist and the additional geometry, upload, frame-reuse and API checks. Inspect actual captures on both backends. Compare old defaults with the frozen references and new modes with their own expected results.
- [ ] Run T-056 against the preserved baseline. Save raw evidence, per-backend verdicts, remaining limitations and the caller comparison. Keep the candidate open on missing, inconsistent or inconclusive required evidence. Repeat stale results after any fix.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Windows checks](../../verification/scenarios/windows.md) · [Benchmark checks](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
