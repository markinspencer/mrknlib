---
status: In progress
priority: High
milestone: M10 Baselines
depends_on: [T-054]
owner: First-use callers and Windows reference
question:
reviewer:
---

## Outcome

A Jai developer can go from an empty project to a responsive window, draw a sprite and fix a mistake using only the public guide. A more advanced caller can add a 3D scene without replacing the loop.

## Scope

Design the [developer experience](../Plans/Release-2.md#developer-experience) from the caller's point of view. Keep two small external projects with generated data. Use a pointer demo for first use and an indexed scene with instancing, a measured overlay and host events for integration. Compare two complete call sequences in disposable Jai examples before choosing one.

## Acceptance checks

- [ ] Run the Release 1 examples against their own revision in a path with spaces on both backends. Record commands, copied files, resource ownership, input, images, draw counts and diagnostics. Include a missing asset and a skipped frame. Keep this evidence for comparison.
- [ ] Starting with a blank main file, try each proposed sequence for opening a window, polling, drawing and closing. Add a sprite, correct a bad asset path and recover from a rejected draw. Sketches must show actual cleanup and error handling. Record which steps require a lookup or a guess.
- [ ] Extend the chosen form with a camera, solid and textured meshes, repeated objects and an overlay. Check that argument order, units, defaults, error results and resource lifetimes are predictable across 2D and 3D. Show what the caller can omit and what stays under its control.
- [ ] Give T-058 both attempts and the reasons for choosing one. Map each observed problem to a release ticket and an observable outcome. Keep reference data separate from editable example code. Neither project may require a game checkout.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Pointer checks](../../verification/scenarios/pointer.md) · [Geometry checks](../../verification/scenarios/geometry.md)

## Human input

## Checkpoint

Start at c143b5a. first_use owns the public guide and two external
projects on codex/r2-first-use. reference_windows owns the Release 1
replay and toolchain checks on codex/r2-reference. Use the original
761be08 Windows sources and retain separate comparison data. Keep
API experiments isolated from the production library. The reference
run has the first exclusive desktop assignment.

## Progress and verification
