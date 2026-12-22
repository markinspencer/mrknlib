# Release 1 backlog

Release 1 targets Windows only. Its 39 tickets span nine milestones. Reading this page or editing an issue does not start work.

Read the [specification](Specification.md), [architecture](Architecture.md) and [launch instructions](Start.md). Open [GitHub Issues](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) to see current status and prerequisites.

## How to read the board

A Ready issue is pending. Its prerequisites must be Complete before it can start. The last ticket in each milestone is an automatic independent review. A failed review keeps the next milestone closed. M9 ends with a local release assessment. Publishing requires separate permission.

The numbered links below define the release. Setup tasks, unrelated board entries and new requests stay outside this scope. The linked GitHub issues hold the checks and evidence.

## M1 Window, input and drawing

Draw a pointer-following rectangle, then verify a 1,000-rectangle batch.

- [T-005 Build a standalone Jai consumer](https://github.com/markinspencer/mrknlib/issues/4)
- [T-006 Own the SDL3 window lifecycle](https://github.com/markinspencer/mrknlib/issues/5)
- [T-007 Expose per-frame keyboard and pointer state](https://github.com/markinspencer/mrknlib/issues/6)
- [T-008 Present a Vulkan clear color](https://github.com/markinspencer/mrknlib/issues/7)
- [T-009 Compile and validate the first HLSL shaders](https://github.com/markinspencer/mrknlib/issues/8)
- [T-010 Protect frame resources through resize and shutdown](https://github.com/markinspencer/mrknlib/issues/9)
- [T-011 Draw one rectangle through the public API](https://github.com/markinspencer/mrknlib/issues/10)
- [T-012 Batch compatible rectangle draws](https://github.com/markinspencer/mrknlib/issues/11)
- [T-013 Ship a minimal drawing example](https://github.com/markinspencer/mrknlib/issues/12)
- [T-014 Review the first drawing API](https://github.com/markinspencer/mrknlib/issues/13) **Automatic review**

## M2 Math and cameras

Transform points and move a 2D camera without changing world data.

- [T-015 Define vector and transform conventions](https://github.com/markinspencer/mrknlib/issues/14)
- [T-016 Add a 2D camera and coordinate conversion](https://github.com/markinspencer/mrknlib/issues/15)
- [T-017 Review transforms and camera behavior](https://github.com/markinspencer/mrknlib/issues/16) **Automatic review**

## M3 Textures, sprites and shapes

Draw textured and solid 2D scenes with predictable overlap.

- [T-018 Upload and release textures](https://github.com/markinspencer/mrknlib/issues/17)
- [T-019 Draw sprites and atlas regions](https://github.com/markinspencer/mrknlib/issues/18)
- [T-020 Draw lines and circles with sprites](https://github.com/markinspencer/mrknlib/issues/19)
- [T-021 Review a mixed 2D scene](https://github.com/markinspencer/mrknlib/issues/20) **Automatic review**

## M4 Shaders and render targets

Use a custom effect and display an offscreen image.

- [T-022 Apply a custom shader to a draw group](https://github.com/markinspencer/mrknlib/issues/21)
- [T-023 Draw into a texture and sample the result](https://github.com/markinspencer/mrknlib/issues/22)
- [T-024 Review effects and target isolation](https://github.com/markinspencer/mrknlib/issues/23) **Automatic review**

## M5 Fonts and text

Measure and draw a documented set of glyphs.

- [T-025 Load a font and measure text](https://github.com/markinspencer/mrknlib/issues/24)
- [T-026 Draw text with reusable glyphs](https://github.com/markinspencer/mrknlib/issues/25)
- [T-027 Review text layout and rendering](https://github.com/markinspencer/mrknlib/issues/26) **Automatic review**

## M6 3D cameras, meshes and models

Display an indexed mesh and a model with correct depth.

- [T-028 Add a 3D camera and depth testing](https://github.com/markinspencer/mrknlib/issues/27)
- [T-029 Draw reusable indexed meshes](https://github.com/markinspencer/mrknlib/issues/28)
- [T-030 Load a small static model](https://github.com/markinspencer/mrknlib/issues/29)
- [T-031 Review the 3D path and 2D overlay](https://github.com/markinspencer/mrknlib/issues/30) **Automatic review**

## M7 Instancing and culling

Measure large scenes against a visually equivalent reference.

- [T-032 Establish a repeatable graphics benchmark](https://github.com/markinspencer/mrknlib/issues/31)
- [T-033 Instance repeated meshes](https://github.com/markinspencer/mrknlib/issues/32)
- [T-034 Cull objects outside the camera view](https://github.com/markinspencer/mrknlib/issues/33)
- [T-035 Review rendering costs and correctness](https://github.com/markinspencer/mrknlib/issues/34) **Automatic review**

## M8 Audio

Play and control short sound effects alongside drawing.

- [T-036 Open audio output and load a short clip](https://github.com/markinspencer/mrknlib/issues/35)
- [T-037 Play and control overlapping sounds](https://github.com/markinspencer/mrknlib/issues/36)
- [T-038 Review audio alongside rendering](https://github.com/markinspencer/mrknlib/issues/37) **Automatic review**

## M9 Direct3D 12 and release verification

Verify the same Windows release candidate on Vulkan and Direct3D 12.

- [T-039 Bring up Direct3D 12 on Windows](https://github.com/markinspencer/mrknlib/issues/38)
- [T-040 Port 2D drawing and effects to Direct3D 12](https://github.com/markinspencer/mrknlib/issues/39)
- [T-041 Port 3D and bulk drawing to Direct3D 12](https://github.com/markinspencer/mrknlib/issues/40)
- [T-042 Verify Windows on both backends](https://github.com/markinspencer/mrknlib/issues/41)
- [T-045 Review the Windows release](https://github.com/markinspencer/mrknlib/issues/42) **Automatic review**
