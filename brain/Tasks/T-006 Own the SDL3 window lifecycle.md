---
status: Complete
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-005]
owner:
question:
reviewer:
---

## Outcome

A caller can open, resize, close and reopen one window.

## Scope

Isolate SDL3 startup, window creation, close requests, logical size and drawable pixel size. Keep platform handles internal.

## Acceptance checks

- [x] Open a resizable window, change its size, minimize and restore it. Observe the reported sizes and responsiveness on each transition.
- [x] Request close, shut down and open another window in the same process. Exercise an initialization failure and check cleanup.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

The user reconnected Windows and authorized worker commits on local branches,
followed by coordinator merges and pushes of verified work to origin/main.
Two 32-bit displays are available. The previous WinDisc failure remains below.

## Checkpoint

Merged work/t006-window at f2a60fd. Native desktop verification passed on Windows build 26200. The earlier display blocker is resolved.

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

After reconnection, the window worker ran the [window scenario](../../verification/scenarios/window.md)
three times, including a clean optimized build, at 7e989e7. The invalid driver
failed by name. Retry opened at 400 by 240. Resize and restore reported 520 by
320. Both minimizes returned zero drawable area. The close request latched
until shutdown. The next window opened at 360 by 200 and closed while minimized.

Independent reviewer review_native passed merge f2a60fdd86ceccac040b1005c2171ae5f345e3a7
from a clean export. Native client sizes matched, the standalone consumer and
failure path passed, and 50 notes and 15 tests passed. Both displays were at
100% scale. No mixed-DPI or rendering claim. See the local logs in
`verification/runs/T-006/review-native/` and `verification/runs/T-006/native/`.
