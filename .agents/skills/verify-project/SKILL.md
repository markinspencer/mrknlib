---
name: verify-project
description: Verify an authorized change on the actual project surface, collect repeatable evidence, or establish the first verification scenario for a runnable feature.
---

# Verify the project

Read the [project rules](../../../AGENTS.md) and [verification guide](../../../verification/README.md).
Use the smallest set of scenarios that covers the changed behavior and its callers.

## Launch

Find the documented command, fixture and entry point that a user or downstream caller
uses. Prefer the project's existing harness. Isolate mutable data, build outputs and
ports. Use a disposable copy for destructive fixtures. A read-only request permits
inspection and non-mutating checks only.

## Check readiness

Confirm the running target matches the change, reaches a usable state and reads the
intended input. Establish a baseline before fixing a defect or claiming an improvement.
For a library, drive the public API from a minimal consumer. For workspace changes,
follow [the workspace scenario](../../../verification/scenarios/workspace.md).

## Exercise the behavior

1. Match each acceptance check to an action and an observable result. Exercise the
   changed path, a relevant failure case and the closest unaffected behavior.
2. Check outputs or side effects directly. For performance work, compare repeated
   equivalent runs with correct outputs. Preserve useful before and after evidence.
3. Diagnose misses and recheck after each fix. Repeat affected checks on the combined
   result. A blocked, skipped or inconclusive check cannot pass.

## Evidence and cleanup

Record the tested revision or files, command or action, expected and actual results,
and a stable evidence reference in the task. Keep large artifacts in the local run
folder. Redact private data. Stop only processes you started, remove your disposable
inputs and confirm the evidence still exists. Hand the result to an independent reviewer
when required. Record what you could not verify.

## Extend coverage

When an authorized change introduces a runnable surface, discover the actual commands
and add a scenario to the verification guide in the same change. Prove it from a clean
start before treating it as coverage. Update stale scenarios against the original
acceptance criteria. If the product regressed, fix the product or report the gap.
