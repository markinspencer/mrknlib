# mrknlib product specification

mrknlib is a Jai library for Windows x64. The goal is **full functional parity with raylib 6.2 and its bundled raymath library before game development begins**. A Jai program must be able to perform every tracked operation, including the uncommon ones, with the same observable result.

[Current public API](../../modules/mrknlib/README.md) · [Parity tracker](Parity.md) · [Roadmap](Roadmap.md) · [Release 2 backlog](Release-2.md)

## Who this is for

A Jai programmer should be able to open a window, react to input, draw a scene and play sound without learning a graphics API first. An experienced caller can own the event loop, inspect failures, measure costs and control when resources are released.

The [pointer example](../../README.md#run-the-pointer-example) is the first test. Open a resizable window and draw a rectangle centered on the pointer. Each click changes its color once. Escape and the close button both work. The example needs no device setup, shader code or swapchain management in Jai.

The first-use guide should show a short caller-owned loop with automatic polling and current frame timing. The caller controls iteration, exit and resources. Skipped presentation remains distinct from failure, diagnostics stay visible, and leaving the loop early, including after a draw error, safely discards pending work. Keep explicit frame calls, separate polling and host SDL forwarding unchanged on the same renderer. Choose the simple interface by compiling real Jai callers. [#97](https://github.com/markinspencer/mrknlib/issues/97)

Release 2 adds an independent project test. Add a moving sprite, label and 3D view using the public guide and its simple loop by default. Check both loop paths at release review. Recover from a missing file or misplaced draw without restarting. Move the package and run it on Windows x64 with Vulkan. [R2 acceptance](../../verification/scenarios/release-2.md) includes functional frame timing, rendering, safety, documentation and independent review. Keep existing Direct3D 12 support and report any missing coverage explicitly.

[Release 2b](Release-2b.md) brings the R2 features to Direct3D 12, verifies the same public examples on both renderers and measures frame times and pacing. Reserve full performance comparisons and performance claims for that milestone and for [static mesh storage](Mesh-storage.md). New 2D work after R2 starts [on Vulkan](Release-3-4.md#vulkan-first). A Vulkan result alone cannot establish two-backend parity.

## What parity means

- The [pinned inventory](Parity.md) covers every public function in `raylib.h` and `raymath.h` at the 6.2 release. The [supporting contracts](Parity/Support.md) cover values, options, callbacks, file formats and the data those functions consume or return.
- Give the public calls [the shape of raylib's](API-2D.md#naming): its names in snake_case, its parameters, order, units and defaults. One Jai call can cover several reference calls that differ only in their parameters.
- Match behavior. Each variant still needs evidence, including defaults, units, valid inputs, ownership and errors. A documented native Jai operation can qualify on the same terms.
- Preserve one `mrknlib` import. Use Jai values and explicit cleanup. Keep the ordinary path independent of SDL types and native graphics objects. Advanced controls need a documented equivalent, even if the renderer uses another mechanism.
- Use the same drawing source on Vulkan and Direct3D 12. A selectable backend may change the build. It must never silently substitute the other renderer. A call that a renderer cannot carry out yet returns a clear error.
- Existing calls change to raylib's shape before the [lock of the 2D calls](Release-3-4.md#how-the-lock-works), and 3D calls in R6. After its lock an area keeps earlier behavior available. The roadmap says [which calls stay stable](Roadmap.md#which-calls-stay-stable). An intentional syntax change includes a migration example and updated callers, tests and documentation. An unimplemented option stays open.
- Start with Windows x64. The reference covers the public library and math API. This comparison excludes the C binary interface, C++ overload syntax, direct OpenGL bindings in rlgl, separate libraries such as raygui and other operating systems. Public shader, stereo, input and platform capabilities in `raylib.h` remain in scope.

## Official Jai and the temporary compiler

**Target the official Jai language and the modules shipped by Thekla.** Jacket lets us develop and test mrknlib until Jai becomes publicly available. Keep its compiler switches, extensions and binding choices replaceable. The public API must remain usable through one `mrknlib` import without exposing a Jacket-only type or requiring an extension import.

### Before implementing a capability

Use the [Jai library audit](Parity/Jai.md) and the [source register](Parity/Jai-sources.md). Prefer an official operation when it meets the documented behavior. A native expression or overload may serve several rows. Avoid duplicating an operation of Jai's own modules just to match a C name. Adapt differences in units, layout, lifetime or errors once at the boundary. Keep the remaining behavior in mrknlib.

An official language rule can settle syntax. Module availability requires the relevant distribution or a versioned first-party declaration. Confirm actual behavior with that compiler. Historical demos, tutorials and results from Jacket can suggest tests. They cannot close an official compatibility check, justify a promised speedup or prove that Jai lacks a feature.

When official evidence is unavailable, continue authorized work with a private, replaceable implementation and record the outstanding comparison. Keep public types independent until layout and semantics are established. For math, check zero vectors, tolerance, matrix order, projection depth and quaternion signs before adopting any shared representation.

### Switching to the public toolchain

When Jai is publicly available, pin the official compiler and module revision. Make it the reference for new builds. Recheck the [temporary dependencies](Parity/Jai.md#temporary-dependencies) using a clean environment without Jacket on the module search path.

Build an external consumer and the affected examples, tests and benchmarks. Keep the same ordinary caller on Vulkan and Direct3D 12. Compare real frames, events, decoded assets, timing and captured audio as applicable. Record any migration, reconcile differences and retire the temporary paths after the replacements pass. A failed import, silent fallback or missing backend leaves the affected check open.

Keep the toolchain verdict separate from feature coverage. Record which compiler and modules produced each result, including results obtained before the public release. Existing Windows evidence remains valid for the recorded build. A Jacket pass alone cannot establish official Jai support.

## What finishes the library

A standalone example and repeatable checks must demonstrate each capability. Related rows can share a scenario if it tests every claimed behavior. Compare outputs with a known result or the pinned reference. Include a failure or boundary case that can catch a regression.

R8 requires every function and supporting contract to pass independent review on one Windows candidate. Check rendered pixels on both backends. Check input events, decoded assets, timing and audio output directly where they apply. Record untested hardware and any missing evidence. Those gaps stay open.

Only an explicit decision can change this target. Later raylib releases have separate inventories. Use small examples and isolated fixtures throughout. Game development waits for the parity review and a separate user instruction. Publication also requires a separate decision.

## Release 1 baseline

[Release 1 passed its Windows review](https://github.com/markinspencer/mrknlib/issues/42) at `761be08`. The following sections preserve its scope and checks. See the [original backlog](Backlog.md), [architecture](Architecture.md) and [Release 1 prompt](Start.md). The prompt applies only to that release.

## What ships in the first release

| Phase | What a library user can do | Evidence at review |
| --- | --- | --- |
| M1 | Open a window, read keys and pointer input, draw rectangles and exit cleanly | Standalone example and a separate 1,000-rectangle batch test |
| M2 | Transform points, pan and zoom a 2D camera | Screen and world coordinates agree after resize |
| M3 | Draw shapes, images, sprites and atlas regions | Ordered overlapping draws match a reference |
| M4 | Apply a custom shader and draw into a texture | Parameters change the intended draws and default state returns |
| M5 | Measure and draw text with a documented glyph and layout subset | Bounds, baseline and fallback agree with a fixed font fixture |
| M6 | Use a 3D camera, draw indexed geometry and load a small static model | Depth and texture orientation are correct with a 2D overlay |
| M7 | Draw repeated geometry efficiently and skip invisible work | Paired image checks and timings for 100, 1,000 and 10,000 objects |
| M8 | Load, play, adjust and stop short sound effects | Captured or heard output and a usable window when audio is unavailable |
| M9 | Run the same Windows examples on Vulkan and Direct3D 12 | Verified output from both backends and a final independent assessment |

Each phase includes usable examples, instructions and regression checks. Keep diagnostic counters and stress fixtures out of the introductory program.

## Public interface

- Prefer small procedures, ordinary Jai values, documented defaults and explicit cleanup. The caller owns its loop and decides when to draw.
- Keep the public surface focused on common operations. Custom effects and offscreen drawing in M4 use simple scoped calls. Revisit public render passes, external devices, native handles and command recording after this release.
- Specify coordinates, colors, error behavior and resource ownership where callers first encounter them. Report initialization and asset failures in a form a program can handle.
- Keep the same client source for both renderers. Backend selection may change configuration. Switching backends must not require replacing the drawing calls.

## Windows verification checklist

Windows is the only release platform. #41 requires both runs below on the same release candidate. #42 independently reviews that evidence.

| Windows renderer | Required evidence |
| --- | --- |
| Vulkan | Run the full checklist and save reference images, diagnostics and timings. |
| Direct3D 12 | Repeat the checklist and compare the outputs with the Vulkan run. |

Run each backend in a real Windows graphical session. Record the candidate revision, Windows version, CPU architecture, GPU, driver or runtime, toolchain, actual selected backend and commands. Document tested configurations without claiming untested minimum versions.

1. Build a separate consumer from a clean checkout. Verify missing prerequisites and explicit unsupported renderer requests produce actionable errors.
2. Run the M1 sample. Inspect visible output and exercise input, resize, minimize, restore and both exit paths. Check presentation and shutdown diagnostics.
3. Run M2 through M6 fixtures. Inspect images, colors, clipping, coordinate conversion, font metrics, depth and shader output. Define any image tolerances before comparison and explain their scope.
4. Run the M1 batch test and M7 paired benchmarks. Record native counts and frame times under matched settings. Compare correctness before interpreting speed.
5. Verify M8 sound output and the unavailable-device path on Windows. Audio evidence may be shared between renderers on the same host and revision if both drawing loops were exercised during playback.

Inspect actual rendered frames. Keep the release open if either backend lacks a passing run.

## Release boundary

The Release 1 deliverable is a reusable library, its examples, test fixtures, documented dependencies and local verification evidence. Game rules, genres, simulations, networking, editors, general asset pipelines, complex text shaping and skeletal animation are outside this release. Use original or redistributable fixtures and record their provenance.

Release 1 is complete when all indexed tickets and their required follow-ups have passed their checks and independent reviews, and the final Windows candidate passes on both renderers. Publication is a separate decision.
