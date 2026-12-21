---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-005]
owner: SDL window
question:
reviewer:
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

## Checkpoint

Release 1, Windows. The window worker owns the platform code in mrkn-r1-a
and the desktop for window tests. A separate worker in mrkn-r1-c owns
the public lifecycle fixture and verification instructions. Both start
from the verified T-005 sources at eceee5f. Combine on main, verify
resize, minimize, restore, close, reopen and partial failure, then review.

## Progress and verification
