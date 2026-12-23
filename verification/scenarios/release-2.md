# Release 2 on Windows Vulkan

Use this checklist for the [R2 milestone](../../brain/Plans/Release-2.md), including
queued work. It defines R2 acceptance wherever a shared guide or an older
checkpoint describes both renderers or a full comparison. Use the complete
[two-backend Windows checklist](windows.md) for [R2b](../../brain/Plans/Release-2b.md).

## Check a feature

1. Build for Vulkan on Windows x64. Check the actual renderer, driver and
   diagnostics. Follow the applicable [functional scenarios](../README.md) and
   inspect captured frames. Preserve pixel tolerances, native work checks,
   invalid inputs, failed submissions, resource lifetime and leak checks.
2. Preserve existing Direct3D 12 support. Verify existing behavior on any
   backend actually changed, including already queued Direct3D 12 fixes.
   For new Vulkan features, record missing Direct3D 12 behavior for #93.
   Keep the same public API. Never silently switch renderers or report
   unsupported options as successful.
3. Test elapsed time, FPS, the frame limit and skipped frames as public behavior
   in #73. Inspect mesh images, geometry, upload counts and native draws.
   For #81, compare solid and explicitly textured output and check the
   private image across cancellation, resize, failure and shutdown. [Solid mesh scenario](solid-mesh.md)
   For #82, inspect the [filtering scenario](filtering.md) for comparable
   Vulkan pixels, mip levels, upload work and draw counts.
   Investigate slowdowns that make the project unusable. Reject correctness
   failures, unsafe retirement, crashes and severe usability regressions.
4. For possible performance effects, preview the [comparison](benchmark.md#compare-revisions)
   with `--renderer-change --backend vulkan --dry-run`. Remove `--dry-run` for an
   appropriate short check. Keep the comparison driver compatible. Do not
   schedule full comparisons or retries for R2. Save earlier logs, identify
   incomplete or inconclusive results and hand outstanding measurements to #94.
   No smoke result or partial run establishes a performance claim.

## Check the project and release

- In #66, a fresh caller uses only the public guide to build outside the
  checkout, move assets, exercise both event paths, draw a timed sprite,
  change fonts, recover from a bad draw and restore the 3D view and overlay.
  Resolve usability findings before #81.
- In #97, check the [scoped game loop](loop.md) and the equivalent explicit
  scene. Exercise input, current timing, close, discard, minimize, restore
  and resize. Inspect both existing renderers because the loop uses shared
  frame and event code. Use the [scoped loop starter](first-use.md#run-your-first-loop)
  in #68.
- In #69, start from an empty output folder at one reviewed revision. Run the
  Vulkan functional portions of the Windows checklist, including
  [examples](windows.md#run-the-examples), [resize](windows.md#check-resized-frames)
  and [evidence](windows.md#collect-evidence-for-each-renderer).
  Check the [scoped and explicit loop paths](loop.md) and the relocated
  [external Signal Ridge project](external-3d.md) from #68. Check lighting,
  filtering, sound, input, failures and shutdown. Save exact commands,
  toolchain, hardware, actual images and observations. Recheck affected
  examples and documentation after fixes.
- In #70, a fresh reviewer repeats the [external build](external-3d.md),
  large-mesh correctness checks and recovery exercise. Verify the scoped
  and explicit loop paths.
  Reconcile all R2 requirements with evidence.
  Reject missing or stale required checks. Record the Vulkan revision, limitations,
  Direct3D 12 gaps and references for #93 and #94. Keep dual-backend parity
  open until proven. Complete phase reflection and stop at the release decision.

Full historical comparisons, repeated measurements, both-renderer release
verification and GPU placement evidence remain required in R2b. Neither
review publishes a release.
