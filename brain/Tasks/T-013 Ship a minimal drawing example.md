---
status: In progress
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-007, T-012]
owner: Pointer input worker
question:
reviewer:
---

## Outcome

A new user can read one short program and run it without understanding SDL or Vulkan.

## Scope

Build the pointer example as a separate mrknlib consumer. Keep interaction in the sample, and counters and stress tests in separate fixtures. Document the runnable scenario and prerequisites.

## Acceptance checks

- [ ] Build from a clean checkout with the documented command. Move the pointer and click. Inspect the centered rectangle and verify one color change per click.
- [ ] Repeat after resizing and restoring, including a non-default display scale where available. Escape and window close must each terminate cleanly.
- [ ] Inspect the sample imports for backend leakage. Add the commands, controls, failure case and proof location to the verification guide.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Reopened during the T-014 review of ac11e09. Two clicks between polls
produced one color change. Preserve each press in the snapshot and keep
the example short. Check one, two and three clicks in the same poll.
Recheck clipping, drag, resize, restore and both exits before closing.

From ac11e09 and the assignment above it, the library and sample worker
owns codex/t013-presses in mrkn-r1-c. The input fixture and instructions
worker owns codex/t013-press-checks in mrkn-r1-a. The independent rendered
probe uses codex/t013-press-replay in mrkn-r1-b. Keep device use serial.
Review the combined correction before advancing main and repeating T-014.

## Progress and verification

### Original single-press checks

The coordinator combined codex/t013-pointer at 521d59f and codex/t013-scenario
at 15b5efe. [The example](../../examples/pointer.jai) imports Basic and
mrknlib only. Its loop owns input, colors, drawing and shutdown. It exposes
no SDL or Vulkan state and includes no test code.

Independent reviewer review_pointer passed
`4cab8418a9dc7680e7d4a5f7be8e5be0d944efdd`. The reviewer followed the
[Windows pointer checks](../../verification/scenarios/pointer.md) from a
clean export. Jacket 0.47.0 compiled the example. The Vulkan run used
a GeForce RTX 2060 on Windows x64 build 26200.

The interaction worker and reviewer checked 12 positions and button states
at 640 by 360, then at 800 by 480 and again after minimizing and restoring.
All 36 full-client comparisons matched. At (120, 90) the blue rectangle
covered columns 88 to 151 and rows 70 to 109. A left press changed it to
orange. Drag and release kept it orange. The next press restored blue.
The clipped corner at (8, 7) measured 40 by 27 pixels. A disposable
change from pressed to held failed the color check.

A right-click left the color unchanged. A quick tap worked in the new
part of the larger window. The sample reads a Boolean snapshot per poll,
which cannot distinguish two presses received in that same poll.

Normal and minimized close requests exited 0. The sample ignored Escape
with SDL window ID zero. In a disposable copy the tester supplied the
window ID for that event. The sample handled Escape and exited 0. Physical
keyboard input was not tested. Neither connected display offered a
nondefault scale during these checks. Both reported 96 DPI.

Missing vertex and fragment shaders each led to exit 1 and a rebuild
instruction. Launching from the project root with both shaders worked.
Vulkan synchronization and lifetime validation reported no issues.
The consumer checks, board and 15 workspace tests passed. Local evidence
is under `verification/runs/T-013/` in `example/`, `scenario/`,
`interaction/` and `review/verdict.txt`.
