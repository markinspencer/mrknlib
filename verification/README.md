# Verify this project

Start with the [verification skill](../.agents/skills/verify-project/SKILL.md).
Run checks from the project root. The [workspace scenario](scenarios/workspace.md)
covers task tracking, the [parallel Git workflow](../tools/workflow.md), review
and recovery. A workspace check proves only those
properties it examines. Each runnable product feature needs its own evidence.

For R3 and R4, follow the [checks of their plan](../brain/Plans/Release-3-4.md#full-checks-per-ticket).
A 2D check needs rendered output on Vulkan and on Direct3D 12 with validation active.
So does a 3D check, also with your own shaders.
R2b uses the [full Windows checklist](scenarios/windows.md) with both
renderers on the same revision.
For a change to one feature, choose the relevant checks below.

Run the [package scenario](scenarios/package.md) after changes to standalone
builds, shader lookup or asset paths. Build from a separate project and compare
the rendered frames after moving the package. Run the recovery checks on both
renderers.

Run the [pointer checks](scenarios/pointer.md) on Windows after changes to
the example, its build instructions, or how input maps to drawing. Verify
the rectangle's position and color before and after resizing.

Run the [renderer checks](scenarios/renderers.md) after changes to backend
selection, presentation, resize, or shutdown. Check the same caller on
Direct3D 12 and Vulkan and verify startup failure and recovery. Use the
[renderer information scenario](scenarios/renderer-info.md) to compare
typed metadata with native diagnostics and inspect the public overlay.

Run the [2D comparison](scenarios/drawing.md) after changes to either
renderer or the shared 2D drawing code. Use the same fixtures and
compare the client images, target bytes, draw counts and resource
lifetimes on Windows.

Run the [SPIR-V and DXIL shader checks](scenarios/shaders.md) after changing the
solid, sprite, triangle, or mesh shaders or their build command. Run the
[Vulkan clear checks](scenarios/clear.md) after changing device selection,
presentation or renderer shutdown. Run the
[Vulkan frame checks](scenarios/frames.md) after changes to frame reuse,
resizing, presentation or renderer shutdown. Run [frame ownership and
recovery](scenarios/frame-recovery.md) on both renderers after changes
to frame lifetime, cancellation or queued resource retirement. Run the
[frame timing checks](scenarios/timing.md) for elapsed time, FPS, skipped
frames and the frame limit. Run the [scoped game loop checks](scenarios/loop.md)
for automatic polling, host-managed events, frame timing, cancellation,
skipped presentation and equivalent images with explicit ownership. Run the
[rectangle checks](scenarios/rectangles.md) after changes to the drawing
API, shaders, clipping, blending or window capture. Run the
[batching checks](scenarios/batching.md) after changes to rectangle
grouping, capacity limits or frame statistics. Run the
[2D drawing scope checks](scenarios/scope.md) after changes to shape,
sprite or text diagnostics. Verify the overlay, clipping, cancellation
recovery and native draws.

Run the [2D transform checks](scenarios/transforms.md) after changes to
point mapping, composition order, or inversion. These checks run in the
terminal without opening a window.

Run the matching console checks after changes to the CPU calls. None of
them shows a window.

| Change | Scenario |
| --- | --- |
| Vectors, scalars | [Vectors](scenarios/vectors.md) |
| Matrices, quaternions | [Matrices](scenarios/matrices.md) |
| Camera conversions, picking rays, camera movement | [Camera math](scenarios/camera-math.md) |
| Default 3D camera, clip planes and orthographic views in the window | [Camera views](scenarios/camera-views.md) |
| Depth, lines, blending, clipping and render textures in 3D views | [3D views](scenarios/views-3d.md) |
| Cubes, spheres, cylinders and other 3D shapes in the window | [3D shapes](scenarios/shapes-3d.md) |
| Meshes, materials, changes to a mesh and who frees what | [Meshes and materials](scenarios/meshes-3d.md) |
| Models from files, boxes and billboards in the window | [Models](scenarios/models-3d.md) |
| Playing and blending animations in the window | [Animations](scenarios/animation.md) |
| Shaders in materials, light, copies with a shader | [Shaders on meshes](scenarios/mesh-shaders.md) |
| Cubemaps, skies and `samplerCube` | [Cubemaps](scenarios/cubemaps.md) |
| Pictures for both eyes of a headset | [Both eyes](scenarios/stereo.md) |
| `swap_screen_buffer` and `CUSTOM_FRAME_CONTROL` | [Pictures in a frame](scenarios/frame-control.md) |
| Rectangles, collision tests | [Collisions](scenarios/collisions.md) |
| Rays, boxes and spheres in 3D | [3D collisions](scenarios/collisions-3d.md) |
| Generated meshes, tangents, rays at a mesh, in a window | [Generated meshes](scenarios/mesh-generators.md) |
| Curves | [Splines](scenarios/splines.md) |
| Colors | [Colors](scenarios/colors.md) |
| CPU images, pixel formats | [Pixels](scenarios/pixels.md) |
| Loading, decoding and exporting images | [Image files](scenarios/image-files.md) |
| KTX, PKM, PVR, ASTC and PEP files, unpacking blocks | [Texture files](scenarios/texture-files.md) |
| Compressed textures on the graphics card | [Block textures](scenarios/block-textures.md) |
| Screenshots and reading the window | [Reading the window](scenarios/reading-window.md) |
| Generating and editing images | [Image editing](scenarios/image-editing.md) |
| Painting into images | [Image painting](scenarios/image-painting.md) |
| Reading glTF and GLB models | [glTF](scenarios/gltf.md) |
| Reading bones and animations of glTF and GLB models | [Bones of glTF](scenarios/gltf-bones.md) |
| Reading IQM models and animations | [IQM](scenarios/iqm.md) |
| Reading OBJ models and MTL materials | [OBJ](scenarios/obj.md) |
| Reading VOX models | [VOX](scenarios/vox.md) |
| Reading M3D models and animations | [M3D](scenarios/m3d.md) |
| VOX and M3D models beside those of raylib | [Models in raylib](scenarios/models-raylib.md) |
| Saving meshes as OBJ and as Jai code | [Mesh files](scenarios/mesh-files.md) |
| UTF-8, changing and splitting texts | [Characters and strings](scenarios/strings.md) |
| File contents | [Files](scenarios/files.md) |
| Paths and directories | [Paths](scenarios/paths.md), [directories](scenarios/directories.md) |
| Font files, pictures as fonts, chosen characters, glyphs, SDF, filters | [Fonts](scenarios/fonts.md) |
| Single characters, space between lines, text in images | [Characters and text in images](scenarios/image-text.md) |
| Damaged font and sound files | [Font and sound files](scenarios/font-sound-files.md) |
| Loading, changing and exporting waves, samples of a sound | [Waves](scenarios/waves.md) |
| MP3 and OGG files | [Tones](scenarios/tones.md) |
| Pause, pitch, pan, audio streams, callbacks and processors | [Sounds and streams](scenarios/audio-streams.md) |
| Music from files, also XM and MOD | [Music](scenarios/music.md) |
| Compression, Base64, checksums, buffers | [Codecs](scenarios/codecs.md) |
| Own shaders in the form for Direct3D 12 | [Shader translator](scenarios/shader-translator.md) |
| Random values, trace messages, waiting | [Random](scenarios/random.md), [trace](scenarios/trace.md), [wait](scenarios/wait.md) |

Run the [2D camera checks](scenarios/camera.md) on Windows after changes
to camera conversion, pointer coordinates, viewport sizing, or the camera
example. Compare marker positions and colors before and after resizing.

Run the [texture checks](scenarios/textures.md) on Windows after changing
RGBA uploads, BMP decoding, texture release, or GPU transfers.
Check the bytes read back from the GPU and inspect the frames after upload,
resize, and restart. Use the [image format scenario](scenarios/image-formats.md)
to verify PNG and JPEG decoding, sprite pixels, cleanup, and a relocated package.

Run the [sprite checks](scenarios/sprites.md) on Windows after changing
atlas sampling, sprite transforms, tint, blending, texture lifetime,
draw diagnostics or batching. Compare the captures and native draw
counts for ordered single draws and batched draws.

Run the [shape checks](scenarios/shapes.md) on Windows after changing
lines, circles, the solid shaders, or batching with sprites. Check the
grid at both camera scales and compare the overlapping colors and draw
counts with the unbatched reference.

Run the [effect checks](scenarios/effects.md) on Windows after changing
effect scopes, parameters, batching or shader selection. Compare the
middle draw and overlapping sprites with both the standard tint and
a custom HLSL function. Verify that ordinary drawing still works after
an effect shader fails to load.

Run the [own shader checks](scenarios/own-shaders.md) on Windows after changing
the shader calls, the compiler, their values and textures, or how shapes and 3D
shapes are drawn with a shader. Run the [mesh shader checks](scenarios/mesh-shaders.md)
as well, and after changes to materials, mesh arrays or the bones of a model.
Run the [shader translator checks](scenarios/shader-translator.md) after changing how
GLSL is compiled or translated. They need no window. To build the two shader DLLs again or
to change their version, follow [their build](scenarios/shader-compiler.md).

Run the [drawing mode checks](scenarios/drawing-modes.md) on Windows after
changing the clip, blend modes, clears, kept render textures or the texture for
shapes.

Run the [whole number checks](scenarios/whole-numbers.md) on Windows after
changing a public call that takes a position, size, count, index or limit.

Run the [render target checks](scenarios/targets.md) on Windows after
changing offscreen drawing, texture sampling, viewport or effect
restoration, or resource lifetime. Check the target bytes and window
pixels before and after resizing and releasing queued targets.

Run the [text measurement checks](scenarios/measure.md) on Windows
after changing font loading, UTF-8 handling, text metrics, or font
lifetime. Compare widths, baselines, and fallback counts in the terminal
before drawing any text.

Run the [text drawing checks](scenarios/text.md) on Windows after changes
to glyph caching, layout, clipping, tint, or font lifetime. Compare the
measured bounds and the rendered glyphs at two scales. Check uploads and
release on both renderers. Run the [default font scenario](scenarios/default-font.md)
for measurement before startup, rendered fallback glyphs and restart.
Run the [TrueType checks](scenarios/truetype.md) for a font file at two
pixel sizes, measured text, rendered glyphs and invalid font inputs.

Run the focused scenarios for the change and inspect affected frames on
each backend. For possible renderer impact, use the [revision comparison](scenarios/benchmark.md#compare-revisions)
with `--renderer-change` to select a smoke run or skip timing. Reserve full
measurements for the [documented reasons](../brain/Benchmark%20verification.md).
For R2b, use the [M12 comparison policy](../brain/Plans/Release-2b.md#m12-comparison-policy).
R4 ends [without a long timing comparison](../brain/Plans/Release-3-4.md#what-waits). Keep
acceptance open for invalid evidence, blocking uncertainty or regressions.
Retain diagnostic uncertainty and original replay verdicts.

Run the [solid mesh checks](scenarios/solid-mesh.md) after changes to mesh
texture omission, draw ordering or renderer-owned resource lifetime.
Compare images with explicit white, then check invalid draws, culling,
upload counts, failure and restart.

Run the [3D comparison](scenarios/geometry.md) after changes to either
renderer’s 3D path. Compare the same client images and native draws on
the affected renderers. Follow the release checklist to select
[benchmark](scenarios/benchmark.md) evidence.

Run the [3D camera checks](scenarios/camera3.md) on Windows after changes
to projection, triangle drawing, depth, or the 3D example. Compare both
draw orders, clipped edges, face visibility, and the 2D overlay before
and after a resize.

Run the [indexed mesh checks](scenarios/mesh.md) and the
[mesh and material checks](scenarios/meshes-3d.md) on Windows after changes
to mesh creation, transforms, sampling, 3D depth, or resource lifetime.
Compare the textured cubes and their replacement. Trace the shared
vertex and index buffer through its last use.

Run the [model checks](scenarios/models-3d.md) on Windows after changes
to `load_model`, `draw_model`, billboards, model ownership, or the models
example. Compare the pictures of all three kinds of files, and load and
unload them twenty times in the same process.

Run the [instance checks](scenarios/instances.md) on Windows after
changes to bulk mesh drawing, command order or instance storage.
Compare overlapping meshes and overlays. Check that invalid inputs
queue no partial draw. Repeat the [shader checks](scenarios/shaders.md)
when the vertex layout or shaders change.

Run the [directional lighting checks](scenarios/lighting.md) after changes
to the shader for one sun, to normals or to the values that a mesh shader gets.
For R2, use the Vulkan checks in the [release checklist](scenarios/release-2.md).
Inspect the shaded pixels.

Run the [mesh filtering checks](scenarios/filtering.md) after changes to
mesh samplers, mip generation, shader packages or sampled target behavior.
Inspect texel centers, selected levels, sampler isolation and native
uploads and draws on each affected renderer. Check nearest drawing from
a package without the smooth shaders.

Run the [frustum checks](scenarios/frustum.md) on Windows after changes
to mesh bounds, projection, or culling. Compare the same camera path
with culling off and on. Check objects that touch or cross each plane.

Run the [comparison with raylib 6.2](scenarios/speed.md) for R8. Compare pictures
before measuring frame times, audio, file loads, startup and memory.

Run the [graphics benchmark](scenarios/benchmark.md) on Windows after
changes to mesh submission, visibility or the benchmark itself. Compare
individual draws and both instanced paths against the six reference
images. Verify native draw counts, instance counts and capacity splits
before measuring CPU submission and frame times. Check
[distinct mesh handles](scenarios/benchmark.md#compare-scenes-with-distinct-meshes)
for matching images, exact native mesh IDs and safe retirement of a queued mesh.

After changes to mesh creation, mesh storage or the first frames that draw a
mesh, run the [checks of the storage plan](../brain/Plans/Mesh-storage.md#checks)
on Windows. Measure loading against the unchanged revision before the storage
change. Both renderers stage static meshes by default. One build per renderer
covers the default and forced staging checks. To diagnose a difference, add
`host_mesh_storage` after the compiler's `-` separator to keep the meshes in
writable memory. Use `force_mesh_staging` only to override that option in a
build that sets it. The larger [startup comparison](scenarios/startup.md)
remains unqualified and is unnecessary for these checks.

Run the [focused comparisons](scenarios/focused.md) on Windows after changes to
lighting, texture filters or the external examples. The same guide covers the
experiment that compares host and device memory for meshes, which is not qualified
and not needed for [mesh storage](../brain/Plans/Mesh-storage.md#checks).

Run the [audio checks](scenarios/audio.md) on Windows after changing
output startup, WAV loading, clip ownership, or SDL shutdown. Check the
decoded samples and compare the two frames drawn without audio output.
Verify that the default device opens again in the same process.

Run the [playback checks](scenarios/playback.md) on Windows after changes
to mixing, volume, voice lifetime, or audio shutdown. Compare the captured
tones and silence, and check that input changes the drawing during playback.
Run the [sound and stream checks](scenarios/audio-streams.md) as well. They compare the mix
sample by sample, also with raylib, and attack callbacks and shutdown under load. The
[music checks](scenarios/music.md) do the same for files that are decoded while they play.

## Check the standalone consumer

Run the [first-use guide](scenarios/first-use.md) after changes to the external
pointer or indexed scene. Check sprite recovery, host input and the measured overlay.

Run the [external 3D project scenario](scenarios/external-3d.md) for the
scene with lighting, sampling, timed animation and draw recovery.

Run the [Windows x64 consumer scenario](scenarios/consumer.md) after changes to
the public module, `examples/consumer.jai`, or its build instructions. It checks
the import from a separate program, a clean build in a path with spaces, and
the diagnostic when the module is missing.

## Check the window lifecycle

Run the [window scenario](scenarios/window.md) on Windows after changes to window
creation, event handling, size queries, or shutdown. It requires a connected
desktop and checks recovery from failed startup in the same process.

Run the [window modes scenario](scenarios/window-modes.md) after changes to
fullscreen, borderless, maximized, minimized or hidden windows, window flags,
positions, sizes, opacity, icons or monitors. It checks every connected monitor.
Run the [window flags scenario](scenarios/window-flags.md) after changes to vertical
sync, smooth edges, transparent windows or the flags that the renderer needs.

Run the [event waiting scenario](scenarios/event-waiting.md) after changes to
`read_events`, the frame clock or event waiting.

## Check keyboard and pointer input

Run the [input scenario](scenarios/input.md) on Windows after changes to
event handling, input queries, or pointer coordinates. It checks key and
button transitions, focus loss, and clicks before and after resizing.

Run the [console input checks](scenarios/dummy-input.md) for the key queue,
typed text, the wheel, the cursor, dropped files and the clipboard. Run the
[gamepad checks](scenarios/gamepads.md) and the [touch and gesture
checks](scenarios/gestures.md) after changes to those devices. Run the
[recording checks](scenarios/recording.md) after any change to input events. They use
SDL's `dummy` driver and leave the desktop, the real clipboard and real
controllers alone. Only the last recording check opens windows on the desktop. Each scenario lists the steps that still need a person
and real hardware.

## Check the task board

Use Python 3.12 or newer and the [GitHub sign-in](../tools/workflow.md#connect-and-read)
to check the live issues. For the full workspace scenario, install PyYAML to
read the contributor forms. Create an isolated environment from the project root.

```sh
python -m venv verification/.venv
```

For the commands below, use `verification\.venv\Scripts\python.exe` on Windows
or `verification/.venv/bin/python` on macOS and Linux in place of `python` when
using this environment. Install the dependency only into the isolated environment.

```sh
python -m pip install -r verification/requirements.txt
python verification/check_tasks.py
python -m unittest discover -s verification -p "test_*.py"
```

Run the checker after changing task records. Run the regression suite when changing
the checker, task format or Git workflow. After a change to a guide, run
`python -m unittest verification/test_workspace.py`. It works offline and names each link to a
missing file, heading or note. It reads links like `[text](file.md#heading "title")`,
`[text][name]` with `[name]: file.md` and `[[note#heading]]`, but no links in HTML.
The workflow tests need Git with `merge-tree --write-tree`. They use temporary checkouts
and local file remotes.
The checker reads live [GitHub tasks](https://github.com/markinspencer/mrknlib/issues?q=is%3Aissue%20label%3Atask) through
the [workflow sign-in](../tools/workflow.md#connect-and-read). It never writes
to GitHub. Exit code 1 indicates invalid issue records and 2 indicates unavailable
input. If GitHub is unavailable, restore access before dispatching work.

Use GitHub issue numbers for identification and blocking relationships.
Use a descriptive title, one release milestone for release work and the
[task labels](../tools/workflow.md#issue-labels). Each open task needs one
status label. Closing as completed removes the status label and requires named `- [x]` items under
`## Acceptance checks` and actual results under `## Progress and verification`.
Keep evidence summaries outside fenced code. The checker flags inconsistent IDs,
statuses, prerequisites, human questions and completion records. It cannot judge
the truth of a result or approve a change.
Independent review is a separate step. If Python or its dependency is unavailable,
report the missing check and continue any independent work.

## Optional workspace checks

The issue checks can also run on macOS and Linux. These commands only
verify the workspace. Release 1 requires Windows for library testing.

On Ubuntu, if Python reports that `ensurepip` is missing, install the matching
`venv` package (for example, `sudo apt install python3-venv` for the default
Python) and rerun the first command.

```sh
python3 -m venv verification/.venv
verification/.venv/bin/python -m pip install -r verification/requirements.txt
verification/.venv/bin/python verification/check_tasks.py
verification/.venv/bin/python -m unittest discover -s verification
```

## Add a product scenario

When a feature becomes runnable, add a focused Markdown file under `scenarios/` and
link it here. Record exact setup and launch commands, the readiness signal, representative
input, a failure case, user actions, observable results, evidence and safe cleanup.
Keep small reproducible inputs with the scenario or in `fixtures/`. Prefer a verified
project command over a sequence copied into every task.

Keep private outputs in the `runs` directory returned by dispatch or under
`verification/runs/issue-<number>/` for manual checks. Give each worker its own
directory. Record the command, observed result and evidence in the GitHub issue.
