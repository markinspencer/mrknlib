# Roadmap to raylib parity

[Product specification](Specification.md) · [Feature tracker](Parity.md) · [Release 3 and 4 plan](Release-3-4.md) · [Release 6 plan](Release-6.md) · [Plan for R5, R7 and R8](Release-5-8.md) · [Task board](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask)

**Finish the Windows library before starting a game.** Each release below has a public example that a fresh developer can extend. Examples exercise the library in isolation. They require no game repository or private assets.

## Release order

| Release | What a developer can do | What proves it |
| --- | --- | --- |
| [R1 · Windows foundation](Backlog.md) | Draw, handle input, play short sounds and switch renderers at build time. | [Windows review passed](https://github.com/markinspencer/mrknlib/issues/42) on `761be08`. This establishes a baseline for later work. |
| [R2 · First project](Release-2.md) | Build a relocatable project, time a sprite in a short caller-owned loop, load PNG and JPEG, use a default font or TrueType, and draw lit meshes. | A fresh reader moves the package, repairs a bad draw and checks actual output on Windows x64 with Vulkan. |
| [R2b · Direct3D 12 and performance](Release-2b.md) | Use the same project on both renderers. Draw scoped frames with host-managed events. | Verify both event modes and renderers, compare drawing times with R2, and review frame pacing independently. |
| [R3 · Core](Parity/Core.md) and [math](Parity/Math.md) | Control windows and monitors, process keyboard, mouse, gamepad, touch and gestures, use files and utilities, and work with vectors, matrices, cameras and quaternions. | Replay an input sequence across resize and focus changes. Round-trip a file, handle an invalid path and verify a projected point against a known camera. Check each math operation with independent inputs. Tests with physical controllers and touch screens are [#102](https://github.com/markinspencer/mrknlib/issues/102), outside R3. |
| [R4 · Shapes](Parity/Shapes.md) and [images](Parity/Textures.md) | Draw and collide 2D shapes, edit pixels, use atlases, blend, clip and apply shaders and render targets. | Compare CPU image pixels and rendered output with fixed references. Test rotated sprites, borders, touching shapes, texture updates, custom uniforms and restoration of drawing state on Vulkan. |
| [R6 · 3D](Release-6.md) | Build meshes or [load models](Parity/Models.md) from OBJ, glTF, GLB and IQM files, use materials and shaders, animate skeletons, pick objects and run 3D collision queries. | Compare known bone poses at fixed times and a ray hit at a known distance. Render a textured model into a target, sample it in a second view and verify depth and an overlay. |
| [R4b · Direct3D 12 for R4](https://github.com/markinspencer/mrknlib/issues/110) | Use the same 2D calls on Direct3D 12. | Every R4 drawing check passes there with the same expected pixels. |
| [R5 · Text](Release-5-8.md) | Load fonts from files and memory, manage glyphs, draw and measure Unicode text and use text utilities. | Compare known glyph positions, line breaks and fallback. Test invalid sequences, glyph atlases and text drawn into CPU images as well as windows. |
| [R7 · Audio](Release-5-8.md) | Load and edit waves, stream music, mix sounds and use audio callbacks. | Capture a known mix across seek, pause, buffer boundaries and shutdown. Verify duration, channels, device failure and restart while drawing continues. |
| [R8 · Full review](Release-5-8.md) | Use the remaining public operations, including stereo, VOX and M3D models and advanced frame control, in independently built programs. | Reconcile every row, format and supporting contract. Repeat examples and failure cases on a clean candidate. Both renderers and the independent review must pass. [Compare the speed with raylib](Release-5-8.md#speed-beside-raylib). |
| R9 · Optional ports | Reuse the verified API on additional platforms if requested. | Define each platform, renderer and device matrix before scheduling a port. This is separate from Windows parity. |

R3 and R4 ran side by side. [Their plan](Release-3-4.md) names the tickets, the order and the checks. The [interface note](API-2D.md) gives the 2D calls the shape of raylib's. [R6 has its own plan](Release-6.md) and [interface note](API-3D.md).

## What comes after 2D

The maintainer chose this order on 2026-12-26. First everything works, with calls that stay. Then it gets fast.

| Step | Result |
| --- | --- |
| 1 | The [2D preview](Release-3-4.md#preview-first-full-checks-after) works on Vulkan. |
| 2 | The 2D interface is finished: its calls are [locked](Release-3-4.md#how-the-lock-works), and #109 has added custom shaders. |
| 3 | 3D takes the same path, with its own [interface](API-3D.md) and [plan for R6](Release-6.md). The full checks and fixes for 2D run beside it and bring the tickets to `main`. |
| 4 | [Performance](#performance-after-3d) for 2D and 3D together, and the new drawing calls on Direct3D 12 |

**Steps 1 to 3 were finished on 2026-12-27 and step 4 on 2026-12-29.**

Text (R5), audio (R7) and the full review (R8) came after that. The maintainer authorized them on 2026-12-29, and they have [one plan](Release-5-8.md). All three were complete by 2026-12-30.
The calls a 2D game needs from text and audio are part of step 1. R6 kept its number although it came before R5.

### The path for 3D

The [interface note](API-3D.md) names every 3D, camera and shader call of raylib with its Jai call. The maintainer accepted the list on 2026-12-26.
The [R6 plan](Release-6.md) has the packages, their order and their checks. All five steps are done.

1. **3D takes raylib's shape**, as 2D does. The existing 3D calls change to it, with all examples, checks and guides.
2. **Each package is seen on the screen** under the same [rules as in 2D](Release-3-4.md#preview-first-full-checks-after). The plan says
   [where it stands](Release-6.md#where-it-stands).
3. **A joint check** looks at all scenes on one commit, with small programs such as a viewer for an animated model.
4. **The [steps to `main`](Release-6.md#from-the-preview-to-main)** follow for each ticket.
5. **The 3D calls are locked** since the review of R6. Each one has a design that also fits Direct3D 12 and [static mesh storage](Mesh-storage.md), so that the
   performance work changes no call.

VOX and M3D files and stereo rendering belong to R8. Shaders with `load_shader` need `shaderc_shared.dll` beside the game, with its Apache 2.0 license.
`tools/build-project.ps1` leaves the Visual C++ runtime out of a game where it can prove that this is safe. If the game still needs it, the last line of
the script names the files. Without that line there is nothing to install ([#124](https://github.com/markinspencer/mrknlib/issues/124)).

### Performance after 3D

**Finished on 2026-12-29.** No public call changed, except that the old calls for lit meshes are gone.

| Part | Result |
| --- | --- |
| [Static mesh storage](Mesh-storage.md), #57 and #58 | Static meshes are in the memory of the graphics card by default on both renderers. |
| Everything of R4 and R6 on Direct3D 12, [#110](https://github.com/markinspencer/mrknlib/issues/110) and [#123](https://github.com/markinspencer/mrknlib/issues/123) | Both renderers draw every 2D and 3D call. |
| Single `draw_mesh` calls, [#130](https://github.com/markinspencer/mrknlib/issues/130) | A frame with 10,000 calls and the shader for one sun went from 8.2 to 4.5 ms on Vulkan and from 6.2 to 4.4 ms on Direct3D 12, in the program that also measured the old calls. |
| Queueing 2D shapes and text, [#131](https://github.com/markinspencer/mrknlib/issues/131) | Text is faster than with `v0.2.1`. 5,040 shapes take 0.03 to 0.08 ms longer, because they now follow cameras, clipping, blending and shaders. |
| Games without the Visual C++ runtime, [#124](https://github.com/markinspencer/mrknlib/issues/124) | `tools/build-project.ps1` leaves it out where this is safe. In the checked packages no file asks for it. The maintainer accepted this check on 2026-12-30. The start on a PC without the runtime moved to [#102](https://github.com/markinspencer/mrknlib/issues/102). |
| Two gaps in the checks, [#125](https://github.com/markinspencer/mrknlib/issues/125) | The trace check follows each pipeline from its creation to its release. A picture shows draws that stay behind after a failed presentation. |

**The targets for single calls were not reached.** In the same program the old calls for lit meshes took about 3 ms for 10,000 meshes. A call with a shader still computes
its matrices, looks up where the shader wants its values and keeps its own copy of them. A plain call takes 45 ns without vertical sync, instead of the 38 ns of `v0.2.1`. The design stays simple,
because `draw_mesh_instanced` draws 10,000 copies in about 0.3 ms.

Two ideas stay for later. Each needs a ticket and an authorization:

- When different meshes with the same material follow each other, bind only the mesh again. In a shorter program of the reviewer, 10,000 calls that switch
  between two meshes took 5.5 ms on Vulkan and 4.1 ms on Direct3D 12. With one mesh they took 3.3 and 3.2 ms.
- Move bones on the graphics card without a shader of your own. Today `update_model_animation` moves the vertices on the processor.

Filter and wrap keep reading texels in the shader. In a trial with samplers, the largest median saving on the graphics card
was 0.36 ms per frame, for four repeating layers over a whole window of 1920 x 1080 on Direct3D 12. The trial made plain sprites slower on Vulkan and changed pixels. Try it again only if a game needs such layers.

Frame overlap (#79) stays separate. It needs a proven stall and its own authorization.

## GitHub milestones and versions

[GitHub milestones](https://github.com/markinspencer/mrknlib/milestones) track one release each. Open a milestone for the overall issue count and filter by phase for each independent review. The percentage counts tickets, so it cannot predict the time remaining.

| Milestone | Phases | Version |
| --- | --- | --- |
| [R1 · Windows Foundation](https://github.com/markinspencer/mrknlib/milestone/3?closed=1) | M1 to M9 | v0.1.0 |
| [R2 · First Project](https://github.com/markinspencer/mrknlib/milestone/12) | M10, M11, M13 | v0.2.0 |
| [R2b · Direct3D 12 and Performance](https://github.com/markinspencer/mrknlib/milestone/22) | M12 | v0.2.1 |
| [R3 · Core and Math](https://github.com/markinspencer/mrknlib/milestone/16) | M14 | v0.3.0 |
| [R4 · Shapes and Images](https://github.com/markinspencer/mrknlib/milestone/17) | M15 | v0.4.0 |
| [R5 · Text](https://github.com/markinspencer/mrknlib/milestone/18) | M17 | v0.7.0 |
| [R6 · 3D](https://github.com/markinspencer/mrknlib/milestone/19) | M16 | v0.6.0 |
| [R7 · Audio](https://github.com/markinspencer/mrknlib/milestone/20) | M18 | v0.8.0 |
| [R8 · Full Raylib Parity](https://github.com/markinspencer/mrknlib/milestone/21) | M19 | v1.0.0 |

The maintainer approved the annotated tags `v0.2.1`, `v0.3.0` and `v0.4.0` on 2026-12-26, `v0.6.0` on 2026-12-27 and `v0.7.0`, `v0.8.0` and `v1.0.0` on 2026-12-30. All of them are set, and `v0.2.0` is too. `v0.1.0` has no tag. `v0.2.1` is on the commit that #80 reviewed. R3, R4 and R6 passed on one commit, which has all three tags. Create no GitHub release page. Any other tag needs a new approval.

`v1.0.0` stands for parity on Windows and a stable public API. Physical devices are still untested, see [#102](https://github.com/markinspencer/mrknlib/issues/102). R4b has no milestone and no version yet. Keep setup, [static mesh storage](Mesh-storage.md) and conditional frame overlap outside the release totals.

## Which calls stay stable

The calls for [2D work](Release-3-4.md#how-the-lock-works) and for [3D](#the-path-for-3d) are locked. They only get additions. No exception is left. The old calls for lit meshes [went away](API-3D.md#what-changes-for-a-program-written-for-v021) with #123. R5 only adds to text and R7 only adds to sound, both with raylib's names. A later break needs the maintainer's approval and a serious reason. The whole interface is stable since `v1.0.0`.

## How work moves between releases

1. Start only the release the user authorizes. R1 to R8 and the [performance work](#performance-after-3d) are finished. Phase numbers stay with their issues. Turn a release into tickets before starting it.
2. Select the rows whose target is that release, including rows on other pages. For example, R5 also owns text drawn into images. Include [supporting values and formats](Parity/Support.md). Keep partial steps in earlier releases explicit.
3. Consult the [Jai reuse audit](Parity/Jai.md) for each behavior. Follow the [official toolchain policy](Specification.md#official-jai-and-the-temporary-compiler). Write the smallest public caller for each behavior. Capture a reference result and a useful failure. Add only the implementation and documentation needed to pass the checks. Keep ordinary examples free of instrumentation.
4. Use the [Vulkan release checklist](../../verification/scenarios/release-2.md) for R2. R2b uses the [full Windows checklist](../../verification/scenarios/windows.md) on both renderers. R3 and R4 use the [checks of their plan](Release-3-4.md#full-checks-per-ticket). Run the affected checks for every release. Require a fresh review of the combined result. Record the revision, examples, observations and limits with the tracker evidence. Reopen stale results.
5. Close the release only when all its targets and promised subsets pass. R3 may leave only the [rows for #102](Release-3-4.md#release-checks) open. Keep unfinished work visible. R8 requires the full inventory again, including capabilities verified in earlier releases.

## Design priorities

Choose the public behavior first. Keep the common case short, make mistakes diagnosable and preserve resource ownership. Use [the external caller findings](API-review.md) as examples of real problems. Check each design against the wider inventory.

Move code out of `window.jai` where ownership is clear. Keep window and input handling separate from asset loading, math, text and drawing. Share public behavior across private renderers. Keep the public import stable as files move.

Start new 2D and 3D work on [Vulkan](Release-3-4.md#vulkan-first) and preserve existing Direct3D 12 behavior. [GPU-local static meshes](Mesh-storage.md) belong to the [performance work after 3D](#performance-after-3d). [Overlapping frames](Release-2.md#conditional-frame-overlap) need separate evidence and authorization. Neither a new renderer nor a game is a prerequisite for the next library release.
