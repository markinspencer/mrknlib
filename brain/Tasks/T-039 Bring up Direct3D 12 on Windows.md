---
status: In progress
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-038]
owner: Windows backend team
question:
reviewer:
---

## Outcome

A Windows caller can select Direct3D 12 explicitly and present frames.

## Scope

Add the native device, queues, swapchain, synchronization, lifetime management and DXIL build path. Keep Vulkan selectable on the same machine.

## Acceptance checks

- [ ] Confirm which backend actually ran. Inspect distinct clear colors, resize, minimize, restore and shutdown with diagnostics enabled where available.
- [ ] Exercise initialization failure. An explicit backend request must report failure rather than silently running a different backend. Verify Vulkan still starts.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

The user approved requesting an administrator prompt to install
Windows Graphics Tools for Direct3D 12 diagnostics. Both the
system and isolated SDK builds initially reported 0x887A002D.
Keep restarts disabled. Check the actual debug interfaces again
and repeat affected tests after setup.

## Checkpoint

Start from M8 approval 4465797. dx_device owns the native
Direct3D 12 module and synchronization in mrkn-r1-a on
codex/t039-device. dx_select owns selection, shared draw data and
the DXIL build in mrkn-r1-b on codex/t039-select. dx_checks owns
the guide and caller in mrkn-r1-c on codex/t039-checks.
Serialize hardware use, first dx_device then dx_checks. Verify
both backends, explicit failures and recovery, actual clear colors,
resize, minimize, restore and shutdown on the combined revision.
Obtain independent review before porting geometry.

## Progress and verification
