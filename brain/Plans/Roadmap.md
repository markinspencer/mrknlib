# Roadmap to raylib parity

[Product specification](Specification.md) · [Feature tracker](Parity.md) · [Release 2 tickets](Release-2.md) · [Task board](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask)

**Finish the Windows library before starting a game.** Each release below has a public example that a fresh developer can extend. Examples exercise the library in isolation. They require no game repository or private assets.

## Release order

| Release | What a developer can do | What proves it |
| --- | --- | --- |
| [R1 · Windows foundation](Backlog.md) | Draw, handle input, play short sounds and switch renderers at build time. | [Windows review passed](https://github.com/markinspencer/mrknlib/issues/42) on `761be08`. This establishes a baseline for later work. |
| [R2 · First project](Release-2.md) | Build a relocatable project, time a sprite in a short caller-owned loop, load PNG and JPEG, use a default font or TrueType, and draw lit meshes. | A fresh reader moves the package, repairs a bad draw and checks actual output on Windows x64 with Vulkan. |
| [R2b · Direct3D 12 and performance](Release-2b.md) | Use the same project on both renderers. Draw scoped frames with host-managed events. | Verify both event modes and renderers, compare drawing times with R2, and review frame pacing independently. |
| [R3 · Core](Parity/Core.md) and [math](Parity/Math.md) | Control windows and monitors, process keyboard, mouse, gamepad, touch and gestures, use files and utilities, and work with vectors, matrices, cameras and quaternions. | Replay an input sequence across resize and focus changes. Round-trip a file, handle an invalid path and verify a projected point against a known camera. Check each math operation with independent inputs. |
| [R4 · Shapes](Parity/Shapes.md) and [images](Parity/Textures.md) | Draw and collide 2D shapes, edit pixels, use atlases, blend, clip and apply shaders and render targets. | Compare CPU image pixels and rendered output with fixed references. Test rotated sprites, borders, touching shapes, texture updates, custom uniforms and restoration of drawing state. |
| [R5 · Text](Parity/Text.md) | Load fonts from files and memory, manage glyphs, draw and measure Unicode text and use text utilities. | Compare known glyph positions, line breaks and fallback. Test invalid sequences, glyph atlases and text drawn into CPU images as well as windows. |
| [R6 · 3D](Parity/Models.md) | Build or load meshes, use materials, animate skeletons, pick objects and run 3D collision queries. | Compare known bone poses at fixed times and a ray hit at a known distance. Render a textured model into a target, sample it in a second view and verify depth and an overlay. |
| [R7 · Audio](Parity/Audio.md) | Load and edit waves, stream music, mix sounds and use audio callbacks. | Capture a known mix across seek, pause, buffer boundaries and shutdown. Verify duration, channels, device failure and restart while drawing continues. |
| [R8 · Full review](Parity.md) | Use the remaining public operations, including stereo and advanced frame control, in independently built programs. | Reconcile every row, format and supporting contract. Repeat examples and failure cases on a clean candidate. Both renderers and the independent review must pass. |
| R9 · Optional ports | Reuse the verified API on additional platforms if requested. | Define each platform, renderer and device matrix before scheduling a port. This is separate from Windows parity. |

## GitHub milestones and versions

[GitHub milestones](https://github.com/markinspencer/mrknlib/milestones) track one release each. Open a milestone for the overall issue count and filter by phase for each independent review. The percentage counts tickets, so it cannot predict the time remaining.

| Milestone | Phases | Planned version |
| --- | --- | --- |
| [R1 · Windows Foundation](https://github.com/markinspencer/mrknlib/milestone/3?closed=1) | M1 to M9 | v0.1.0 |
| [R2 · First Project](https://github.com/markinspencer/mrknlib/milestone/12) | M10, M11, M13 | v0.2.0 |
| [R2b · Direct3D 12 and Performance](https://github.com/markinspencer/mrknlib/milestone/22) | M12 | v0.2.1 |
| [R3 · Core and Math](https://github.com/markinspencer/mrknlib/milestone/16) | To plan | v0.3.0 |
| [R4 · Shapes and Images](https://github.com/markinspencer/mrknlib/milestone/17) | To plan | v0.4.0 |
| [R5 · Text](https://github.com/markinspencer/mrknlib/milestone/18) | To plan | v0.5.0 |
| [R6 · 3D](https://github.com/markinspencer/mrknlib/milestone/19) | To plan | v0.6.0 |
| [R7 · Audio](https://github.com/markinspencer/mrknlib/milestone/20) | To plan | v0.7.0 |
| [R8 · Full Raylib Parity](https://github.com/markinspencer/mrknlib/milestone/21) | To plan | v1.0.0 |

These are version targets. A review or a closed milestone grants no permission to tag or publish a release. Reserve v1.0.0 for verified Windows parity and a stable public API. Keep setup, [static mesh storage](Mesh-storage.md) and conditional frame overlap outside the release totals.

## How work moves between releases

1. Start only the release the user authorizes. Follow the [R2 dependencies](Release-2.md#scope-and-order), then the [R2b dependencies](Release-2b.md#scope-and-order). Phase numbers stay with their issues. #66 unlocks #81 and #97. #68 requires #97, #67 and #82, and #70 precedes R2b. Later releases describe outcomes. Turn the next release into tickets before starting it.
2. Select the rows whose target is that release, including rows on other pages. For example, R5 also owns text drawn into images. Include [supporting values and formats](Parity/Support.md). Keep partial steps in earlier releases explicit.
3. Consult the [Jai reuse audit](Parity/Jai.md) for each behavior. Follow the [official toolchain policy](Specification.md#official-jai-and-the-temporary-compiler). Write the smallest public caller for each behavior. Capture a reference result and a useful failure. Add only the implementation and documentation needed to pass the checks. Keep ordinary examples free of instrumentation.
4. Use the [Vulkan release checklist](../../verification/scenarios/release-2.md) for R2. R2b restores the [full Windows checklist](../../verification/scenarios/windows.md) on both renderers. Run the affected checks for every release. Require a fresh review of the combined result. Record the revision, examples, observations and limits with the tracker evidence. Reopen stale results.
5. Close the release only when all its targets and promised subsets pass. Keep unfinished work visible. R8 requires the full inventory again, including capabilities verified in earlier releases.

## Design priorities

Choose the public behavior first. Keep the common case short, make mistakes diagnosable and preserve resource ownership. Use [the external caller findings](API-review.md) as examples of real problems. Check each design against the wider inventory.

Move code out of `window.jai` where ownership is clear. Keep window and input handling separate from asset loading, math, text and drawing. Share public behavior across private renderers. Keep the public import stable as files move.

Preserve existing Direct3D 12 behavior in R2. Complete the remaining backend work and full performance comparisons in R2b. [GPU-local static meshes](Mesh-storage.md) and [overlapping frames](Release-2.md#conditional-frame-overlap) need separate evidence and authorization. Neither a new renderer nor a game is a prerequisite for the next library release.
