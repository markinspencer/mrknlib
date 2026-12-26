# Release 3 and Release 4 · Core, math and 2D drawing

Finish everything a 2D program needs, on Vulkan first, and fix its calls early.
R3 covers [core](Parity/Core.md) and [math](Parity/Math.md). R4 covers [shapes](Parity/Shapes.md) and [images](Parity/Textures.md).

**The maintainer authorized both releases on 2026-12-26.** They run side by side and do not wait for the
[last R2b checks](Release-2b.md#scope-and-order).

## Vulkan first

New 2D work goes to Vulkan. New Direct3D 12 work follows once Vulkan works, not beside it.
What Direct3D 12 can do today keeps working. A new drawing call returns a clear error there until
[#110](https://github.com/markinspencer/mrknlib/issues/110) adds it.

## Preview first, full checks after

**On the morning of Sunday 2026-12-27 someone can write simple 2D games like Snake and Breakout on Vulkan,
and does not have to change that code later.**

For that, the calls of #103 to #107 and event waiting and screenshots from #108 work in a simple implementation.
Text and sound keep what works today. The preview has its own branch, separate from `main`.
A feature counts as working there when all of this holds:

- A model of another vendor than the writer's reviewed its calls once.
- It was seen on the screen with the expected result.
- Vulkan validation is clean for it.
- The existing scenes still draw.

Never present something as working that crashes or draws wrongly.

After that morning come custom shaders, the [full checks](#full-checks-per-ticket), edge cases and performance,
then Direct3D 12. `main` gets each part after its full checks. The preview closes no ticket and gets no release tag.

## Work packages until Sunday morning

## Order of the tickets

| Step | Work |
| --- | --- |
| 1 | #103 and #104, with the Vulkan base of #105 beside them |
| 2 | #105, #106 and #107, with event waiting and screenshots from #108. The preview ends here. |
| 3 | #109 right after the preview, beside the full checks of #103 to #107 |
| 4 | The rest of #108 and the release checks |
| 5 | #110, also called R4b |

**Only one ticket at a time edits the Vulkan backend.** #105, #106 and #109 take turns. Vertical sync and multisampling
in #107 need the backend too, so they wait for a free turn.
GitHub does not block every step of this order. Follow the table when you choose the next ticket.

## Tickets

| Ticket | Release | Content | Open functions |
| --- | --- | --- | ---: |
| [#103](https://github.com/markinspencer/mrknlib/issues/103) | R3 | Merge #101: files, paths, codecs, math, collisions, splines, input, recordings, cameras, colors and CPU images | |
| [#104](https://github.com/markinspencer/mrknlib/issues/104) | R4 | [Lock the interface](#how-the-lock-works) | |
| [#105](https://github.com/markinspencer/mrknlib/issues/105) | R4 | Colored and textured triangles as the base, all shapes, a 2D camera scope, blending with custom factors, clipping, clearing inside a pass and targets that keep their contents | 58 |
| [#106](https://github.com/markinspencer/mrknlib/issues/106) | R4 | Texture updates, reading back textures and the screen, validity queries, image and target formats, filter and wrap modes, mip levels, fractional and flipped source regions, three-patch and nine-patch | 16 |
| [#107](https://github.com/markinspencer/mrknlib/issues/107) | R3 | Window state, size, position, limits, icons and fullscreen, monitors, startup options, readiness and the size of the active target | 41 |
| [#108](https://github.com/markinspencer/mrknlib/issues/108) | R3 | Event waiting and screenshots for the preview. Later what 2D does not need: picking with orthographic cameras, asset loading through the file callbacks, trace messages, playback of window events, and desktop checks of the clipboard, cursor, dropped files, links, typed text and key names. | 27 |
| [#109](https://github.com/markinspencer/mrknlib/issues/109) | R4 | Shaders from files and from source, typed values by name, a second texture and safe release | 9 |
| [#110](https://github.com/markinspencer/mrknlib/issues/110) | R4b | The drawing of #105, #106 and #109 on Direct3D 12, without a change to any public call | |

The numbers count the functions that the parity tables of #101 list as Missing or Partial. 26 more functions of R3
wait for [physical devices](#what-waits). #103 reviews the functions that #101 lists as Mapped.

The [option groups](Parity/Support.md#options-and-flags) belong to these tickets. `BlendMode` goes with #105.
`PixelFormat`, `TextureFilter`, `TextureWrap` and `NPatchLayout` go with #106, `ConfigFlags` with #107 and the
shader data types with #109. #108 settles the keys and mouse buttons that have no name yet.

## How the lock works

The lock covers window, input, files, math, 2D camera, shapes, sprites, images, textures, targets, blending,
clipping, and the text and sound calls. Custom shaders are added to it with #109. 3D stays outside.

**The shape of the interface stays as the [API review](API-review.md) and the [specification](Specification.md#what-parity-means) describe it.**
An existing call keeps its name, parameters and defaults, unless a change now avoids a break later.

1. #104 lists every call in one document with its Jai signature, defaults, errors, ownership and the raylib functions it covers.
2. Every remaining breaking change happens in this one step. The examples and guides change with it, and a table shows each old call beside the new one.
3. Each drawing call gets a design that Vulkan and Direct3D 12 can both carry out.
4. The calls are locked once they are reviewed. The work behind them goes on. A call that is not built yet returns an
   error that says so.
5. If a full check shows that a locked call cannot stay as it is, the maintainer decides.

After that, the [promise in the roadmap](Roadmap.md#which-calls-stay-stable) applies.

## Full checks per ticket

A ticket closes only with these checks. They stay on purpose, because without them the lock would mean little.

- A model of another vendor than the writer's reviews the exact commit of every change independently.
- Inspect the rendered output on Vulkan with validation active. Compare it with values that come from the requirement,
  and look at it on the screen.
- Before each merge into `main`, Direct3D 12 builds and passes a short check of the existing scenes. Run the
  [example block](../../verification/scenarios/windows.md#run-the-examples) with `'d3d12'`.
- After each large drawing change, check the draw counts and run the quick checks of the
  [automatic selection](../../verification/scenarios/benchmark.md#compare-revisions).

| Ticket | Also required |
| --- | --- |
| #103 | Review the results, the interface, the parity rows and the handling of damaged files. Check input, cursor, clipboard and images on the desktop. |
| #104 | A program that uses every call compiles. A reader who knows only the document writes a small 2D program. |
| #105 | Check the pixels of each shape and blend mode, of clipping and of a rotated and zoomed camera. The drawing state returns to its default after each scope and after a failed call. Existing scenes keep their pixels and draw counts. |
| #106 | Check drawn and read back pixels at edges, borders and flips. Updating or releasing a texture leaves queued draws alone. Ordinary frames copy nothing more than before. |
| #107 | Confirm each call with an independent Windows query, on two monitors where it matters. Existing drawing continues on both renderers after resize, fullscreen, minimize, restore and a move to the other monitor. |
| #108 | Replay an input sequence across resize and focus changes. Every Core and Math row has evidence or names its accepted gap. |
| #109 | A shader changes only the draws inside its scope. Unknown names and broken shaders give a useful error. Releasing a shader leaves queued draws alone. |
| #110 | Every R4 drawing check passes with the debug layer active and the same expected pixels. No call returns the temporary error any more. |

## Release checks

R3 and R4 each end with a check of one exact commit and an independent review with
[reflection](../../tools/workflow.md#reflect-at-the-end-of-a-phase). R3 uses phase M14 and R4 uses phase M15.

- R4 passes with its new drawing on Vulkan and the short check on Direct3D 12. Its drawing rows become
  [Verified](Parity.md#coverage-rules) only after #110, because they need both renderers.
- R3 passes while the rows for physical devices stay open.

The roadmap names the [approved tags](Roadmap.md#github-milestones-and-versions).

## What waits

- **Physical devices.** Controllers, touch screens and horizontal wheels are [#102](https://github.com/markinspencer/mrknlib/issues/102),
  outside R3 and R4. R8 needs the results or an accepted gap.
- **Five file formats.** PEP, KTX, ASTC, PKM and PVR move to R8. raylib switches them off by default.
- **The long timing comparison after R4.** It runs with the [static mesh storage](Mesh-storage.md#revisions-to-compare).
  Until then only the quick checks can show a slowdown since R2b.
- **R4b.** #110 has no milestone and no version yet.

## Expected dates

These are expectations of 2026-12-26, not promises.

| Result | Expected |
| --- | --- |
| 2D preview on Vulkan with locked calls | Sunday 2026-12-27 in the morning, tight |
| Custom shaders, full checks and fixes | From Sunday 2026-12-27 on |
| 2D drawing on Vulkan complete | 2026-12-30 to 2027-01-01 |
| R3 | 2026-12-30 to 2026-12-31 |
| R4 with shaders | First week of January 2027 |
