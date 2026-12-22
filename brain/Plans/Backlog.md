# Release 1 backlog

[Release 1](https://github.com/markinspencer/mrknlib/milestone/3?closed=1) targets Windows only. Its 39 tickets span nine phases. Reading this page or editing an issue does not start work.

Read the [specification](Specification.md), [architecture](Architecture.md) and [launch instructions](Start.md). Open [GitHub Issues](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) to see current status and prerequisites.

## How to read the board

A Ready issue is pending. Its prerequisites must be Complete before it can start. The last ticket in each phase is an automatic independent review. A failed review blocks the next phase. M9 ends with a local release assessment. Publishing requires separate permission.

The numbered links below define the release. Setup tasks, unrelated board entries and new requests stay outside this scope. The linked GitHub issues hold the checks and evidence.

## M1 Window, input and drawing

Draw a pointer-following rectangle, then verify a 1,000-rectangle batch.

- [#4 Build a standalone Jai consumer](https://github.com/markinspencer/mrknlib/issues/4)
- [#5 Own the SDL3 window lifecycle](https://github.com/markinspencer/mrknlib/issues/5)
- [#6 Expose per-frame keyboard and pointer state](https://github.com/markinspencer/mrknlib/issues/6)
- [#7 Present a Vulkan clear color](https://github.com/markinspencer/mrknlib/issues/7)
- [#8 Compile and validate the first HLSL shaders](https://github.com/markinspencer/mrknlib/issues/8)
- [#9 Protect frame resources through resize and shutdown](https://github.com/markinspencer/mrknlib/issues/9)
- [#10 Draw one rectangle through the public API](https://github.com/markinspencer/mrknlib/issues/10)
- [#11 Batch compatible rectangle draws](https://github.com/markinspencer/mrknlib/issues/11)
- [#12 Ship a minimal drawing example](https://github.com/markinspencer/mrknlib/issues/12)
- [#13 Review the first drawing API](https://github.com/markinspencer/mrknlib/issues/13) **Automatic review**

## M2 Math and cameras

Transform points and move a 2D camera without changing world data.

- [#14 Define vector and transform conventions](https://github.com/markinspencer/mrknlib/issues/14)
- [#15 Add a 2D camera and coordinate conversion](https://github.com/markinspencer/mrknlib/issues/15)
- [#16 Review transforms and camera behavior](https://github.com/markinspencer/mrknlib/issues/16) **Automatic review**

## M3 Textures, sprites and shapes

Draw textured and solid 2D scenes with predictable overlap.

- [#17 Upload and release textures](https://github.com/markinspencer/mrknlib/issues/17)
- [#18 Draw sprites and atlas regions](https://github.com/markinspencer/mrknlib/issues/18)
- [#19 Draw lines and circles with sprites](https://github.com/markinspencer/mrknlib/issues/19)
- [#20 Review a mixed 2D scene](https://github.com/markinspencer/mrknlib/issues/20) **Automatic review**

## M4 Shaders and render targets

Use a custom effect and display an offscreen image.

- [#21 Apply a custom shader to a draw group](https://github.com/markinspencer/mrknlib/issues/21)
- [#22 Draw into a texture and sample the result](https://github.com/markinspencer/mrknlib/issues/22)
- [#23 Review effects and target isolation](https://github.com/markinspencer/mrknlib/issues/23) **Automatic review**

## M5 Fonts and text

Measure and draw a documented set of glyphs.

- [#24 Load a font and measure text](https://github.com/markinspencer/mrknlib/issues/24)
- [#25 Draw text with reusable glyphs](https://github.com/markinspencer/mrknlib/issues/25)
- [#26 Review text layout and rendering](https://github.com/markinspencer/mrknlib/issues/26) **Automatic review**

## M6 3D cameras, meshes and models

Display an indexed mesh and a model with correct depth.

- [#27 Add a 3D camera and depth testing](https://github.com/markinspencer/mrknlib/issues/27)
- [#28 Draw reusable indexed meshes](https://github.com/markinspencer/mrknlib/issues/28)
- [#29 Load a small static model](https://github.com/markinspencer/mrknlib/issues/29)
- [#30 Review the 3D path and 2D overlay](https://github.com/markinspencer/mrknlib/issues/30) **Automatic review**

## M7 Instancing and culling

Measure large scenes against a visually equivalent reference.

- [#31 Establish a repeatable graphics benchmark](https://github.com/markinspencer/mrknlib/issues/31)
- [#32 Instance repeated meshes](https://github.com/markinspencer/mrknlib/issues/32)
- [#33 Cull objects outside the camera view](https://github.com/markinspencer/mrknlib/issues/33)
- [#34 Review rendering costs and correctness](https://github.com/markinspencer/mrknlib/issues/34) **Automatic review**

## M8 Audio

Play and control short sound effects alongside drawing.

- [#35 Open audio output and load a short clip](https://github.com/markinspencer/mrknlib/issues/35)
- [#36 Play and control overlapping sounds](https://github.com/markinspencer/mrknlib/issues/36)
- [#37 Review audio alongside rendering](https://github.com/markinspencer/mrknlib/issues/37) **Automatic review**

## M9 Direct3D 12 and release verification

Verify the same Windows release candidate on Vulkan and Direct3D 12.

- [#38 Bring up Direct3D 12 on Windows](https://github.com/markinspencer/mrknlib/issues/38)
- [#39 Port 2D drawing and effects to Direct3D 12](https://github.com/markinspencer/mrknlib/issues/39)
- [#40 Port 3D and bulk drawing to Direct3D 12](https://github.com/markinspencer/mrknlib/issues/40)
- [#41 Verify Windows on both backends](https://github.com/markinspencer/mrknlib/issues/41)
- [#42 Review the Windows release](https://github.com/markinspencer/mrknlib/issues/42) **Automatic review**
