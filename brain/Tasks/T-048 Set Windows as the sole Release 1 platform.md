---
status: Complete
priority: Normal
milestone: Project setup
depends_on: [T-004]
question:
reviewer:
---

## Outcome

Release 1 requires a verified Windows candidate on both Vulkan and Direct3D 12.

## Scope

Update the plans, setup guidance, release prompt and affected task dependencies.
Keep the nine milestones, independent reviews and all other product requirements.
Leave development paused.

## Acceptance checks

- [x] Confirm the public setup instructions and all active release documents agree on Windows.
- [x] Check that the 39 indexed tickets stay Ready and every review still gates downstream work.
- [x] Verify T-045 requires T-042 and evidence from both Windows renderers.
- [x] Run the workspace checks, resolve internal links and obtain independent review.

## Context

This decision supersedes the platform scope recorded in T-004. [T-043](../Archive/T-043%20Verify%20Linux%20on%20Vulkan.md)
and [T-044](../Archive/T-044%20Verify%20macOS%20through%20MoltenVK.md) retain their original IDs as historical notes outside the active board.

## Human input

## Progress and verification

The original board at `3f755f0` had 47 notes and 41 release tickets.
The checker and all 15 workspace tests passed before the change.

All 39 indexed tickets were Ready and unclaimed. The dashboard filter excludes
the two archived notes. A dependency traversal held each of the nine reviews
in turn and confirmed that downstream work stayed blocked. Holding T-042
also blocked T-045. The release checklist requires actual output from both
Windows renderers on the same candidate.

The workspace checker accepted 46 task notes, all 15 regression tests passed
and 208 internal links resolved. The Windows setup commands were unchanged.
The optional Unix commands now live in the workspace verification guide.

The independent Windows scope reviewer passed tree
`eec4945a27aa2afe75083e8a82c52cb50940d73e` before this closure record.
The reviewer found no blocking issues in the platform requirements, archived
IDs, verification gates or launch prompt. This was a planning change only.
Actual rendering checks remain part of future development.
