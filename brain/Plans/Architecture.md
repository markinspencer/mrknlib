# mrknlib architecture

This document describes the intended design for Release 1. The [product specification](Specification.md) defines the release contract and the [backlog](Backlog.md) defines when each capability is needed.

The [module guide](../../modules/mrknlib/README.md) documents the window, input, and drawing calls available on Windows.

## Boundaries

| Owner | Responsibilities | What crosses the boundary |
| --- | --- | --- |
| Consumer | Application loop, interaction, scene data and policy | Public Jai calls and user-owned data |
| Public module | Window lifecycle, input queries, drawing, math, cameras and optional audio | Plain values, validated handles and actionable errors |
| Platform adapter | SDL3 initialization, window, events, size changes and surface integration | Logical and pixel dimensions, input snapshot, private surface information |
| Drawing code | Frame state, projection, ordering, batching and diagnostics | Ordered draw data, resource references and internal state changes |
| Renderer | Devices, pipelines, bindings, resource uploads, synchronization and presentation | Native work and completion information |
| Asset and sound code | Decode supported fixtures, measure glyphs, manage clips and play voices | Owned resources and format errors |

These are responsibilities. Start with the smallest Jai module and example that make them observable. Split files when there is a real ownership boundary. Avoid speculative interfaces for features that have no consumer yet.

### Source layout in Release 2

Consumers import `mrknlib`. The public module loads the files that define its
types and procedures.

| Source | Responsibility |
| --- | --- |
| [Window](../../modules/mrknlib/window.jai) and [input](../../modules/mrknlib/input.jai) | The SDL video lifecycle, event polling and input snapshots. |
| [Frame](../../modules/mrknlib/frame.jai) | The frame lifecycle, draw counts, effect and target scopes, and submission. |
| [2D drawing](../../modules/mrknlib/draw_2d.jai) and [3D drawing](../../modules/mrknlib/draw_3d.jai) | Shape and sprite rules, projection, culling, and mesh ownership and drawing. |
| [Textures](../../modules/mrknlib/textures.jai) and [fonts](../../modules/mrknlib/font.jai) | BMP decoding, texture and target ownership, font metrics, glyph atlases, and text drawing. |

File-private imports give these files access to [platform state](../../modules/mrknlib/platform/module.jai)
and [render state](../../modules/mrknlib/render_state/module.jai). Render state
selects one backend at compile time and owns the frame data and ordered quad
batching used by drawing and text. The two native modules consume the same
[draw layout](../../modules/mrknlib/draw_data.jai).

## Follow one frame

1. Pump SDL3 events on the window thread. Publish one consistent snapshot of pressed, held and released input. Handle close requests even while minimized.
2. Update logical window units and drawable pixel dimensions separately. Keep pointer positions and 2D drawing in logical units with the origin at the top left. Map them to the active target at draw time. Define how cameras invert that mapping.
3. Begin a drawable frame only when the surface has a usable extent. A ready result carries the owner of the pending draw list. Reuse a frame slot after its previous GPU work completes. Recreate invalid presentation resources safely on resize.
4. Accept clear and draw calls in order. Capture the state each draw needs before later input or parameter changes can alter it. Copy transient data into frame storage when the caller can release it before submission.
5. Merge only adjacent compatible submissions. Check target, pipeline, textures, blend mode, clipping, parameter values and remaining capacity. End the current group before a conflicting change. Never globally sort transparent 2D draws.
6. Encode the work, present, and associate the submission with completion information. Retire old resources when every use has finished. Record native draw counts at the point of command recording.

Begin with one window and one submission owner. A compact list of draws or a streaming batch is sufficient for M1. Introduce more queues, worker threads or a render graph only after measuring a bottleneck or discovering a correctness requirement.

## Ownership and failure

- The caller owns long-lived public resources and closes them explicitly. The library owns native allocations. Reject stale handles even when a slot is reused. Defer physical destruction for pending GPU work.
- Separate persistent allocations, per-frame scratch data and pending transfers. Document how long borrowed data must remain valid. Recycle scratch storage only when no reader needs it.
- Make partial startup reversible. On shutdown stop new submissions, stop audio callbacks, finish or safely abandon outstanding work, release dependent resources, then close the window and platform. Distinguish temporary surface loss from a device failure that must be reported.
- Use independent clip and voice lifetimes for audio. Start with a small output adapter, using SDL3 audio if it meets the fixture tests. Keep blocking work, asset decoding and rendering out of the real-time audio path. Missing audio must not disable drawing.

## Renderers and shaders

Release 1 targets Windows only. Start with Vulkan and add Direct3D 12 in M9. SDL3 supplies the window, input and [Vulkan surface integration](https://wiki.libsdl.org/SDL3/SDL_Vulkan_CreateSurface). Keep native objects private. Design the internal boundary around operations the example uses, then refine it against the second backend in M9.

| Path | Technical direction | First proof |
| --- | --- | --- |
| Vulkan on Windows | Select queues and formats from device and surface support. Keep synchronization explicit. | Present and inspect known clear colors before geometry. |
| [Direct3D 12](https://learn.microsoft.com/en-us/windows/win32/direct3d12/direct3d-12-graphics) on Windows | Own device, queue, descriptors, resource states, barriers, fences and swapchain. Share logical draw data and fixtures with Vulkan. | Select this backend explicitly, verify its identity and compare output on the same Windows host. |

Use HLSL and [DXC](https://github.com/microsoft/DirectXShaderCompiler) to produce SPIR-V for Vulkan and DXIL for Direct3D 12. Verify the actual compiler by compiling each required target. Record compiler version, entry point, options and input dependencies so stale output cannot hide a failed build. Use build-time compilation for the first examples. Check the [local compiler observations](../Shader%20compiler.md) before assuming a particular executable works.

Define vertex layout, binding slots, matrix convention, clip depth, winding, UV orientation, color space and alpha handling once for the public fixtures. Account for backend differences inside the renderer. Test with asymmetric geometry, transparent overlaps and a known projection. Keep M4 effects and targets scoped so the next draw restores the expected state. Reject sampling an active output.

## Performance evidence

Use a separate deterministic fixture. Keep camera, visibility, resolution, present mode, hardware and build settings fixed between the reference and optimized runs. Warm up, alternate runs and record sample counts, median and p95 frame times, visible objects, submissions and native draws. Distinguish CPU submission time from GPU measurements. Mark unavailable timings explicitly.

M1 tests whether compatible draws combine and preserve pixels. M7 tests whether instancing and culling help under measured workloads. Investigate changes larger than run-to-run variance. Keep the simpler path if added complexity has no measured benefit. A lower draw count alone does not establish a frame-rate gain.

## Decisions to revisit with evidence

- #4 inventories the Windows Jai toolchain, bindings, SDK versions and dependency distribution constraints. The [Jai note](../Jai%20toolchain.md) records only an earlier Windows initialization check.
- #13 evaluates the example's readability, ordering and lifetime model before adding features. Do not lock in a universal backend abstraction early. The [interface lock](Release-3-4.md#how-the-lock-works) fixes the calls for 2D work.
- #34 determines which optimizations to retain. #42 summarizes any concrete reason to expose lower-level access in a later release. Expanding the public contract needs a separate user decision.
