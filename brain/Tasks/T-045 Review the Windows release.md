---
status: In progress
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-042]
owner: Independent Windows release review
question:
reviewer:
---

## Outcome

A fresh reviewer can verify the complete release from the recorded candidate and a clean checkout.

## Scope

Audit the indexed tickets and check that T-042 covers Vulkan and Direct3D 12 on the same Windows release candidate. Recheck stale evidence after fixes. This review does not publish anything.

## Acceptance checks

- [ ] Verify every earlier release ticket, review and in-scope follow-up. Reject missing Windows backend runs, unexplained differences and unverified API or performance claims.
- [ ] Compare the documented public examples and commands with actual results. Report the verified revision, evidence for both Windows renderers, limitations and remaining decisions. Leave the checkout local.
- [ ] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

Use the [Windows verification checklist](../Plans/Specification.md#windows-verification-checklist) for both renderers.

## Human input

## Checkpoint

Audit release candidate 761be0835c0f784cf1ea2663028c60ae75ad6a67
against the T-042 evidence on main 290bd65. audit_release_board
checks all prior tickets, corrections and milestone reviews.
audit_release_clients owns the Windows desktop and checks the
documented examples and clean builds. audit_release_costs checks
measurements, audio and evidence for both renderers. All three
reviewers are read-only. Keep the source revision fixed and
resolve any blocking findings before closing the release.

## Progress and verification
