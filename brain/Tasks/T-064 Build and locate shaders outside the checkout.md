---
status: Ready
priority: High
milestone: M12 External applications
depends_on: [T-063]
owner:
question:
reviewer:
---

## Outcome

Build shaders into a game's output folder and start the game from another working directory without copying the library's tools or shader sources.

## Scope

Add a supported output directory to `tools/build-shaders.ps1` and a matching runtime location for built-in and custom shaders. Define precedence and the lifetime of any override. Keep existing commands, default paths, HLSL and backend selection working.

## Acceptance checks

- [ ] From a separate Jai project in a path with spaces, build both backends against a read-only library tree. Use the library builder in place. Verify that outputs, temporary files and manifests stay in the selected build area.
- [ ] Move the output package. Start from an unrelated directory with decoy shader files. Check actual pixels for standard drawing and a custom effect. Confirm the intended backend and files were used.
- [ ] Remove a required shader, change a source and force a compile failure. Reject missing, stale or wrong-format output with a diagnostic naming the relevant backend and file. Correct the package and rerun.
- [ ] Run the original README commands and T-057 callers unchanged. Document a clean external build with fewer file copy steps and no process-wide directory change.

## Context

[Release 2](../Plans/Release-2.md) · [API and performance review](../Plans/API-review.md) · [Consumer checks](../../verification/scenarios/consumer.md) · [Shaders checks](../../verification/scenarios/shaders.md) · [Effects checks](../../verification/scenarios/effects.md)

## Human input

## Checkpoint

## Progress and verification
