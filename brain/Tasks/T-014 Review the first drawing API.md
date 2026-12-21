---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-013]
owner:
question:
reviewer:
---

## Outcome

A fresh reviewer can reproduce the public sample and the batching evidence.

## Scope

Review the complete first milestone using Vulkan on Windows. Record any gaps in rendered output or input behavior.

## Acceptance checks

- [x] Rebuild the sample from its instructions. Compare pointer tracking and color changes with the documented behavior.
- [x] Inspect the 1,000-rectangle image and native counts. Reject hidden dependencies on SDL3 or Vulkan in the consumer.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

M1 passed at 66177e0 after the T-013 correction. Windows Vulkan was the only renderer in scope. T-015 starts the math milestone.

## Progress and verification

Reviewers found that two complete left clicks between polls toggle the
sample only once. The SDL event replay started blue for each case.
Zero, one, two and three clicks produced blue, orange, orange and orange.
Two clicks should return to blue. See the local evidence in
`verification/runs/T-014/design/events.log` and
`verification/runs/T-014/windows/queued.log`. The real Vulkan capture
showed orange at (423, 208) after two clicks. The expected color was blue.

### Independent repeat

The first review by m1_native, m1_design and m1_audit held ac11e09.
The coordinator reopened T-013. Its corrected consumer and input fixture
passed fresh review at b511619. The documentation change on
codex/t014-status at ee84743 links the planning pages to the current
example and module guide.

The new reviewers passed `66177e0a81bfb60936f4ec761b4c2c5e26bfd1e2`.
Their local verdicts, commands, captures and logs are under
`verification/runs/T-014/`.

- m1_native_final in `windows-final/` rebuilt the consumer and pointer
  example in a clean export. On Windows x64 build 26200, Vulkan on the
  RTX 2060 matched all ten grouped-click frames and 36 ordinary interaction
  checks. At the original failure location two clicks now leave blue.
  Resize, restore, both close routes, addressed Escape, shader failure
  and recovery passed. Input, window, clear, rectangle and frame checks
  passed with no Vulkan validation errors. The environment query reported
  the T-005 registry warning. The configured layer path worked. All 82
  frame cycles and four simulated interruption probes passed. Real driver
  loss was not induced.
- The native trace for the seven batching cases recorded 1, 1,000, 5, 1,
  1, 3 and 0 draws. All 672,000 RGB pixels matched. The large grid took
  one draw. A capacity of two split the five overlapping draws in order.
  This establishes command counts. M7 will measure frame times.
- m1_arch_final in `design-final/` reviewed the simple public loop, input
  snapshots, ordering and resource lifetime. The example imports Basic
  and mrknlib. No backend handles cross the public boundary. The single
  frame in flight and retained geometry buffers warrant measurement as
  workloads grow.
- m1_audit_final in `audit-final/` checked the review evidence and
  integration history. The saved T-009 verdict followed the first local
  commit and preceded the push. The T-010 verdict file was finalized
  after its push. Its earlier live verdict time could not be independently
  dated. All reviewed artifacts matched. The coordinator now records a timestamp and
  the verdict hash before advancing main.

The board and 15 tests passed. Both monitors used 100% scaling. Native
close requests and window-addressed SDL Escape were exercised. Physical
keyboard input and higher display scales remain unverified. No release
was published.
