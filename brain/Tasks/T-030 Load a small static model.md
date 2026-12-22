---
status: Complete
priority: Normal
milestone: M6 3D cameras, meshes and models
depends_on: [T-029]
owner:
question:
reviewer:
---

## Outcome

A developer can load a documented static asset and display it using the mesh API.

## Scope

Support one bounded static format, initially a triangulated OBJ subset. Document accepted attributes and unsupported features. Leave skeletal animation and an asset editor out.

## Acceptance checks

- [x] Use a small authored fixture. Compare its vertex and index data, bounds and rendered orientation against equivalent directly supplied geometry.
- [x] Report malformed or unsupported faces with a useful diagnostic and release partial resources. Reload a valid model successfully.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified static model data, rendering, recovery and lifetime.

## Progress and verification

### Loader and example

model_example `651665d`, obj_loader `984e355` and model_checks
`7e4b0e6` combined over `164c29d`. Reproduce with the
[model guide](../../README.md#load-a-static-obj-model) and
[OBJ checks](../../verification/scenarios/model.md). See the local
reports under `verification/runs/T-030/` in `example/`, `loader/`
and `checks/`.

- The [documented subset](../../modules/mrknlib/README.md#static-obj-models)
  accepts positions, UVs and triangular faces with positive index
  pairs in files up to 1 MiB. Only referenced positions contribute
  to bounds. Each unique pair has one vertex, preserving UV seams.
  V flips to the top-left texture origin. One owner releases the CPU
  arrays after mesh creation. Copies borrow those arrays.
- The original 16-triangle cabin matches 26 hand-supplied vertices,
  48 indices and bounds (-1.5,-1,-1) to (1.5,1.5,1). Two loads
  survived reusing 32,768 temporary bytes. A deliberately merged
  seam gave 25 vertices. Reversing winding lost the green pixel
  at (351,160). The first rear reference mirrored an inclusive
  edge. Correcting the calculation for 64 right-edge ties kept
  zero RGB tolerance.
- A face on line 7 referenced missing UV 2. A quad on line 6
  exceeded three corners. Both returned empty models with line
  and cause. Reload succeeded. The loader rejected 52 invalid
  inputs. Digit checks exclude signs and leading control characters
  the integer parser accepted in the first draft.
- An initial 4,128-byte allocation came from trace formatting in
  the harness. See `loader/allocation-site.log`. Resetting temporary
  storage before snapshots left zero live bytes. Windows heap
  and handle counts returned to baseline after 500 cycles.
  Omitting table cleanup in a separate build failed the check.

### Independent review

review_obj_gpu and review_obj_api passed
`47a6cb3d3f79662705fc830601a9db8116e1f880` on Windows x64.
See `native/verdict.txt` and `offline/verdict.txt`.

- The directly supplied front, loaded rear and reloaded front
  matched 589,824 pixels. The front images were byte-identical.
  Vulkan on the RTX 2060 drew each 712-byte mesh with 48 indices
  at offset 520. Successful fence waits preceded each release.
  Six more frames swapped a second asset's seam while work was
  queued. All six images and retirements matched.
- The example at 640 by 400 and 800 by 480 preserved the sprite,
  all 488 lit glyph pixels and depth. Two and four edge pixels
  respectively fell within the predefined 0.02 pixel band per
  axis. Clearing depth early incorrectly covered the door and
  window. LF and CRLF checkouts produced identical captures.
- A second CPU caller loaded 66,048 distinct pairs, checked decimal
  limits, then verified recovery and file reopening after late
  failures. Independent memory checks returned to baseline. No
  physical allocator exhaustion test. Copies borrow both arrays.
- Mesh, camera, text and sprite checks, external imports, guide
  links, the task checker and 15 tests passed. The unactivated
  window ignored a synthetic Escape message. Window close passed
  on the unmodified client and Escape passed by targeted SDL replay.
