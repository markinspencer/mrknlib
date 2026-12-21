---
status: Needs human input
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-005]
owner: Release coordinator
question: Can you reconnect to and unlock the Windows desktop running Codex for the display checks?
reviewer: User
---

## Outcome

A caller can open, resize, close and reopen one window.

## Scope

Isolate SDL3 startup, window creation, close requests, logical size and drawable pixel size. Keep platform handles internal.

## Acceptance checks

- [ ] Open a resizable window, change its size, minimize and restore it. Observe the reported sizes and responsiveness on each transition.
- [ ] Request close, shut down and open another window in the same process. Exercise an initialization failure and check cleanup.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

The Codex session is disconnected. Windows reports WinDisc at zero bits per
pixel. Native SDL startup returns "No displays available." Reconnect the
same desktop and leave it active for the window and graphics runs. T-009
passed independently. The remaining ready tickets depend on T-006.

## Checkpoint

Release 1, Windows. The coordinator holds a single combined, uncommitted
candidate in the attached mrkn-r1-b worktree. The index on a2399e6 has tree
`6ae94481262c029f505a150f9c5b6ed36d20034f`. Both writers and the reviewer
finished. The original parts in mrkn-r1-a and mrkn-r1-c are already included.
The ignored recovery patch is `verification/runs/T-006/combined.patch` in
the main checkout. Do not reapply it to the combined tree.

After reconnection, confirm the session has a display, reconcile the
worktree and tracker and run `verification/scenarios/window.md` in mrkn-r1-b.
Use the T-005 setup script in the main checkout for this host. Obtain an
independent verdict on the native run and verify the integrated files
against current main before committing. Then dispatch T-007 and T-008.

## Progress and verification

- The native fixture built with Jacket 0.47.0 and SDL 3.4.22. The invalid
  driver reported an initialization failure and the closed-state checks
  passed. The next open failed with no display and the fixture exited 1.
  See `verification/runs/T-006/window.log` and `display-before.txt`.
- The offscreen debug and optimized probes recovered from failed driver
  selection and failed window creation. Both left SDL uninitialized.
  Offscreen resize from 400 by 240 to 610 by 360, double close, reopen at
  450 by 250 and existing SDL events passed. These checks do not prove
  native resize, minimize, restore, close requests or presentation.
  The T-005 consumer still passed without the graphics environment.
  See `offscreen.log`, `consumer.log` and `privacy-verified.log` in the same folder.
- Reviewer t006_review found no code or test defects in tree d739060f and
  confirmed the same T-006 changes in tree 6ae94481 after T-009. The
  reviewer reproduced the display failure. The native verdict remains
  blocked. See `verification/runs/T-006/review/verdict.txt`. The coordinator
  rebuilt the combined fixture and shaders and ran the standalone consumer.
  See `verification/runs/T-006/combined-build.txt`.
