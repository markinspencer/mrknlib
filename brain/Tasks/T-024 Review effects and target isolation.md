---
status: Complete
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-023]
owner:
question:
reviewer:
---

## Outcome

A reviewer can verify custom drawing without state leaking to the next draw.

## Scope

Check a public consumer using an effect and a target. Keep backend-specific barriers and shader bindings private.

## Acceptance checks

- [x] Inspect target output, the composed screen and the following default frame. Require the expected colors at all three stages.
- [x] Run the invalid-binding and feedback cases with diagnostics. Verify subsequent drawing still passes M3 coverage.
- [x] Record the independent reviewer, exact revision, evidence and verdict. Resolve findings and recheck affected work before closing this review.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Milestone four passed independent review on Windows Vulkan. See the three verdicts below.

## Progress and verification

Independent reviewers checked `442d9f3cc66a8d93ee3e65af76c40545a49b18df`
against M3 `b14a3fe`. The source matched T-023. Commands, clean
exports and verdicts are under local `verification/runs/T-024/`.

### Custom effect and target

m4_scene passed the external program in `scene/verdict.txt`. It used
only the public module to draw. A separate probe read the stored bytes
and captured the window. The custom HLSL effect inverted green, moved
the channels and multiplied by caller parameters.

| Sample | First parameters | Second parameters |
| --- | --- | --- |
| Target RGBA at (4, 1) | 72, 30, 48, 85 | 36, 60, 12, 85 |
| Window RGB at (72, 64) | 98, 86, 88 | 62, 116, 52 |
| Restored window sprite RGB at (192, 16) | 219, 24, 216 | 219, 24, 216 |

The next ordinary frame showed a disk with RGB (68, 53, 120) on
(30, 60, 90) and two unchanged sprite texels. Every one of the 240
target texels and 405,504 window pixels matched. The same program
without readback recorded the same 12, 12, 2, 10, 10 and 2 draws.
Substituting the stock tint failed at (4, 1). Rebuilding the custom
effect reproduced every image.

### Failure and recovery

The [shader build](../../verification/scenarios/shaders.md) rejected
binding 13 and preserved the four ordinary modules. A missing effect
named its file and build command. All 51,840 pixels in the next ordinary
frame matched. Sampling the active target through a copy with different
dimensions failed with guidance to call `end_target`. The next valid
sprite cleared the error and drew inside the same scope.

m4_regress passed in `regress/verdict.txt`. After a rejected binding,
missing effect and feedback error, the same window and uploaded textures
drew 12 mixed M3 frames. All 1,105,920 pixels matched. The 36 mixed
captures across three runs and all 15 lifetime images matched M3 byte
for byte. All 67 submissions in the lifetime check completed before
reuse. The earlier pointer, camera, texture, frame and shader checks
passed. Simulated reset, acquire, submit and present failures waited
on 1, 1, 2 and 3 accepted fences before the independent safety checks.

### API, costs and verdict

m4_audit passed in `audit/verdict.txt`. It independently matched both
custom runs, the native traces and the earlier review hashes. The public
API hides barriers and bindings. Clean external imports, all 22 callers,
35 privacy probes, six shader modules, 10 rejected effects and recovery,
156 links, the board checker and all 15 workspace tests passed.

The x64 batch record grew from 16 to 48 bytes. The 1,000-rectangle
case still used one draw and 216,000 bytes of vertex storage. In M7
measure the cost of batch storage, linear texture lookups, retained
buffers, waits and up to 12 pipeline variants. No timing claim here.

All three reviewers passed M4 with no blocking findings. All 126 Vulkan
instances had synchronization and lifetime validation active with no
warnings, errors or hazards. Evidence covers one Windows RTX 2060 at
100% scale. Keyboard automation used targeted SDL events and device
errors were simulated. All reviewers released their workspaces and the
desktop. No implementation changes were needed during review.
