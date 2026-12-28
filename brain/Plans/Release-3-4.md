# Release 3 and Release 4 · Core, math and 2D drawing

Finish everything a 2D program needs, on Vulkan first, and fix its calls early.
R3 covers [core](Parity/Core.md) and [math](Parity/Math.md). R4 covers [shapes](Parity/Shapes.md) and [images](Parity/Textures.md).

**Both releases passed on 2026-12-27.** This plan records their order, the lock and the checks. The preview branches
are no longer needed. The new drawing on Direct3D 12 followed with [#110](https://github.com/markinspencer/mrknlib/issues/110).
Tests with physical devices ([#102](https://github.com/markinspencer/mrknlib/issues/102)) are still open.

The maintainer authorized both releases on 2026-12-26. They ran side by side and did not wait for the
[last R2b checks](Release-2b.md#scope-and-order).

## Vulkan first

New 2D work went to Vulkan. Direct3D 12 followed once Vulkan worked, not beside it.
What it could do before kept working. A new drawing call returned a clear error there until
[#110](https://github.com/markinspencer/mrknlib/issues/110) added it.

## Preview first, full checks after

**On the morning of Sunday 2026-12-27 someone can write simple 2D games like Snake and Breakout on Vulkan,
and does not have to change that code later.**

For that, the calls of the [interface note](API-2D.md) work in a simple implementation. Their names and behavior are
raylib's. The preview has its own branch, separate from `main`.
A feature counts as working there when all of this holds:

- An [independent reviewer](../../AGENTS.md#subagent-delegation) checked its calls once.
- It was seen on the screen with the expected result.
- Vulkan validation is clean for it.
- The existing scenes still draw.

Never present something as working that crashes or draws wrongly.

After that morning come custom shaders, then [3D on the same path](Roadmap.md#what-comes-after-2d) with the [full checks](#full-checks-per-ticket)
of 2D beside it, then performance and Direct3D 12. The preview closes no ticket and gets no release tag.

### Branches

The preview branch is `2d-preview`. It exists only locally.

- #103 is dispatched from `main` as usual. Its first commit brings #101 as one squashed commit, and its fixes follow.
  The preview starts from that first commit.
- Every other package gets a local branch from the preview branch, in its own worktree. Use one ticket per branch and
  the normal commit format. Skip the dispatch queue, because GitHub still blocks these tickets.
- The coordinator adds each reviewed package to the preview branch.
- The preview reaches `main` only through the normal workflow with dispatch, lint, full checks and queue.
  Until then `main` takes no library work.

### One way to `main`

The tickets #103 to #109 and the [tickets of R6](Release-6.md#tickets) go to `main` as one candidate, one line with a commit for each ticket.
Its last commit has the files of the reviewed preview.

- The shaders of #109 belong to R4, and they are built on the 3D shapes and meshes. 2D alone would need a second version of them.
- The tickets change the same files. Checks of a state in between would test files that nobody ever uses.
- The full checks of all these tickets run once, on the last commit. Each ticket closes when its own checks have passed there.
- R3 and R4 may pass on the same commit. It gets both tags then.
- What the tickets #106, #107 and #108 still lack is built on the preview first.

## Work packages until Sunday morning

The [interface](API-2D.md) follows raylib. Existing calls change first, so that games written after that stay valid.

Three writers work at a time. Each package has its own files, so only the packages with a renderer step wait for each other.

| Package | Writer | Content | Files | Expected | Seen on the screen |
| --- | --- | --- | --- | --- | --- |
| Base | Coordinator, 3 | #101 as the first commit of #103, empty files with their `#load` lines | `module.jai` | 30 min | An existing scene |
| Games | 2 | Snake and Breakout with the calls of #101, to find defects early | `examples/snake.jai`, `examples/bricks.jai` | 45 min | Both are played from start to end |
| #103 fixes | 3 | The findings of the #101 review | `image_files`, `image_effects`, `collisions`, `platform/gestures`, guides | 2 h, review 25 min | Not needed. The inputs of the review give the results. |
| #104 base | 1 | The common Direct3D 12 error, one camera function for all 2D points | `render_state`, `draw_2d.jai`, `font.jai` | 30 min | Existing scenes unchanged |
| #104 names | 1 and 2 | Every existing 2D call in raylib's shape. Writer 1 changes the module, writer 2 all callers and guides. | [Interface note](API-2D.md), `modules/mrknlib`, `examples`, `verification/fixtures` | 90 min, review 25 min | Existing scenes unchanged, raylib's Snake and Breakout are played |
| #104 matrices | 1 | `Matrix` is Jai's `Matrix4`, the matrix and rotation calls get the [names of raylib's raymath](API-3D.md#matrices-and-rotations), and `RenderTexture2D` gets the field `depth`. 3D needs all three, but they belong to the [2D lock](#how-the-lock-works). | `vectors.jai`, `matrices.jai`, `quaternions.jai`, `camera.jai`, `textures.jai`, texture numbers in both renderers | 40 min, review 15 min | Existing scenes unchanged |
| #105 passes | 1 | Camera, blending, clipping, clearing, kept targets, shapes texture | `frame.jai`, `draw_data.jai`, `font.jai`, scope checks in `draw_3d.jai`, `render_state`, `vulkan` | 5 h, review 45 min | A turned camera with text, clipped additive overlap, a trail in a target |
| #105 shapes | 2 | All shapes as quads over the existing path | `shapes.jai` | 3 h, review 30 min | Every shape at half alpha without gaps or darker joins |
| #107 and event waiting | 3 | Window calls, monitors, event waiting | `window.jai`, `monitors.jai`, `platform`, `input.jai` | 5 h, review 40 min | Every state, both monitors and back |
| #106 images | 1 | Texture queries, conversion, formats, updates, mip levels, reading back | `textures.jai`, `vulkan` | 3 h, review 30 min | A changed tile, everything else unchanged |
| #106 sprites | 2, renderer part 1 | Regions, flips, patches, filter and wrap | `regions.jai`, renderer part `vulkan` and sprite shaders | 3 h, review 30 min | A flipped letter, patch corners, repeat and mirror |
| #108 capture | 1 | Reading the screen, screenshots | `capture.jai`, `vulkan` | 75 min, review 20 min | The PNG equals the window |
| Joint check | Fresh agent | All scenes on one commit, validation until exit, Direct3D 12 build | None | 90 min | Everything above |

**Order.** Start with the base and the games. Then the #103 fixes and #104 run side by side. The shapes follow #104.
CPU images, colors, gamepads and files get raylib's names in a second pass of #104 beside the renderer steps.
#107 follows the #103 fixes, and event waiting gets its own #108 branch after it. The renderer steps run one after the other: #104, passes, images, the shader part of the
sprites, capture. Writer 1 owns all of them, with the samplers, the batch keys, the choice of pipelines and the shader
packages. The part of the sprites without a renderer step runs beside them.

**Reviews.** Each package needs one fresh, read-only reviewer from another model vendor than its writer. A writer pauses to
free the slot. The fallback to the same vendor does not apply to the preview. #104 and the games may share one review of
about 25 minutes, and the review of the #103 fixes includes the base.

**Filter and wrap** start in the pixel shader with four texel reads. Trilinear and anisotropic sampling use a sampler.

**Dropped first when time runs out:** `RGBA16F` targets, anisotropy, `TRILINEAR` for sprites, physical monitor size and
the shape texture. A dropped call keeps its signature and returns an error that says so.
The interface note lists what [stays partial after the preview](API-2D.md#not-covered-yet). Those parts belong to the same
tickets and are finished before they close.

**Reading the screen** needs a copy of each frame, because a shown frame cannot be read later. A program that contains
`take_screenshot`, `load_image_from_screen` or `play_automation_event` therefore copies every shown frame on the graphics
card, also while it calls none of them. All other programs copy nothing. The full checks of #106 and #108 test both.

### What the renderer packages must check

- Draw a good frame after a failed call, after a canceled frame, after a resize, and after closing and reopening the window.
- A translucent draw in a target is multiplied by alpha once. Straight (243, 81, 54, 85) is stored as (81, 27, 18, 85).
- The camera moves draws before they are tested for visibility, also letters and circles.
- Filter, wrap, blend and clip are part of the batch comparison.
- An empty batch does not count as a target switch, and a filtered sprite is not treated as a mesh.
- Reading back and mip levels use the pixel size of the format, not always four bytes.
- A window pass that resumes after a target loads its contents from the right layout.
- The last screenshot survives a failed presentation and is gone when the window opens again.
- Event waiting counts the wake-ups with a time limit, so that a hang fails.

## Order of the tickets

| Step | Work |
| --- | --- |
| 1 | The [work packages](#work-packages-until-sunday-morning) of the preview |
| 2 | #109 and the [3D preview](Release-6.md) |
| 3 | The rest of #106, #107 and #108 on the preview |
| 4 | The [way to `main`](#one-way-to-main) with the full checks and the release checks |
| 5 | #110, also called R4b, [after the 3D preview](Roadmap.md#performance-after-3d) |

**Only one ticket at a time edits the Vulkan backend.** #105, #106, #109, the capture of #108 and the window flags of #107
take turns.
GitHub does not block every step of this order. Follow the table when you choose the next ticket.

## Tickets

| Ticket | Release | Content | Open functions |
| --- | --- | --- | ---: |
| [#103](https://github.com/markinspencer/mrknlib/issues/103) | R3 | Merge #101: files, paths, codecs, math, collisions, splines, input, recordings, cameras, colors and CPU images | |
| [#104](https://github.com/markinspencer/mrknlib/issues/104) | R4 | [Lock the interface](#how-the-lock-works) in the [interface note](API-2D.md) | |
| [#105](https://github.com/markinspencer/mrknlib/issues/105) | R4 | Colored and textured triangles as the base, all shapes, a 2D camera scope, blending with custom factors, clipping, clearing inside a pass and targets that keep their contents | 58 |
| [#106](https://github.com/markinspencer/mrknlib/issues/106) | R4 | Texture updates, reading back textures and the screen, validity queries, image and target formats, filter and wrap modes, mip levels, fractional and flipped source regions, three-patch and nine-patch | 16 |
| [#107](https://github.com/markinspencer/mrknlib/issues/107) | R3 | Window state, size, position, limits, icons and fullscreen, monitors, startup options, readiness and the size of the active target | 41 |
| [#108](https://github.com/markinspencer/mrknlib/issues/108) | R3 | Event waiting and screenshots for the preview, then what 2D does not need: picking with orthographic cameras, asset loading through the file callbacks, trace messages, playback of window events, and desktop checks of the clipboard, cursor, dropped files, links, typed text and key names. | 27 |
| [#109](https://github.com/markinspencer/mrknlib/issues/109) | R4 | New calls for shaders from files and from source, typed values by name, a second texture and safe release | 9 |
| [#110](https://github.com/markinspencer/mrknlib/issues/110) | R4b | The drawing of #105, #106 and #109 on Direct3D 12, and the work there that the window options of #107 and the screenshots of #108 need, without a change to any public call | |

The numbers count the functions that the parity tables of #101 list as Missing or Partial. 26 more functions of R3
wait for [physical devices](#what-waits). #103 reviews the functions that #101 lists as Mapped.

The [option groups](Parity/Support.md#options-and-flags) belong to these tickets. `BlendMode` goes with #105.
`PixelFormat`, `TextureFilter`, `TextureWrap` and `NPatchLayout` go with #106, `ConfigFlags` with #107 and the
shader data types with #109. #108 settles the keys and mouse buttons that have no name yet.

## How the lock works

The lock covers window, input, files, math, 2D camera, shapes, sprites, images, textures, targets, blending,
clipping, and the text and sound calls. 3D stays outside. The lock does not define shader calls. #109 only adds new ones.

1. **The calls get raylib's shape first.** The [interface note](API-2D.md) states the rules and lists the calls and changes.
2. #104 changes every existing call that the lock covers, with all examples, checks and guides. The breaks of #101 in `Camera2`,
   `Key` and `Rectangle` belong to that change. A table shows old and new calls.
3. Each drawing call has a design that Vulkan and Direct3D 12 can both carry out.
4. #104 locks the calls after the review and after they compile in the module. The work behind them goes on.
   A call that is not built yet returns an error that says so. A query without an error result returns its empty value.
5. If a full check shows that a locked call cannot stay as it is, the maintainer decides.

After that, the [promise in the roadmap](Roadmap.md#which-calls-stay-stable) applies.

## Full checks per ticket

A ticket closes only with these checks. They stay on purpose, because without them the lock would mean little.

- An [independent reviewer](../../AGENTS.md#subagent-delegation) checks the exact commit of every change.
- Inspect the rendered output on Vulkan with validation active. Compare it with values that come from the requirement,
  and look at it on the screen.
- Before each merge into `main`, Direct3D 12 builds and passes a short check of the existing scenes. Run the
  [example block](../../verification/scenarios/windows.md#run-the-examples) with `'d3d12'`.
- After each large drawing change, check the draw counts and run the quick checks of the
  [automatic selection](../../verification/scenarios/benchmark.md#compare-revisions).

| Ticket | Also required |
| --- | --- |
| #103 | Review the results, the interface, the parity rows and the handling of damaged files. Check input, cursor, clipboard and images on the desktop. |
| #104 | A program that uses every call compiles. A reader who knows only the module guides and the interface note writes a small 2D program. |
| #105 | Check the pixels of each shape and blend mode, of clipping and of a rotated and zoomed camera. A rejected call keeps the open scopes and earlier draws. Ending a scope restores its documented state, and ending a target restores the outer scopes. Existing scenes keep their pixels and draw counts. |
| #106 | Check drawn and read back pixels at edges, borders and flips. Updating or releasing a texture leaves queued draws alone. Ordinary frames copy nothing more than before. Programs that contain `take_screenshot`, `load_image_from_screen` or `play_automation_event` are the exception and copy every shown frame. |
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
  outside R3 and R4. R8 requires the results. Missing hardware or evidence leaves the affected work open.
- **Five file formats.** PEP, KTX, ASTC, PKM and PVR move to R8. raylib switches them off by default.
- **Compressed pictures on the graphics card.** `load_image` reads compressed DDS files. Textures from them come with the
  other compressed formats in R8. The calls stay the same.
- **The long timing comparison after R4.** It runs with the [static mesh storage](Mesh-storage.md#revisions-to-compare).
  Until then only the quick checks can show a slowdown since R2b.
- **R4b.** #110 is done. It has no milestone and no version of its own.

## Expected dates

These were the expectations of 2026-12-26. Development started at 08:46. R3, R4 and R6 passed on 2026-12-27.

| Result | Expected |
| --- | --- |
| Raylib's names are in, Snake and Breakout run, games can be written | 2026-12-26, about 13:00 |
| The fixes of #103 are in the preview | About 12:30 |
| Camera, blending, clipping and all shapes | About 18:00 |
| Windows, monitors, event waiting and texture updates | About 22:00 |
| Nine-patch, filter, wrap, screenshots and the joint check | 2026-12-27, about 03:00 |
| 2D preview on Vulkan with locked calls | 2026-12-27, 08:00, with the time since 03:00 as reserve for one failed round |
| Custom shaders, full checks and fixes | From 2026-12-27 on |
| 2D drawing on Vulkan complete | 2026-12-30 to 2027-01-01 |
| R3 | 2026-12-30 to 2026-12-31 |
| R4 with shaders | First week of January 2027 |
| 3D | Starts once the 2D interface is finished. Its dates follow with its call list. |
