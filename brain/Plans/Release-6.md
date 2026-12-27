# Release 6 · 3D

Everything a 3D program needs, on Vulkan first, with the calls of raylib.
[Interface for 3D programs](API-3D.md) · [Feature tracker for models](Parity/Models.md) · [Roadmap](Roadmap.md#what-comes-after-2d)

**The maintainer accepted the list of calls on 2026-12-26.** R6 follows the way of [R3 and R4](Release-3-4.md): a preview first, then the full checks.
R6 is phase M16.

## Where it stands

| Part | State |
| --- | --- |
| Packages 1 to 9, 11 and 12: matrices, cameras, 3D view, shapes, meshes, materials, models, rays, generators, model files and animation | Built on the preview branch |
| Corrections from two reviews, one of the model files and one of the animations | In progress on the preview branch. They change no call. |
| [#109](https://github.com/markinspencer/mrknlib/issues/109), shaders for 2D and 3D shapes | In progress |
| Package 10, shaders on meshes and the light example | Open. It waits for #109. |
| Package 14, the joint check | Open. It waits for package 10. |
| Package 15, the rest | Open. It follows the joint check. |

**Nothing of this is on `main` yet.** Every ticket of R6 stays open until its [full checks](#from-the-preview-to-main) pass.

## Vulkan first

New 3D work goes to Vulkan. What Direct3D 12 can draw today it still draws, under the new names. Two kinds of meshes are an exception on the preview
branch, and the [compatibility review](#from-the-preview-to-main) covers them.
A new drawing call returns the common error there. The [interface note](API-3D.md#direct3d-12) lists the cases.
A ticket of its own adds them after R6, as [#110](https://github.com/markinspencer/mrknlib/issues/110) does for 2D.

## Tickets

| Ticket | Packages | Content |
| --- | --- | --- |
| [#104](https://github.com/markinspencer/mrknlib/issues/104) | 1 | `Matrix`, the names of `raymath.h` and `RenderTexture2D.depth`. They belong to the [2D lock](Release-3-4.md#how-the-lock-works). |
| [#115](https://github.com/markinspencer/mrknlib/issues/115) | 2, 8 | Cameras, 3D view, picking, rays, boxes and spheres |
| [#116](https://github.com/markinspencer/mrknlib/issues/116) | 3, 4 | Depth, blending, lines, orthographic views, 3D in render textures and the basic shapes |
| [#117](https://github.com/markinspencer/mrknlib/issues/117) | 5, 6, 9 | Meshes, materials, models, billboards, generators and rays against meshes |
| [#118](https://github.com/markinspencer/mrknlib/issues/118) | 7, 11, 12a | OBJ with MTL, glTF, GLB and IQM |
| [#119](https://github.com/markinspencer/mrknlib/issues/119) | 12b, 12c | Animations of IQM and glTF files |
| [#109](https://github.com/markinspencer/mrknlib/issues/109) | | Shaders for 2D, 3D shapes and lines. The ticket belongs to R4. |
| [#120](https://github.com/markinspencer/mrknlib/issues/120) | 10 | Shaders on meshes and models, light example |
| [#121](https://github.com/markinspencer/mrknlib/issues/121) | | Independent review of the release |

Package 14 is the joint check of the preview. It closes no ticket. Package 15 gets a ticket of its own.

## Packages

Each package has one writer, its own files and one fresh reviewer, who runs a model of another vendor than the writer's. Package 5 still needs
[such a look](#from-the-preview-to-main). Only one package at a time edits the Vulkan backend.

| Package | After | Content | Seen on the screen |
| --- | --- | --- | --- |
| 1 | | Matrix type, matrix and rotation names, `RenderTexture2D.depth` | Existing scenes unchanged. Numbers are compared without a window. |
| 2 | 1 | Cameras, 3D view, picking, degrees, clip planes | A point with a known position lands on the calculated pixel. |
| 3 | 2 | Shared depth, blending, lines, orthographic views, 3D in render textures | Two views share depth. A half transparent triangle shows what is behind it. The same scene looks the same in a render texture and in the window. A cube has equal edges in an orthographic view. |
| 4 | 3 | Basic shapes | Every shape is closed from all sides and matches raylib's picture. |
| 5 | 3 | Meshes, materials, release rules, copies, `update_mesh_buffer` | A hand-made triangle with a texture. 10,000 copies in two colors. A mesh that changes between two draws of one frame shows both states. |
| 6 | 5 | Models, boxes, billboards, one `load_model` for all files | A billboard faces the viewer from every side. A model stands turned by 90 degrees. The old OBJ example looks as before. |
| 7 | 5, 6 | OBJ with MTL. Its new reader replaces `load_obj`. | A file with two materials and polygons |
| 8 | 1 | Rays, boxes and spheres | Not needed for the results, known distances decide. The picking example marks what the mouse points at. |
| 9 | 5 | Mesh generators, tangents, rays against meshes | Every generated mesh has its texture, and none is inside out. |
| 11 | 5, 6 | glTF and GLB with materials and pictures | A file with several parts and pictures |
| 12a | 5, 6 | IQM with bones | raylib's figure stands still, and its bones have known positions. |
| 12b | 6, 12a | Playing one animation or blending two | Two animations at half blend |
| 12c | 11, 12b | Bones and animations of glTF | An animated file. A hat fixed to a bone stays on the head. |
| 10 | 4, 6, #109 | `material.shader` and the light example | raylib's basic lighting with four lamps, and a loaded model with the same shader. Today's lit scene looks the same with it. |
| 14 | 10 | Joint check by a fresh agent | All scenes above on one commit, with validation until each program exits, and a short check on Direct3D 12 |
| 15 | 14 | `draw_model_wires`, `load_materials`, `export_mesh`, `export_mesh_as_code`, cubemaps | Edges of a model. A sky from a cubemap. An exported mesh looks the same after loading. |

There is no package 13 in this plan. It takes out the old calls for lit meshes. That has to wait until light by shader works on Direct3D 12 too, so it belongs to the ticket after R6.

### What comes next

1. The corrections of the readers and animations, then a second look by their reviewers
2. #109, because package 10 needs its calls
3. Package 10, then package 14 with its fixes
4. Package 15

The full checks run beside the [performance work](Roadmap.md#performance-after-3d) that follows.

### What each renderer package must check

- A good frame follows a failed call, a canceled frame, a resize, and closing and reopening the window.
- Meshes, materials, models, animations, textures and shaders take their numbers from one counter, so no number means two things.
- A released mesh, material or shader leaves waiting draws alone. Every row of [the release rules](API-3D.md#who-releases-what) is checked with real meshes.
- Changing a camera, a material or a list of matrices after a call does not change that draw.
- A mesh with only positions and texture coordinates keeps its size in memory and its shader, so that the benchmark still measures the same work.

## Shaders need two more files

`load_shader` translates raylib's GLSL while the program runs. For that a game needs `shaderc_shared.dll`, which has the Apache 2.0 license, and the Visual C++ runtime beside it.
A program without shaders needs neither. A build of shaderc that does not need the runtime is a later task. It changes no call.

## From the preview to `main`

The preview proves that the calls work. These steps still stand between it and `main`:

1. **The 2D part goes first.** R6 builds on #103 to #107 and on the [2D lock](Release-3-4.md#how-the-lock-works) of #104, with `Matrix` and `RenderTexture2D.depth`.
2. **The full checks for each ticket.** They are the same [as in R3 and R4](Release-3-4.md#full-checks-per-ticket): an independent review of the exact commit,
   rendered output on Vulkan with validation, a short check on Direct3D 12 and the quick benchmark selection.
3. **A second look at the mesh package.** An agent of the same vendor as the writer finished the review of package 5. A reviewer of another vendor still has to read it.
4. **The compatibility review.** Removing `load_obj` breaks programs, and so do the new names. The review also covers the
   [silent changes](API-3D.md#what-changes-for-a-program-written-for-v021) and the two kinds of meshes that Direct3D 12 draws in `v0.2.1` and refuses with the new calls.
5. **The benchmark files.** The comparison knows its programs by their hash. The new names changed them, so they have to be registered again, once for all packages.
   Until then no comparison with an older version is valid.
6. **The parity tables.** The rows of R6 get their evidence. The rows for VOX and M3D move to R8 with #118.

### Extra checks for each ticket

| Ticket | Also required |
| --- | --- |
| #115 | raylib's camera examples, translated line by line, compile. Rays, boxes and spheres give known distances, also far from the origin and with invalid numbers. |
| #116 | Every shape beside raylib's picture. Exact diagonals and the corners of a wire cube, which could still differ by a pixel. |
| #117 | Every row of the release rules with real meshes: nothing is released twice, nothing crashes and nothing is left over. |
| #118 | Known files give the expected vertices, materials, pictures and bones. Damaged, cut and oversized files return an error and leave nothing behind. |
| #119 | Known bones have the expected positions between two poses and at half blend. |
| #120 | Four lamps switch on and off. Today's lit scene and the same scene with the shader agree within a stated tolerance. |
| #121 | A reader who knows only the guides writes a small 3D game. Every 3D row of the parity tables has evidence or names its accepted gap. |

R6 closes with #121 and its [reflection](../../tools/workflow.md#reflect-at-the-end-of-a-phase). The 3D calls are locked after it, as the 2D calls are after #104.

## What may wait

A call that waits either exists and returns an error that says so, or [is not in the module yet](API-3D.md#not-ready-yet). A program written with the other calls does not change later.

| What | Until |
| --- | --- |
| `draw_model_wires`, `load_materials`, `export_mesh`, `export_mesh_as_code` and cubemaps | Package 15 |
| VOX and M3D files | R8 |
| Stereo rendering, raylib's VR calls | R8 |
| Everything new on Direct3D 12, and the end of the old lit calls | A ticket after R6 |
| Bones on the graphics card, faster shapes, many single `draw_mesh` calls | [Performance after 3D](Roadmap.md#performance-after-3d) |
| [Static mesh storage](Mesh-storage.md) | #57 and #58 in the same step |
| A build of shaderc without the Visual C++ runtime | A later task |

These may not wait, because a game would look wrong or change later: the depth rules, blending, repeated textures, degrees in cameras, 3D in render textures,
the release rules, the clip planes, and the shape of `Mesh`, `Model` and `Material`.
