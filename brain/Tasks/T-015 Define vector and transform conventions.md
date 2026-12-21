---
status: Complete
priority: Normal
milestone: M2 Math and cameras
depends_on: [T-014]
owner:
question:
reviewer:
---

## Outcome

Callers can compose and invert 2D transforms predictably.

## Scope

Define minimal vector and matrix operations, units, handedness and multiplication order. Document tolerances and invalid inputs.

## Acceptance checks

- [x] Check identity, translation and a known rotation with expected point values. Verify a noncommuting transform pair catches reversed multiplication.
- [x] Round-trip points with an inverse within the stated tolerance. Verify that singular matrices produce the documented failure.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

The reviewed public transforms passed at ba6868a. Camera conversion can use these coordinate conventions.

## Progress and verification

The coordinator combined codex/t015-transform at 7717330 with
codex/t015-fixture at f7d1ae9. The [transform scenario](../../verification/scenarios/transforms.md)
starts from (2, -3). A clockwise quarter turn then translation by (7, 5)
produced (10, 7). Reversing the order gave (-2, 9). Three points mapped
through a reflected, scaled, translated basis and back within 0.0001
per component. Uniform scales of 1e-24 and 1e24 remained invertible.

Zero scale, parallel columns, nonfinite inputs and overflow returned the
identity and false. All 16 deliberate errors failed the fixture, including
reversed composition. Renaming a private helper passed. The separate caller
checked 28 boundary cases under default and optimized builds. At very large
offsets such as 2 to the power of 70, rounding can lose a whole unit.
The tolerance applies to the stated fixtures.

Fresh reviewers passed `ba6868ad98667ed7b0d7f3335b39cbdd5052a234`
on Windows x64 with Jacket 0.47.0. Local evidence is under
`verification/runs/T-015/`.

- review_transforms in `review/` verified the guide, clean external
  consumer, invalid cases, private names, board and 15 workspace tests.
- t015_oracle in `oracle/` compared 2,313 point results against exact
  rational arithmetic for modest inputs. The largest component error
  was 0.000000954.
- t015_windows in `windows/` checked the original Vulkan sample.
  The 36 ordinary states and 10 grouped-click cases matched. All 49 PNGs
  matched the M1 captures. Both displays were at 100% scale, with
  window-addressed Escape and no physical keyboard input.
