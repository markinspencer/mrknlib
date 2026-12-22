---
status: Complete
priority: Normal
milestone: M4 Shaders and render targets
depends_on: [T-022]
owner:
question:
reviewer:
---

## Outcome

A caller can draw to an offscreen target and display it in the same frame.

## Scope

Provide a bounded target scope, restore the previous viewport and drawing state, and handle resource transitions internally.

## Acceptance checks

- [x] Render asymmetric colored corners to a small target and sample it on screen. Check orientation, scale and unaffected draws after returning to the window.
- [x] Reject reading the active output as an input. Resize and release the target while work is pending and verify clean recovery.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

## Checkpoint

Verified the target, sampled window, recovery and queued resource lifetime on Windows Vulkan.

## Progress and verification

[Render targets](../../modules/mrknlib/README.md#render-targets) use
the existing texture handle. A scope clears in texels, draws with its
own effect state and restores the surrounding window on return.
Resize replaces the ID even at the same dimensions. Rebuild the
shaders when upgrading. Uploaded textures keep straight RGBA. A target
stores premultiplied RGBA8 and returns straight color before tinting.

The [target checks](../../verification/scenarios/targets.md) matched
all four 8 by 6 readbacks and 256,000 window pixels. The colored corners
stayed in place at both scales. The disk stored RGBA (81, 27, 18, 85)
and displayed RGB (93, 51, 54) over the window. The second target and
its window copy gave RGB (97, 51, 50). Disabling alpha correction
changed that pixel to (43, 33, 38) and failed the check. Restoring it
reproduced the original images. Native draws were 13, 5, 10, 5 and 2.
Both batched images matched the one-item-per-draw references exactly.

Sampling the active target, including a copy with altered dimensions,
returned a diagnostic naming `end_target`. Unfinished scopes discarded
the frame. New targets stayed unreadable and earlier contents survived.
Resize and release before and after submission invalidated old handles
immediately. The trace showed their storage survived through successful
fence waits. The next ordinary frame displayed the original yellow
sprite on blue.

Independent reviewers checked `cb4b4475a9f2c22e17b0d36d00f0bed7966ee473`.
Commands and evidence are under local `verification/runs/T-023/`.

- review_target_gpu passed the Windows Vulkan run in `native/verdict.txt`.
  The lighthouse showed the same scene at 2x and 8x before and after
  resize, minimize and restore. A simulated out-of-date result after
  real presentation kept target writes without replay. A simulated
  framebuffer failure kept the original target. A shader-free clear,
  missing effect and 26-target chain recovered. The earlier frame guards
  and visual regressions passed. All 97 Vulkan instances on the RTX 2060
  had active validation with no warnings, errors or hazards.
- review_target_api passed in `api-review/verdict.txt`. Independent
  comparisons covered 2,322,999 target-related pixels, 384 RGBA texels
  and 2,073,600 effect pixels. All 22 callers built. External imports,
  16 privacy probes, shader checks, 135 links, the checker and all 15
  workspace tests passed. Display scale was 100%. The keyboard probes
  addressed events to their own windows. Device failures were simulated.
