# Windows verification

On Windows x64 on 2026-12-23, an 89-character temporary root caused a
disposable nested bare Git push to fail while creating its temporary object
directory, before the assertion. A 31-character standard temporary root
passed the focused case and all 138 tests. Use ordinary short TEMP and TMP
paths for nested Git fixtures. Scope graphics temporary paths to the graphics
processes that need them.

Recheck with `python -B -m unittest discover -s verification -p test_retention.py -k populated_bare_repository`.
Inspect the Git error if setup fails before the assertion.

For stable SDL pointer captures, align the owned client with the stationary
physical cursor and direct input only to the owned window. Compare the event
log with the injected coordinates and settled frames with the physical cursor
relative to the client. In the same Windows session, a second press logged
(454, 222) while the settled pointer returned to (320, 180). Repeat the press
and inspect both the event log and settled capture when checking input.

On 2026-12-23, separate lighting snippets redeclared `error` when combined.
Rehearse public examples together in one real caller from a clean export.
The composed solid and trilinear lighting caller matched 76,800 pixels with
two draws. Recheck the [lighting program](../modules/mrknlib/lighting.md#a-shader-for-one-sun)
and [standalone scene](../verification/scenarios/lighting.md#run-the-standalone-scene).
Retain the pixel and native work evidence. Keep the separate consumer output
outside the scenario's `verification/runs` tree.

Run [renderer information](../verification/scenarios/renderer-info.md),
`verification/renderer_info.py` and `verification/fixtures/timing/stage.ps1`
early on both APIs. Follow [timing checks](../verification/scenarios/timing.md).

A private probe with only a `#scope_file` marker failed on Vulkan after
unrelated additions. A probe matching the original complete argument list
also failed. Require missing or duplicate anchors to fail, then check real
diagnostics and recovery with unchanged pixel checks.

Before sending SDL input, confirm the owned window is foreground. When
`draw_frame` polls internally, do not add a manual poll. Double polling lost
a key edge on both APIs. Retry missed focus and preserve the evidence of the
miss.

A Vulkan run without validation messages proves nothing until the loader log
shows the layer. The library does not load it. Set `VK_ADD_LAYER_PATH` to the
SDK `Bin` folder, `VK_INSTANCE_LAYERS` to `VK_LAYER_KHRONOS_validation` and
`VK_LOADER_DEBUG` to `layer`. Then look for `Insert instance layer` with that
name in stderr. On 2026-12-26, `vulkaninfoSDK.exe --summary` exited 0 even when
the requested layer was missing. Without `VK_ADD_LAYER_PATH`, stderr reported
that the layer was not found. With the SDK path and layer request set, the
loader logged its insertion. Recheck both cases with `VK_LOADER_DEBUG=layer`.

## Draw the same scene with raylib and with the last release

All calculated checks of R4 passed before its final review on 2026-12-27. The reviewer then drew the
same scenes with raylib 6.2 and found wrong rows in a repeated texture. A comparison with
the pictures of `v0.2.1` found text that had moved. Before a drawing call counts as finished,
compare one ordinary scene and one with extreme numbers with raylib's own picture, and
the old examples with the last release. Use raylib's commit from the [inventory guide](Plans/Parity/Audit.md).

## Move sharp pictures by fractions of a pixel

On 2026-12-29 text passed its checks at whole pixels, but four reviews in a row found letters that lost a
row of pixels. They used places such as 0.50195, an origin with a fraction, a camera and a text that are both turned, and
size 25 at a zoom of 1.2. Each round added the places it knew to the checks and missed another combination. When you change
how sharp pictures or letters are placed, first draw them at many fractions, angles, zooms and origins together and compare
each with the picture at the whole pixel. The fifth review passed with the [text checks](../verification/scenarios/image-text.md) that hold these cases.

## Test the tools after a merge

On 2026-12-27, after two branches came together, 41 of the 302 verification tests failed in the
comparison tools, although every program still ran. The tools keep their own lists of shader files, native commands
and accepted drivers. Run `python -B -m unittest discover -s verification -p "test_*.py"`
on each joined commit, not only on the branch that changes the tools.

## Plant mistakes to test a check

On 2026-12-29 a reviewer planted 15 mistakes in the code that keeps equal bindings between two mesh draws. The fixtures found
seven. The picture `neighbors` in the [mesh shader check](../verification/scenarios/mesh-shaders.md) now finds the other
eight. When the renderer skips work because two things are equal, ignore each compared value once in a copy and see that a check fails.

## Compare validation messages with the base

On 2026-12-29 the Vulkan layer 1.4.370.0 reported `SYNC-HAZARD-READ-AFTER-PRESENT` after a random program changed the size of its window. With seeds 2
and 4 it gave ten messages each, both on `main` and on the candidate, and all pictures were equal. The message names a vertex
buffer as written by `vkQueuePresentKHR`, which only touches the pictures of the window. It is probably false, but this is not proven.
Count such messages on both revisions before blaming a change.

## Set SDL hints before each opening of the sound

When no other part of SDL is active, `close_audio_device` calls `SDL_Quit`, which clears the hints set with `SDL_SetHint`.
On 2026-12-29 a review found that `audio_threads` set the hint for the silent output once and then closed and opened the sound 1000 times, although its scenario
promised silence. A separate program with three openings reported the drivers `dummy`, `wasapi`, `wasapi`. Set the hint before each opening and check which driver
SDL chose with `SDL_GetCurrentAudioDriver()`.

## Run every documented check before a release

On 2026-12-30 the 312 Python tests passed, but a run of the documented checks found eleven that no longer worked as written on both renderers. Some did not even build. A
fixture had begun to load a shader, a copied list of files had missed a new one, and the trace check for filtering had not run since the font picture changed its format.
None of them hid a fault of the library, but nobody could have known. When you change a fixture, a file it imports or the format of a texture, search `verification/scenarios`
for its name and run the printed steps. Before a release, run the steps of all scenarios on both renderers.
