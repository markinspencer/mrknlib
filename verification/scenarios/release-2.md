# Release 2 on Windows Vulkan

Use this checklist for the [R2 milestone](../../brain/Plans/Release-2.md), including
queued work. It defines R2 acceptance where a shared guide or an older
checkpoint describes both renderers or a full comparison. Use the complete
[two-backend Windows checklist](windows.md) for [R2b](../../brain/Plans/Release-2b.md).

## Check a feature

Build for Windows x64 Vulkan, check the actual renderer and diagnostics, and
inspect affected frames using the applicable scenarios for each change. Preserve pixel tolerances, native work, invalid input, failed submission,
resource lifetime and leak checks. Keep the same public API across backends.
The complete candidate pass below applies to #69. Earlier tasks use only their
applicable feature checks.

### Prepare the candidate

1. Use a clean reviewed revision on a connected Windows x64 desktop at 100% scale.
   Follow the [Windows setup](../../README.md#dependencies-and-downloads). Record
   the revision, OS, compiler and tool versions, GPU and driver, display settings,
   exact commands and exit codes. Build shaders, binaries and fixtures from that
   revision in an empty output directory. Keep a separate local run for each check.
2. Verify the actual backend and diagnostics through shutdown using
   [renderer information](renderer-info.md) and [renderer diagnostics](renderers.md).
   Use Vulkan validation and the API dump for native work checks. Record unavailable
   layers and investigate warnings and errors. Keep lossless captures and logs.
   Inspect existing behavior on every backend changed, including queued Direct3D 12
   fixes. Record new Direct3D 12 gaps for #93. Reject silent fallback and
   unsupported options reported as successful.
3. Build the current #55 projects and #68 Signal Ridge from the documented
   [first-use guide](first-use.md) and [external project](external-3d.md).
   Follow the public instructions from an empty project output outside the
   checkout, including a path with spaces. Check the pointer, timed sprite,
   fonts and 3D overlay. Move the package and recover from a missing asset.
   Record commands, images, diagnostics and any guide corrections.

## Check the project and release

### Exercise the public callers

- In #66, a fresh caller uses only the public guide to build outside the
  checkout, move assets, exercise both event paths, draw a timed sprite,
  change fonts, recover from a bad draw and restore the 3D view and overlay.
  Resolve usability findings before #81.
- Run the #97 [scoped loop](loop.md) and the equivalent explicit scene side by
  side. Compare rendered pixels, input edges, current timing, minimize and
  restore, close, and recovery after an interrupted frame. Check the unchanged
  host-event caller and forwarding with [input](input.md) and
  [frame recovery](frame-recovery.md). Inspect the shared loop on both existing
  renderers. Use the [scoped starter](first-use.md#run-your-first-loop) in #68.
- Run [frame timing](timing.md) for elapsed time, delta, FPS, the removable cap
  and skipped frames. Use [default font](default-font.md), [TrueType](truetype.md)
  and [text](text.md) checks for measurement, glyphs, invalid files and restart.
  Verify named colors against the public values in
  [support](../../brain/Plans/Parity/Support.md#named-colors).
- Run [image formats](image-formats.md) for PNG, JPEG, BMP and RGBA, including
  relocated assets and rejected inputs. Exercise [scope](scope.md) and
  [sprites](sprites.md) for actionable diagnostics and recovery. Check
  [audio](audio.md) and [playback](playback.md) for samples, failure, recovery
  and input while drawing. Inspect the actual images and audio output.
- Check the [examples](windows.md#run-the-examples) and
  [resized frames](windows.md#check-resized-frames) on Vulkan, including
  window, pointer, drawing and close behavior. Verify applicable
  [package](package.md), [consumer](consumer.md) and
  [shader](shaders.md) failure paths. Check the current public callers,
  tests, benchmarks and documentation for each changed interface where used.

### Inspect geometry and native work

1. Run [geometry](geometry.md), [camera](camera3.md), [mesh](mesh.md),
   [models](models-3d.md), [instances](instances.md) and [frustum](frustum.md)
   checks. Compare equivalent settings with the reference images and check
   intentional defaults against their own expected pixels. Check upload bytes,
   indexed work, instance counts, ordering, culling, invalid inputs and
   retirement using the [native evidence guidance](windows.md#collect-evidence-for-each-renderer).
2. Run [solid mesh](solid-mesh.md), [lighting](lighting.md) and
   [filtering](filtering.md). Inspect solid and explicitly textured output,
   shaded normals, sampler modes and mip levels. Check native draws and uploads,
   including queued resources across cancellation, resize, failed submission
   and shutdown. For #81, check the private image across those transitions.
   Verify existing Direct3D 12 behavior where affected.
3. Replay the [quad and split](drawing.md#count-draws-at-the-native-commands),
   [large mesh](large-mesh.md) and
   [distinct mesh](benchmark.md#compare-scenes-with-distinct-meshes) correctness
   checks. Compare images and native counts, mesh identities, upload work and
   safe retirement. Confirm the single-slot default. Investigate severe
   usability slowdowns and record their reproductions. Reject correctness
   failures, unsafe retirement, crashes and severe usability regressions.

### Reconcile evidence and hand off

- Match the [parity tracker](../../brain/Plans/Parity.md) to actual public
  examples and observed results. Keep partial formats and later targets
  explicit. Cross-backend rows require both backends before being marked
  Verified.
- For #69, retain the Vulkan build, baseline, native draw evidence, images, limitations,
  serious performance findings and caller comparison for #70. Recheck affected
  examples and documentation after fixes. Keep the candidate
  open for missing, inconsistent, stale or inconclusive required evidence.
  Give #70 the revision, commands and local evidence references. A fresh reviewer
  repeats the [external project](external-3d.md), large-mesh correctness and
  recovery exercises, including both loop paths, and reconciles the verdict.
  Record limitations and #93 and #94 follow-up, complete phase reflection and
  stop at the release decision.
- For possible performance effects, preview the
  [comparison](benchmark.md#compare-revisions) with
  `--renderer-change --backend vulkan --dry-run`. Remove `--dry-run` for an
  appropriate short check. Keep the comparison driver compatible. Do not
  schedule full comparisons or retries for R2.
  Preserve prior logs and label incomplete or inconclusive results. Transfer
  outstanding measurements to #94. Smoke and partial runs cannot establish a
  performance claim.

The full comparison with R2, repeated measurements and both-renderer release
verification remain required in R2b. The comparisons with M10 and M11 and the
GPU placement evidence belong to [static mesh storage](../../brain/Plans/Mesh-storage.md).
Neither review publishes a release.
