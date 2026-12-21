# Release 1 backlog

Release 1 targets Windows only. Its 39 tickets span nine milestones. Reading this page or moving a card does not start work.

Read the [specification](Specification.md), [architecture](Architecture.md) and [launch instructions](Start.md). Open the [dashboard](../Dashboard.base) and select **All tasks** in Obsidian to see current status and prerequisites.

## How to read the board

A Ready card is pending. Its prerequisites must be Complete before it can start. The last ticket in each milestone is an automatic independent review. A failed review keeps the next milestone closed. M9 ends with a local release assessment. Publishing requires separate permission.

The numbered links below define the release. Setup tasks, unrelated board entries and new requests stay outside this scope. The ticket notes hold the live checks and evidence.

## M1 Window, input and drawing

Draw a pointer-following rectangle, then verify a 1,000-rectangle batch.

- [T-005 Build a standalone Jai consumer](../Tasks/T-005%20Build%20a%20standalone%20Jai%20consumer.md)
- [T-006 Own the SDL3 window lifecycle](../Tasks/T-006%20Own%20the%20SDL3%20window%20lifecycle.md)
- [T-007 Expose per-frame keyboard and pointer state](../Tasks/T-007%20Expose%20per-frame%20keyboard%20and%20pointer%20state.md)
- [T-008 Present a Vulkan clear color](../Tasks/T-008%20Present%20a%20Vulkan%20clear%20color.md)
- [T-009 Compile and validate the first HLSL shaders](../Tasks/T-009%20Compile%20and%20validate%20the%20first%20HLSL%20shaders.md)
- [T-010 Protect frame resources through resize and shutdown](../Tasks/T-010%20Protect%20frame%20resources%20through%20resize%20and%20shutdown.md)
- [T-011 Draw one rectangle through the public API](../Tasks/T-011%20Draw%20one%20rectangle%20through%20the%20public%20API.md)
- [T-012 Batch compatible rectangle draws](../Tasks/T-012%20Batch%20compatible%20rectangle%20draws.md)
- [T-013 Ship a minimal drawing example](../Tasks/T-013%20Ship%20a%20minimal%20drawing%20example.md)
- [T-014 Review the first drawing API](../Tasks/T-014%20Review%20the%20first%20drawing%20API.md) **Automatic review**

## M2 Math and cameras

Transform points and move a 2D camera without changing world data.

- [T-015 Define vector and transform conventions](../Tasks/T-015%20Define%20vector%20and%20transform%20conventions.md)
- [T-016 Add a 2D camera and coordinate conversion](../Tasks/T-016%20Add%20a%202D%20camera%20and%20coordinate%20conversion.md)
- [T-017 Review transforms and camera behavior](../Tasks/T-017%20Review%20transforms%20and%20camera%20behavior.md) **Automatic review**

## M3 Textures, sprites and shapes

Draw textured and solid 2D scenes with predictable overlap.

- [T-018 Upload and release textures](../Tasks/T-018%20Upload%20and%20release%20textures.md)
- [T-019 Draw sprites and atlas regions](../Tasks/T-019%20Draw%20sprites%20and%20atlas%20regions.md)
- [T-020 Draw lines and circles with sprites](../Tasks/T-020%20Draw%20lines%20and%20circles%20with%20sprites.md)
- [T-021 Review a mixed 2D scene](../Tasks/T-021%20Review%20a%20mixed%202D%20scene.md) **Automatic review**

## M4 Shaders and render targets

Use a custom effect and display an offscreen image.

- [T-022 Apply a custom shader to a draw group](../Tasks/T-022%20Apply%20a%20custom%20shader%20to%20a%20draw%20group.md)
- [T-023 Draw into a texture and sample the result](../Tasks/T-023%20Draw%20into%20a%20texture%20and%20sample%20the%20result.md)
- [T-024 Review effects and target isolation](../Tasks/T-024%20Review%20effects%20and%20target%20isolation.md) **Automatic review**

## M5 Fonts and text

Measure and draw a documented set of glyphs.

- [T-025 Load a font and measure text](../Tasks/T-025%20Load%20a%20font%20and%20measure%20text.md)
- [T-026 Draw text with reusable glyphs](../Tasks/T-026%20Draw%20text%20with%20reusable%20glyphs.md)
- [T-027 Review text layout and rendering](../Tasks/T-027%20Review%20text%20layout%20and%20rendering.md) **Automatic review**

## M6 3D cameras, meshes and models

Display an indexed mesh and a model with correct depth.

- [T-028 Add a 3D camera and depth testing](../Tasks/T-028%20Add%20a%203D%20camera%20and%20depth%20testing.md)
- [T-029 Draw reusable indexed meshes](../Tasks/T-029%20Draw%20reusable%20indexed%20meshes.md)
- [T-030 Load a small static model](../Tasks/T-030%20Load%20a%20small%20static%20model.md)
- [T-031 Review the 3D path and 2D overlay](../Tasks/T-031%20Review%20the%203D%20path%20and%202D%20overlay.md) **Automatic review**

## M7 Instancing and culling

Measure large scenes against a visually equivalent reference.

- [T-032 Establish a repeatable graphics benchmark](../Tasks/T-032%20Establish%20a%20repeatable%20graphics%20benchmark.md)
- [T-033 Instance repeated meshes](../Tasks/T-033%20Instance%20repeated%20meshes.md)
- [T-034 Cull objects outside the camera view](../Tasks/T-034%20Cull%20objects%20outside%20the%20camera%20view.md)
- [T-035 Review rendering costs and correctness](../Tasks/T-035%20Review%20rendering%20costs%20and%20correctness.md) **Automatic review**

## M8 Audio

Play and control short sound effects alongside drawing.

- [T-036 Open audio output and load a short clip](../Tasks/T-036%20Open%20audio%20output%20and%20load%20a%20short%20clip.md)
- [T-037 Play and control overlapping sounds](../Tasks/T-037%20Play%20and%20control%20overlapping%20sounds.md)
- [T-038 Review audio alongside rendering](../Tasks/T-038%20Review%20audio%20alongside%20rendering.md) **Automatic review**

## M9 Direct3D 12 and release verification

Verify the same Windows release candidate on Vulkan and Direct3D 12.

- [T-039 Bring up Direct3D 12 on Windows](../Tasks/T-039%20Bring%20up%20Direct3D%2012%20on%20Windows.md)
- [T-040 Port 2D drawing and effects to Direct3D 12](../Tasks/T-040%20Port%202D%20drawing%20and%20effects%20to%20Direct3D%2012.md)
- [T-041 Port 3D and bulk drawing to Direct3D 12](../Tasks/T-041%20Port%203D%20and%20bulk%20drawing%20to%20Direct3D%2012.md)
- [T-042 Verify Windows on both backends](../Tasks/T-042%20Verify%20Windows%20on%20both%20backends.md)
- [T-045 Review the Windows release](../Tasks/T-045%20Review%20the%20Windows%20release.md) **Automatic review**
