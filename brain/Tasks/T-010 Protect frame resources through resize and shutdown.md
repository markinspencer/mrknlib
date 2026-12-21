---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-008]
owner: Frame lifetime worker
question:
reviewer:
---

## Outcome

Frames can repeat and presentation can recover from a changing window size.

## Scope

Track in-flight work, acquire and present outcomes, safe resource reuse, zero-sized surfaces and partial teardown. Keep the initial strategy simple.

## Acceptance checks

- [ ] Run repeated frame cycles while resizing, minimizing and restoring. Confirm that zero-sized surfaces suspend drawing and a visible frame returns.
- [ ] Close with work in flight and repeat startup. Check validation output for lifetime and synchronization faults and record unavailable diagnostics.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The frame worker owns Vulkan resource lifetime, resize handling and
library documentation on work/t010-frames in mrkn-r1-c. The fixture
worker owns the Windows cycle test and verification guide on
work/t010-checks in mrkn-r1-a. Both start from 312c1e8.
Verify repeated presentations, zero-area suspension, actual images
after size changes, immediate shutdown and restart with synchronization
and lifetime validation active. Serialize desktop tests. The coordinator
integrates both branches for fresh review.

## Progress and verification
