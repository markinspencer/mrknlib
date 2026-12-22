# What Release 2 should simplify

Start with the [pointer example](../../examples/pointer.jai). Someone who can draw a rectangle should be able to add a sprite, read a useful error and recover without learning a second set of conventions. The [Release 2 backlog](Release-2.md) gives the developer workflow the first implementation milestone after measurement.

These recommendations come from the Windows integration of an external Jai flight demo and the public module at `aac9329`. File names for that demo describe observed call sites. The release fixtures must work without the demo or its assets. The [T-057 trial](../../verification/scenarios/first-use.md#try-the-proposed-calls-for-t-058) compared two working callers. The prototype lives outside the public module. Release 2 can replace Release 1 APIs outright. The examples below illustrate choices, and only the released module documents what works today.

## Remove work from the caller

| Observed caller work | Proposed change | Behavior to verify |
| --- | --- | --- |
| The build copies the shader builder and HLSL tree, runs the copy, then stages binaries under a hard-coded working directory. | T-064 lets the caller choose the output root once and locate the matching package at runtime. | Relocatable packages, manifests, custom effects, backend checks and missing-file diagnostics. |
| The overlay checks whether `renderer_info()` starts with a known string. | T-065 returns typed active backend, format and extent with device information. Report absence before activation. | Readable logs derived from typed data, last-frame counters and backend selection. |
| An error inside a view can return before `end_frame()`. The next begin rejects the still-open frame. | T-066 gives the caller a way to discard pending draws on an early return. | Explicit end and present, skipped frames and diagnostics for invalid nesting. |
| The [sprite example](../../examples/sprites.jai) can lose the original reason for a failure. The [model example](../../examples/model.jai) needs a second call. | T-067 returns the error directly from `draw_sprite`, following mesh and text draws. | A rejected draw queues nothing. The message identifies the bad argument or state. |
| The host drains SDL for controllers, wheel and relative motion. Calling the library poller too would divide events between readers. | T-068 lets a host forward each event once and reset edges once per poll. | A simple library-managed loop, close behavior, keyboard and pointer snapshots. |
| The renderer creates a white texture, gives it a synthetic ID and releases it just to draw solid geometry. | T-070 allows a mesh draw with no texture argument. | Explicit invalid textures still fail. Instancing, culling and tint still work. |
| The uploader groups faces by normal, remaps indices and uploads several meshes. The caller computes brightness and draws each group. | T-071 accepts normals for optional directional lighting on one indexed mesh per material. | Unlit meshes without dummy normals, depth, tint and OBJ loading. |
| A receding texture can shimmer under the current nearest sampling. | T-072 lets a draw choose a filter and a static image opt into mip levels. | Selectable nearest sampling, pixel art, atlas bounds and text. |

The evidence is in the external caller's `scripts/build.ps1` (`Build-Host`), `src/platform/input.jai` (`poll_input`), `src/renderer/renderer.jai` (`renderer_init`, `render`) and `src/renderer/model.jai` (`upload_primitive`, `draw_model`). Compare the [module contract](../../modules/mrknlib/README.md), [frame and mesh calls](../../modules/mrknlib/window.jai) and [shader builder](../../tools/build-shaders.ps1).

## Compare the proposed calls

| Caller intent | Release 1 | Candidate spelling to try |
| --- | --- | --- |
| Identify the active API | Inspect the prefix of `renderer_info()` | `info, active := renderer_info()` and read `info.backend` when active |
| Propagate a sprite error | Call `draw_sprite_error()` after a failed draw | `ok, error := draw_sprite(texture, position)` |
| Leave a failed frame | Close the window or unwind the active scopes and handle the pending frame | `cancel_frame()` while this caller owns the unsubmitted frame |
| Draw a solid model | `draw_mesh(mesh, white_texture, transform, tint)` | `draw_mesh(mesh, transform = pose, tint = color)` |

Use one obvious call for a given job. Try basic calls with inferred values, then add named options for less common cases. Remove a separate last-error lookup when the draw itself can explain the failure. A successful begin needs exactly one end or discard. An unsuccessful begin owns no cleanup. Do not attach an unconditional deferred cancel to a scope that could begin another frame.

A lit mesh and a mip chain change what the player sees. Make those choices clear in the caller. Measure their quality and cost separately. The prior mesh grouping also reverses winding for a reflected coordinate system. Moving the light to the GPU does not remove that conversion. T-073 should show it directly.

## What other libraries suggest

- [raylib's public header](https://github.com/raysan5/raylib/blob/master/src/raylib.h) pairs short forms such as `DrawTexture` with explicit variants and exposes separate mesh and instanced calls. Use short Jai entry points. Use Jai defaults where they avoid a family of suffixes. Its [lighting shader](https://github.com/raysan5/raylib/blob/master/examples/shaders/resources/shaders/glsl330/lighting.vs) shows why a normal belongs with geometry.
- [Sokol's graphics interface](https://github.com/floooh/sokol/blob/master/sokol_gfx.h) offers separate backend queries and samplers. [bgfx](https://bkaradzic.github.io/bgfx/bgfx.html) separates renderer identity, statistics and texture binding options. Borrow that separation. A caller should be able to request linear sampling without creating a native sampler or changing later draws.
- [Sokol's shader tool](https://github.com/floooh/sokol-tools/blob/master/docs/sokol-shdc.md) can emit generated output outside the source tree. Use that packaging idea with the existing DXC pipeline. [SDL_GetBasePath](https://wiki.libsdl.org/SDL3/SDL_GetBasePath) gives an application-relative option. An explicit package root must win over unrelated files in the working directory.
- [SDL_PollEvent](https://wiki.libsdl.org/SDL3/SDL_PollEvent) removes an event when it returns it to a caller. [Dear ImGui's SDL3 example](https://github.com/ocornut/imgui/blob/master/examples/example_sdl3_vulkan/main.cpp) forwards events from the host loop. This supports a single reader and opt-in forwarding. Keep controller policy in the application.
- [SDL's GPU cancellation rules](https://wiki.libsdl.org/SDL3/SDL_CancelGPUCommandBuffer) illustrate the importance of the submission boundary. In mrknlib, discard pending CPU draws before presentation. Work already submitted must retain its resources until completion.

## What the benchmark establishes

The flight test used the same asset pack at 1280 by 720 on a Windows RTX 4070. The player model contained 3,075,856 triangles. The [existing benchmark scene](../../verification/fixtures/benchmark_scene.jai) draws copies of a six-index quad. Both workloads matter.

The local experiment changed static mesh placement in disposable copies. Each row gives the median of seven interleaved run means, followed by the range in milliseconds. Each run measured 360 frames after 120 warmup frames. Every iteration waited for GPU completion. These are whole frame times.

| Renderer | Original | Experimental storage |
| --- | --- | --- |
| Vulkan | 6.442 (6.391 to 6.563) | 0.549 (0.546 to 0.590) |
| Direct3D 12 | 6.499 (6.470 to 6.643) | 0.618 (0.599 to 0.644) |

The original paths waited about 6.18 ms per frame. The experiment used mappable device-local memory on Vulkan and copied into a DEFAULT heap on Direct3D 12. A frozen frame on each backend matched its original in all 921,600 RGB pixels with 77 native draws. The evidence supports a placement problem on that host. It does not establish a portable speedup. The later paced trials ran separately under changing desktop load and showed worse p99 intervals. T-055 and T-056 must reproduce the problem with public data and matched runs.

The [Vulkan staging guide](https://docs.vulkan.org/tutorial/latest/04_Vertex_buffers/02_Staging_buffer.html) describes the copy needed when local memory cannot be mapped. [Direct3D 12 heap guidance](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ne-d3d12-d3d12_heap_type) distinguishes repeated GPU reads from upload use. T-059 and T-060 apply those choices to immutable meshes. Keep frequently changing data separate.

## Where frame overlap can go wrong

The [Vulkan backend](../../modules/mrknlib/vulkan/module.jai) and [Direct3D 12 backend](../../modules/mrknlib/d3d12/module.jai) currently wait before recycling shared resources. Ending the CPU frame clears queued references. Only GPU completion permits reuse of submitted data.

The [conditional follow-up](Release-2.md#conditional-frame-overlap) keeps T-061 and T-062 outside Release 2. They must define ownership and retirement before enabling overlap. Cover shared depth, staging, render targets, descriptor writes and delayed destruction. Follow the [Vulkan presentation semaphore guidance](https://docs.vulkan.org/guide/latest/swapchain_semaphore_reuse.html) and [Direct3D 12 fence guidance](https://learn.microsoft.com/en-us/windows/win32/direct3d12/fence-based-resource-management). [SDL's frames-in-flight control](https://wiki.libsdl.org/SDL3/SDL_SetGPUAllowedFramesInFlight) illustrates the throughput and latency tradeoff. Keep one slot in Release 2. The decision to investigate two slots depends on the [matched comparisons](Release-2.md#performance-comparisons).

## What to leave out

The overlay measures text before drawing it. The module then walks the glyphs for preparation and output. A reusable layout would add ownership and invalidation rules. Measure that cost first. Likewise, the current evidence gives no reason to require a scene graph, a second event reader, runtime backend switching or raw device access. Keep those outside Release 2.

## What the flight demo does not cover

The [roadmap](Roadmap.md) also covers users who begin with an empty project. T-078 through T-082 test timing, common image formats, default colors, fonts and error recovery. In the current [3D view](../../modules/mrknlib/README.md#limits-and-recovery), a misplaced rectangle silently disappears while text reports the error. Preserve ordinary clipping and diagnose the bad scope.

The [quad](../../verification/fixtures/benchmark.jai) and [large grid](../../verification/fixtures/large_mesh.jai) each reuse one mesh. Both backends search a list when resolving mesh IDs. T-077 holds the image and draw count constant while varying the number of distinct handles. No timing improvement is assumed.
