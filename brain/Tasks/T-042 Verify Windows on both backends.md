---
status: In progress
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-041]
owner: Windows release verification team
question:
reviewer:
---

## Outcome

A clean Windows machine can run the complete public surface on Vulkan and Direct3D 12.

## Scope

Exercise both backend selections on the same candidate. Capture actual output and diagnostics. Check examples without private tool paths.

## Acceptance checks

- [ ] Run the full Windows verification checklist separately on Vulkan and Direct3D 12. Record actual renderer identity and compare both outputs to references.
- [ ] Exercise explicit backend failure and validate that selecting one backend does not require the other at runtime. Record audio and performance checks.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

Follow the [Windows verification checklist](../Plans/Specification.md#windows-verification-checklist).

## Human input

## Checkpoint

Begin on main 26952f4. release_audio owns portable audio checks
in mrkn-r1-a on codex/t042-audio. release_guide checks the public
instructions in mrkn-r1-b on codex/t042-guide. release_clients
checks clean consumers and dependencies in mrkn-r1-c on
codex/t042-clients. Reserve the display for one tester at a time.
Use fresh independent reviewers for the full checklist, including
images, failures, sound and matched timings, on one integrated
revision. Keep that revision fixed for the final audit.

## Progress and verification
