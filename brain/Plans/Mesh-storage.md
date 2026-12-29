# Static mesh storage

Keep static meshes in GPU-local memory, so that repeated draws do not read them from host memory again.
Show what that costs while loading and what it saves in every frame. Keep one frame slot. No public call changes.

## Scope and order

This work belongs to the [performance work after 3D](Roadmap.md#performance-after-3d). It is outside R2b, as the
maintainer decided on 2026-12-26. Later library releases do not depend on it.

**On 2026-12-28 the maintainer approved shorter checks and the loading budgets with that date.** The approval covers three things: compare the
pictures on both renderers and look for errors, leaks and hidden second copies, compare old and new six times per case, and the
[budgets](#startup-costs). They replace the earlier conditions: a qualified startup profile with 1,464 launches, 20-pair trials
and a repeated placement experiment. Do not bring these back without a new decision. The details of the [checks](#checks) are the project's own rules.

The [Static mesh storage milestone](https://github.com/markinspencer/mrknlib/milestone/23) contains two tasks and no phase.

| Order | Task | Required result |
| --- | --- | --- |
| 1 | [#57](https://github.com/markinspencer/mrknlib/issues/57), first on Vulkan, then on Direct3D 12 after [#110](https://github.com/markinspencer/mrknlib/issues/110) and the mesh part of [#123](https://github.com/markinspencer/mrknlib/issues/123) | Bounded staging behind a build switch |
| 2 | [#58](https://github.com/markinspencer/mrknlib/issues/58) | GPU-local storage by default, loading within the budgets, a clear gain for each frame |

## What the study showed

A throwaway version at `52202a6` copied each static mesh to GPU-local memory and waited for the copy.
Six alternating pairs on one PC gave these medians. Other programs ran beside them.

| Work | Vulkan | Direct3D 12 |
| --- | ---: | ---: |
| One frame, one mesh with 1,550,841 vertices | 5.87 → 1.12 ms | 5.75 → 1.13 ms |
| One frame, 1,000 meshes with 24,519 vertices each | 91.10 → 13.12 ms | 89.18 → 14.87 ms |
| Create one small mesh | 0.32 → 0.87 ms | 0.46 → 1.14 ms |
| Create eight small meshes | 2.05 → 5.98 ms | 3.12 → 7.98 ms |
| Create the large mesh | 13.83 → 23.92 ms | 16.26 → 26.48 ms |

- All 275 compared pictures were identical, with Vulkan validation and the Direct3D 12 debug layer active.
- Waiting for every mesh breaks the budget for eight meshes. Copies must be collected. That version is not measured yet.
- Failed copies, full staging memory and other graphics cards were not tried.

## Design

- **Which meshes.** Static uploads, lit meshes, generated meshes, the billboard square and the static parts of a model
  go to GPU-local memory. Meshes loaded with `dynamic` and meshes that the CPU animates stay writable.
- **Staging.** Each renderer has one mapped buffer of 16 MiB, created with the first upload. It is separate from the staging of textures.
  Copies are collected and go out when the buffer is full or a drawing needs them. Larger meshes pass through in pieces.
  A part of the buffer is used again only after its copy has finished.
- **Caller data.** The arrays of the caller are free when the call returns. Normals of lit meshes are normalized on the CPU first.
- **First change.** `update_mesh_buffer` on a GPU-local mesh brings it back into writable memory once. A drawing that waits keeps the earlier version.
- **Failure.** If either renderer cannot allocate staging or device memory, it retries the whole mesh in host memory.
  If that also fails or the device is lost, the call returns an error.
  A mesh is never visible half copied. Release before the first use, shutdown and restart leave nothing behind.
- **Queue.** Copies run on the graphics queue. A copy queue needs a measured reason.
- **Direct writes.** Memory that is both GPU-local and writable by the CPU is an option only where a comparison shows a gain. Staging must work without it.

## Startup costs

| Work | Extra time per renderer | Approved |
| --- | ---: | --- |
| One small mesh, 24,519 vertices | 0.5 ms | 2026-12-28 |
| Eight small meshes | 1 ms, about 6% of one 60 Hz frame | Before R2b ended |
| One large mesh, 1,550,841 vertices | 16.7 ms, one 60 Hz frame | 2026-12-28 |
| The first small loading after a window opens, one or eight meshes | 2 ms, once per window | 2026-12-28 |

A budget covers creating the meshes from data in memory. It holds for the return of the last creation call and for the
first finished frame, lit and unlit. Report the time for loading a whole model file separately. That has no budget.
Do not widen a budget to absorb measurement noise.

The first static mesh of a window also creates the staging buffer, so its loading has a budget of its own.
Six alternating pairs gave these median increases, for creation and for the first finished frame:

| First loading | Vulkan | Direct3D 12 |
| --- | ---: | ---: |
| One small mesh | +1.0 / +1.2 ms | +1.2 / +1.0 ms |
| Eight small meshes | +0.8 / +0.7 ms | +0.9 / +0.2 ms |

Smaller fixed buffers of 2, 4, 6 and 8 MiB each missed a budget for later loading on Vulkan. With a prototype of a buffer that grows,
the first small mesh took about 0.1 ms longer and eight lit ones up to 1.1 ms. The prototype is not finished and was not tried on
Direct3D 12. Take it up again only if a program needs a faster first loading.

## Checks

These checks run on both renderers against the last revision before the storage change.
When the default already stages the same meshes, one run covers both builds.

1. **Pictures.** Every mesh, lighting and model fixture gives the same pictures with forced staging and with the default.
   The caller overwrites its arrays right after the call. Vulkan validation and the Direct3D 12 debug layer stay silent.
   Beside the fixtures, eight different meshes draw into eight separate tiles in the first frame. Each tile shows the pixels expected of its own mesh,
   and the native draws name eight different meshes. Otherwise one mesh drawn twice could hide a lost one.
2. **Copies.** The native copies of each mesh version cover its bytes exactly once, and no later frame through frame 16 copies any of them again.
   A large mesh that passes through in pieces counts as one copy.
   Plant a missing mesh, a second copy and a late copy once each, and show that the check notices them.
3. **Edges.** Fill the staging buffer in the middle of a frame, also with textures between the meshes. Draw, change and draw again in one frame.
   Release before the first use, cancel a frame, minimize, resize, close and open again. Force a failed allocation and a failed submission.
4. **Memory.** Note the live allocations after a warm-up and before the first mesh is loaded. Load and release 20 times, also after a failed upload,
   a canceled frame and a restart. After every round the live allocations are back at that first value, apart from the one staging buffer. Nothing is left at shutdown.
5. **Loading.** Six alternating pairs for each budget. The median increase stays within the budget, and so do at least five of the six pairs.
   Repeat a case once if the pairs contradict each other. A case that stays unclear is not a pass.
6. **Drawing.** Six alternating pairs for the large mesh, 1,000 small meshes and the usual small scenes. No scene becomes slower.
   For #58 the first two also become clearly faster on both renderers.
7. **Review.** A reviewer of another vendor repeats the comparison of the large mesh on both renderers and inspects the exact commit.

These checks can miss very small or rare loading delays. The maintainer accepted that.

### Revisions to compare

These comparisons are separate from the six pairs above. After #58, the finished change runs through each of these
[timing comparisons](../../verification/scenarios/benchmark.md#compare-revisions) once.

| Reference | Form | Purpose |
| --- | --- | --- |
| R2b release `v0.2.1` | Long | R3, R4 and R6 ended without a long comparison |
| Release `v0.6.0`, #70 `5f35e98`, M11 `ef22599` and M10 `c93256c` | Short | Show when an older slowdown came in |

A storage gain can partly hide an older slowdown, so look at scenes without static meshes too.
Run a long comparison with another reference only if a slowdown needs an explanation.

## Acceptance by task

### 1. #57 · Stage immutable mesh uploads

- [ ] Static vertex and index data of `Mesh` and `Lit_Mesh` can pass through the staging buffer on both renderers. A build option forces it.
- [ ] Checks 1 to 4 pass with forced staging.
- [ ] The default path keeps its speed. Identical sources show that, or check 6 without a slowdown.

### 2. #58 · Select GPU-local storage by default

- [ ] Static meshes use device-local memory on Vulkan and a DEFAULT heap on Direct3D 12. Record the actual memory type once for each renderer.
- [ ] All checks pass with the default build, with the gain that check 6 asks for.
- [ ] The [final comparison](#revisions-to-compare) is recorded, with every slowdown visible.
