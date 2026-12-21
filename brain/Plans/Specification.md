# mrknlib product specification

**Release 1 targets Windows only.** The [pointer example](../../README.md#run-the-pointer-example) shows how to open a window, read input, and draw a rectangle with the current API.

The [backlog](Backlog.md) defines the release scope and the [architecture](Architecture.md) describes the design. Development requires explicit user authorization. The [launch prompt](Start.md) covers starting or resuming work.

## Who this is for

A Jai programmer should be able to open a window, react to input, draw a scene and play a sound without learning a graphics API first. A developer drawing thousands of objects should be able to measure what the library submits and where frame time goes. Use raylib as a reference for ease of use. Design the public interface for Jai.

The first measure of success is a separate program that imports mrknlib. It opens a resizable window, clears the background and draws a rectangle centered on the pointer. Each click changes its color once. Escape and the close button both work. A reader should see the entire interaction in the example. They should never have to create a device, write a shader or manage a swapchain to achieve it.

## What ships in the first release

| Milestone | What a library user can do | Evidence at review |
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

Each milestone includes usable examples, instructions and regression checks. Keep diagnostic counters and stress fixtures out of the introductory program.

## Public interface

- Prefer small procedures, ordinary Jai values, documented defaults and explicit cleanup. The caller owns its loop and decides when to draw.
- Keep the public surface focused on common operations. Custom effects and offscreen drawing in M4 use simple scoped calls. Revisit public render passes, external devices, native handles and command recording after this release.
- Specify coordinates, colors, error behavior and resource ownership where callers first encounter them. Report initialization and asset failures in a form a program can handle.
- Keep the same client source for both renderers. Backend selection may change configuration. Switching backends must not require replacing the drawing calls.

## Windows verification checklist

Windows is the only release platform. T-042 requires both runs below on the same release candidate. T-045 independently reviews that evidence.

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

The deliverable is a reusable library, its examples, test fixtures, documented dependencies and local verification evidence. Game rules, genres, simulations, networking, editors, general asset pipelines, complex text shaping and skeletal animation are outside this release. Use original or redistributable fixtures and record their provenance.

The release is complete when all indexed tickets and their required follow-ups have passed their checks and independent reviews, and the final Windows candidate passes on both renderers. Publication is a separate decision.
