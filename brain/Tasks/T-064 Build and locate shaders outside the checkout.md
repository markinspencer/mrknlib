---
status: Ready
priority: High
milestone: M11 Developer experience
depends_on: [T-083]
owner:
question:
reviewer:
---

## Outcome

Build shaders into a standalone project's output folder and start the program from another working directory without copying the library's tools or shader sources.

## Scope

Make a single documented build command produce a runnable package for a standalone caller after toolchain setup. Give `tools/build-shaders.ps1` a sensible output location and let the caller override it. Derive the runtime path from the package. Specify precedence. Keep custom HLSL and both backends available.

## Acceptance checks

- [ ] From a separate Jai project in a path with spaces, build both backends against a read-only library tree. Use the library builder in place. Verify that outputs, temporary files and manifests stay in the selected build area.
- [ ] Move the output package. Start from an unrelated directory with decoy shader files. Check actual pixels for standard drawing and a custom effect. Confirm the intended backend and files were used.
- [ ] Remove a required shader, change a source and force a compile failure. Reject missing, stale or wrong-format output with a diagnostic naming the relevant backend and file. Correct the package and rerun.
- [ ] Update the README, examples and checks together. Follow the quickstart from an empty output directory. The first frame must require no hand-copied tools, manual shader placement, path override or change of working directory. Show the custom output option separately.
- [ ] Package application assets alongside the shaders. Define how a caller finds the package after a move and when an explicit application path wins. Verify that a missing image names its intended location without changing the process directory.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Shaders checks](../../verification/scenarios/shaders.md) · [Effects checks](../../verification/scenarios/effects.md)

## Human input

## Checkpoint

## Progress and verification
