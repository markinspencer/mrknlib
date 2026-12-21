---
status: Ready
priority: Normal
milestone: M1 Window, input and drawing
depends_on: [T-005]
owner:
question:
reviewer:
---

## Outcome

A clean build produces the shader artifacts for the first rectangle.

## Scope

Select DXC by its actual capabilities. Compile vertex and fragment entry points to SPIR-V and document the binding and vertex layout. Defer DXIL to M9.

## Acceptance checks

- [ ] Compile both stages from source without stale outputs and validate their SPIR-V with a validator. Record the selected compiler version.
- [ ] Introduce a broken shader in a disposable input. Confirm the build identifies the stage and location and cannot use a previous artifact as success.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

## Progress and verification
