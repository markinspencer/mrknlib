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

Verify the full feature set, developer workflow and performance of one Windows candidate on both renderers.

## Scope

Run the Windows checklist and all Release 2 scenarios on a clean candidate. Use the same host, binaries built from the same revision, settings and fixtures. Keep the report local and exclude private consumer assets.

## Acceptance checks

- [ ] Record source and toolchain identities, actual backend, hardware, diagnostics and exact commands. Build the current T-057 projects and the T-073 example. Follow the documented first-run path from an empty output directory. Check failures, resize, shutdown, input and audio alongside rendered output.
- [ ] Run the full Windows checklist and the additional geometry, upload, frame-reuse and API checks. Inspect actual captures on both backends. Compare equivalent settings against the reference images. Check the current defaults and new modes against their own expected results. Verify each changed public call has migrated examples, tests, benchmarks and documentation where used.
- [ ] Run T-056 against the preserved baseline. Save raw evidence, per-backend verdicts, remaining limitations and the caller comparison. Keep the candidate open on missing, inconsistent or inconclusive required evidence. Repeat stale results after any fix.
- [ ] Replay the timing, PNG, JPEG, default font, named colors, TrueType, scope and distinct-mesh checks. Match the [tracker](../Plans/Parity.md) to the actual public examples. Record partial formats and later targets separately. Confirm Release 2 works with the single-slot default.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Windows checks](../../verification/scenarios/windows.md) · [Benchmark checks](../../verification/scenarios/benchmark.md)

## Human input

## Checkpoint

## Progress and verification
