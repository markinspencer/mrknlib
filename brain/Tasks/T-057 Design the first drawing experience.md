---
status: Complete
priority: High
milestone: M10 Baselines
depends_on: [T-054]
owner:
question:
reviewer:
---

## Outcome

A Jai developer can go from an empty project to a responsive window, draw a sprite and fix a mistake using only the public guide. A more advanced caller can add a 3D scene without replacing the loop.

## Scope

Design the [developer experience](../Plans/Release-2.md#developer-experience) from the caller's point of view. Keep two small external projects with generated data. Use a pointer demo for first use and an indexed scene with instancing, a measured overlay and host events for integration. Compare two complete call sequences in disposable Jai examples before choosing one.

## Acceptance checks

- [x] Run the Release 1 examples against their own revision in a path with spaces on both backends. Record commands, copied files, resource ownership, input, images, draw counts and diagnostics. Include a missing asset and a skipped frame. Keep this evidence for comparison.
- [x] Starting with a blank main file, try each proposed sequence for opening a window, polling, drawing and closing. Add a sprite, correct a bad asset path and recover from a rejected draw. Sketches must show actual cleanup and error handling. Record which steps require a lookup or a guess.
- [x] Extend the chosen form with a camera, solid and textured meshes, repeated objects and an overlay. Check that argument order, units, defaults, error results and resource lifetimes are predictable across 2D and 3D. Show what the caller can omit and what stays under its control.
- [x] Give T-058 both attempts and the reasons for choosing one. Map each observed problem to a release ticket and an observable outcome. Keep reference data separate from editable example code. Neither project may require a game checkout.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Pointer checks](../../verification/scenarios/pointer.md) · [Geometry checks](../../verification/scenarios/geometry.md)

## Human input

## Progress and verification

The first-use guide compares two complete Jai callers. The explicit frame
owner keeps pointer state local and separates drawing errors from a failed
presentation. The callback handled cancellation but needed a flag for
recovery. Carry the owner into the T-058 trial. The library still uses the
Release 1 API.

- `reference_windows` replayed all 14 examples at Release 1
  `761be0835c0f784cf1ea2663028c60ae75ad6a67` in a path with spaces.
  Vulkan and Direct3D 12 matched 69 captures each and 26 traced captures.
  Native arguments agreed. Both skipped 12 attempts while minimized
  without submitting and resumed. The missing atlas failed by name and
  the same executable recovered in the right directory.
- `first_use` built the pointer from an empty program both ways. Each
  recovered from a missing BMP and a rejected scale. Stale cancellation
  and presentation failed without ending a later frame. The public and
  trial scenes matched after zoom, resize and restore. Four draws included
  the measured 168 by 26 label. All 32 cross-renderer image pairs matched.
- [First-use guide](../../verification/scenarios/first-use.md) records both
  attempts, guesses, proposed calls and checks for T-064 through T-073.
  [Release 1 results](../../verification/reference/release-1.md) link to
  the replay and RGB hashes. The separate experimental import lives with
  the first-use evidence under `lab/mrknlib`.

Combined `cc6785d503511bb90fa56007b82413a4113073b0` over
`a28ae0a4dfa3742cce4bf745d0b2eafdbc79365c` integrates the reference at
`6c37db1149f7a39cd44026625f98f57be1fb1153` and callers at
`1a5a47f7beb8eb0d238f3bd49ff2dcefa48a798a`.

Independent PASS from `reference_review` for the pinned builds, traces,
decoded RGB, documents and negative controls. The clean archive passed
all 15 tests and the checker for 73 notes. Independent PASS from
`first_client_review` for the live projects and both designs. The reviewer
verified all 76 new captures and 64 worker captures against the expected
pixels. Checking `owner.id` separately from the error was unfamiliar.
The guide explains it. T-058 will test this with a fresh reader.

Use `verification/runs/T-057/<role>/verdict.txt` for commands and raw
evidence. The two worker records stay with their worktrees and the
reviewer records with the main checkout. Inputs were synthetic at 96 DPI.
Every program closed on request. Escape passed through queued SDL events.
A background key message was inconclusive. Sound checks covered idle
and fallback drawing with silent disk output. Vulkan validation passed
after cache creation. The Windows Direct3D 12 debug layer was unavailable
(0x887A002D). Shutdown fences matched and device references reached zero.
