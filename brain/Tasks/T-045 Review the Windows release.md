---
status: Complete
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-042]
owner:
question:
reviewer:
---

## Outcome

A fresh reviewer can verify the complete release from the recorded candidate and a clean checkout.

## Scope

Audit the indexed tickets and check that T-042 covers Vulkan and Direct3D 12 on the same Windows release candidate. Recheck stale evidence after fixes. This review does not publish anything.

## Acceptance checks

- [x] Verify every earlier release ticket, review and in-scope follow-up. Reject missing Windows backend runs, unexplained differences and unverified API or performance claims.
- [x] Compare the documented public examples and commands with actual results. Report the verified revision, evidence for both Windows renderers, limitations and remaining decisions. Leave the checkout local.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

Use the [Windows verification checklist](../Plans/Specification.md#windows-verification-checklist) for both renderers.

## Human input

## Checkpoint

Release 1 passed the Windows audit on 761be08. All 39 tickets and nine milestone reviews are complete.

## Progress and verification

### Windows Release 1

All three independent reviewers passed the same source revision
`761be0835c0f784cf1ea2663028c60ae75ad6a67` and the task records
at `22dbeac8f712834904dacd10d2357520bf4cd8fb`. Only T-042 and
T-045 changed after the source revision. See the
[paired Windows runs](T-042%20Verify%20Windows%20on%20both%20backends.md)
and the [repeatable checks](../../verification/scenarios/windows.md).
Commands, logs and captures stay local under `verification/runs/`.
The three reports below are under `T-045/`.

### Independent checks

- audit_release_board, `tickets/verdict.txt`, PASS. All 38 earlier
  accepted revisions are ancestors of the candidate. The 86 original
  checks, prerequisites, eight earlier milestone reviews and follow-up
  evidence are accounted for. See `tickets/tickets.tsv`. The review
  traced the queued-click correction in T-013 and T-014, text clipping
  in T-026 and the Windows PowerShell playback correction in T-042.
  Only the new runs on the corrected candidate count for release.
  The task checker and 15 workspace tests passed on both revisions.
  All 791 local links and anchors resolved. The reviewer also verified
  external imports and detected a changed glyph advance.
- audit_release_clients, `native/verdict.txt`, PASS. A clean detached
  checkout matched all 191 files. A separate Jai consumer and all
  14 examples ran on Windows x64. Default selection used Vulkan.
  Both explicit selections passed. All 55 example and 12 startup
  images per renderer matched. The two lighthouse views and the
  resized cabin with its overlay agreed on both renderers.
  The 1,000-rectangle grid took one draw. The forced split submitted
  12, 12 and 6 vertices. All 23 new Direct3D shutdown records showed
  completed fences and zero device references. Vulkan validation
  reported no errors. Missing loader and unsupported device checks
  failed explicitly and recovered. Windows PowerShell 5.1 playback
  passed on each renderer and rejected the missing WAV.
- audit_release_costs, `evidence/verdict.txt`, PASS. The reviewer
  checked actual images, draw parameters, audio samples and all
  ten timing files from T-042. All 48 2D images, 192 target texels and
  51 geometry images per renderer matched exactly. Eight corrected
  playback runs covered overlap, gain, stop and restart. Damaged
  samples failed the controls. All 1,824 reported values reproduced
  from 29,160 measured frames. At 10,000 objects in full view,
  instancing took ten draws instead of 10,000. Sparse culling
  submitted 1,000 visible objects in one draw with identical pixels.
  Full-view Direct3D 12 frame p95 rose in all six pairs. The median
  increase was 1.9473 ms while both means were about 16.64 ms.
  Vulkan's corresponding p95 change was +0.0144 ms. The T-042
  table uses all six pairs. The two order groups in the local
  geometry report describe which path ran first within each round.
  The review also reproduced 204 table values from T-032 through
  T-035, T-041 and T-042.

### API and limits

The examples use the same public drawing code on both renderers.
The caller owns the loop. The library preserves draw order and
retires resources after the GPU finishes. No reviewed caller needed
native handles. Keep the scalar path and leave instancing and
culling optional. Validation and projection still cost CPU time.
The sparse view needs fewer commands and less geometry. The runs
do not establish a general frame rate gain or GPU duration.
Single-frame waits, peak buffer capacity and copies per voice are
costs to measure before changing the API.

Checks used one Windows 11 x64 host with a GeForce RTX 2060,
100% scale and 60 Hz presentation. Vulkan synchronization and
lifetime validation ran. The optional Direct3D debug layer returned
`0x887A002D`. Windows reported the elevation request canceled
before DISM started. Direct3D checks used actual output, HRESULTs,
fences and remaining device references. The faults were simulated.
Input used addressed events. Audio used synthetic SDL
disk output and a silent device check. Physical input, speaker
output, latency and other display scales remain untested.

The T-009 written review followed the initial local commit and
preceded its push. The T-010 verdict file was saved after its push.
The live verdict time could not be established. The M1 audit
confirmed matching artifacts. The final audit checked
71 later verdict hashes against the original records.

The nine milestones passed. No blocking issue or product decision
remains. Verification artifacts stay local. The user authorized
pushing verified main to the existing remote. No release was
published.
