# Release 5, 7 and 8 · Text, audio and the rest

Everything that is left of raylib 6.2 on Windows.
[Interface for text](API-Text.md) · [Interface for audio](API-Audio.md) · [Feature tracker](Parity.md) · [Roadmap](Roadmap.md)

**The maintainer authorized all three releases on 2026-12-29**, one after the other, without a stop between them. The review of R8 also compares the speed with raylib.
The maintainer approved all three tags on 2026-12-30. **All three releases were complete by 2026-12-30.** [Speed beside raylib](Speed.md) has the results of the comparison.

## Goal

A program for raylib 6.2 on Windows finds a call for each function it uses. When the plan began, 108 of 765 functions had none. Most of them belonged to text and audio.
Since #141 each function has a counterpart. #142 and #143 covered the remaining file formats and compressed textures, and #145 reviewed the whole library.

## Not part of this

| What | Why |
| --- | --- |
| Tests with physical controllers and touch screens, [#102](https://github.com/markinspencer/mrknlib/issues/102) | They need the devices. |
| Frame overlap, [#79](https://github.com/markinspencer/mrknlib/issues/79) | It needs a proven stall and its own authorization. The comparison with raylib measures the waits, which can show one. |
| R9, other platforms | Not part of the Windows goal |

## Rules for all three

- **2D and 3D calls stay as they are.** R5 adds to text and R7 to sound. Existing text and sound calls keep their results, except where a guide already names a missing part.
- **raylib decides.** Names, order of parameters and results are raylib's. A difference stands in the guide with its reason.
- **Both renderers from the start.** Nothing goes to `main` before Vulkan and Direct3D 12 have shown the same picture.
- **raylib is the reference for checks.** Its source is compiled on the test PC and gives the expected glyph places, samples and pictures. No raylib code goes into the library,
  unless a file is a translation. Then the license of the original lies beside it.
- **Decoders are written in Jai** or come from a module that official Jai has too, such as `freetype` and `stb_vorbis`. A program that uses no such file needs none of it.
- **Damaged files** give an error, take a bounded amount of memory and leave nothing behind.
- **Nothing gets slower.** Text keeps the speed of [#131](https://github.com/markinspencer/mrknlib/issues/131). A program without sound does not grow.

## Tickets

| Release | Phase | Ticket | Package | Content |
| --- | --- | --- | --- | --- |
| R5 | M17 | [#133](https://github.com/markinspencer/mrknlib/issues/133) | 5.1 | Fonts from every source, glyphs and texture |
| R5 | M17 | [#134](https://github.com/markinspencer/mrknlib/issues/134) | 5.2 | Characters and strings |
| R5 | M17 | [#135](https://github.com/markinspencer/mrknlib/issues/135) | 5.3 | Single characters and text in images |
| R5 | M17 | [#136](https://github.com/markinspencer/mrknlib/issues/136) | 5.4 | Review of R5 |
| R7 | M18 | [#137](https://github.com/markinspencer/mrknlib/issues/137) | 7.1 | Waves and decoders |
| R7 | M18 | [#138](https://github.com/markinspencer/mrknlib/issues/138) | 7.2 | Control of sounds, streams and processors |
| R7 | M18 | [#139](https://github.com/markinspencer/mrknlib/issues/139) | 7.3 | Music |
| R7 | M18 | [#146](https://github.com/markinspencer/mrknlib/issues/146) | 7.5 | Faster mixing at other sample rates and pitches |
| R7 | M18 | [#140](https://github.com/markinspencer/mrknlib/issues/140) | 7.4 | Review of R7 |
| R8 | M19 | [#141](https://github.com/markinspencer/mrknlib/issues/141) | 8.1 | Stereo rendering and `swap_screen_buffer` |
| R8 | M19 | [#142](https://github.com/markinspencer/mrknlib/issues/142) | 8.2 | Remaining image files, compressed textures |
| R8 | M19 | [#143](https://github.com/markinspencer/mrknlib/issues/143) | 8.3 | VOX and M3D |
| R8 | M19 | [#144](https://github.com/markinspencer/mrknlib/issues/144) | 8.4 | Speed beside raylib |
| R8 | M19 | [#145](https://github.com/markinspencer/mrknlib/issues/145) | 8.5 | Review of the whole library |

Each package has one writer, its own files and a fresh reviewer who runs a model of another vendor. A package goes to `main` after its review, the full run of
all programs and tests on both renderers and a look at the pictures.

## Packages

| Package | After | Content | What proves it |
| --- | --- | --- | --- |
| 5.1 | | Fonts from files, memory and pictures, a choice of characters, glyphs and texture in `Font`, SDF, atlas, export | Glyph places, sizes and rectangles beside raylib's for the same file. A label with another filter. A font of the program's own. An SDF text with raylib's shader. A font that survives closing the window. |
| 5.2 | | UTF-8, lines, strings, case and numbers | A program runs each call and raylib's function with the same thousands of texts, also broken ones, and compares the results. |
| 5.3 | 5.1 | Single characters, line spacing, text in images | The same text in the window and in an image covers the same pixels. Rotated text beside raylib's picture. |
| 5.4 | 5.1 to 5.3 | Independent review of R5 | [Release checks](#release-checks) |
| 7.1 | | Waves: load, copy, crop, convert, export. Decoders for WAV, OGG, MP3, QOA and FLAC | Samples beside those of raylib's decoders, for files of several encoders, rates and channels. Damaged files. |
| 7.2 | | Mixer: pause, pitch, pan, streams, callbacks, processors, `update_sound` | A captured mix with known tones, sample by sample where the rate stays the same. No click at a pause, a buffer edge or the end. |
| 7.3 | 7.1, 7.2 | Music in all formats with XM and MOD, seek, loop, time | A two second file with a tone in each second. Known positions after seek, pause and a loop. XM and MOD beside raylib's samples. |
| 7.5 | 7.3 | Mix mono and stereo sounds faster at other rates and pitches | [Block times beside raylib](../../verification/scenarios/audio-streams.md#speed) for 64 and 400 sounds, with rounding checks and a comparison against the exact filter. |
| 7.4 | 7.1 to 7.3, 7.5 | Independent review of R7 | [Release checks](#release-checks) |
| 8.1 | | Stereo rendering with `load_vr_stereo_config`. `swap_screen_buffer` with a counterpart of raylib's switch `SUPPORT_CUSTOM_FRAME_CONTROL`, where `end_drawing` neither shows the frame nor waits nor reads events | Both eyes have known places for a known point, on both renderers. raylib's examples for stereo and for custom frame control draw the same picture. |
| 8.2 | | KTX, ASTC, PKM, PVR and PEP files, saving KTX and PEP, textures that stay compressed, also from DDS files | Pixels beside raylib's and the encoder's source picture. Edge blocks and mip levels. A clear error where the graphics card lacks a format. |
| 8.3 | | VOX and M3D models | Vertices, colors, bones and poses beside raylib's |
| 8.4 | R5, R7, 8.1 to 8.3 for the final numbers | [Speed beside raylib](#speed-beside-raylib) | The same scenes, repeated runs, and a cause for each large difference |
| 8.5 | all | Independent review of the library | [Release checks](#release-checks) |

Only one package at a time edits a renderer. Decoders and strings touch no renderer and can run beside any other package.

## Speed beside raylib

The [results](Speed.md) are there since 2026-12-30.

raylib 6.2 is built from its source in release mode with its usual settings. The same PC, window size, vertical sync setting and content are used for both libraries.

- **Scenes:** many textured sprites, with one and with many textures. Shapes. Text. One mesh drawn many times with single calls and with instances. A lit model with a shader.
  An animated model. A render texture. An empty frame. Without a window: mixing many sounds, and reading music, pictures and models.
- **Numbers:** for each frame the processor time without the wait for the screen, the time of the graphics card from its own clock, and the time between two frames without vertical sync,
  each as median and as the value that 95 of 100 frames stay below. Also the start of the program, its size and its memory.
- **Both renderers** run without debug layer and validation. raylib uses OpenGL 3.3.
- **Repeats** alternate between the programs, after a warm-up. The table shows the median and the spread. A difference inside the spread counts as equal. The compilers optimize both
  sides for speed. The pictures of both libraries are compared first, so that both do the same work.
- **A result that is clearly slower than raylib** gets its cause. A small and safe correction goes into R8. Anything larger becomes a ticket with a recommendation for the
  maintainer.

## Release checks

For R5 and R7 a fresh agent checks one exact commit: every row of the release, small programs written from the guides alone, ownership, failure cases and pictures or samples
on both renderers. The review of R8 repeats this for the whole inventory:

- All 765 functions, the types, the options and the file formats on one commit. Each row names its call or the reason why Jai needs none.
- raylib's own examples, translated line by line, from every area.
- A game package that starts on a clean folder on both renderers.
- The speed comparison and its explanations.
- Every guide against the source.

**Limits.** All drawing checks ran on one PC with an RTX 2060 and a screen at 100% scale. Higher scales were only simulated.

Each review ends with the [reflection of the phase](../../tools/workflow.md#reflect-at-the-end-of-a-phase).

## Versions

R5 is `v0.7.0`, R7 is `v0.8.0` and R8 is `v1.0.0`. R5 could not be `v0.5.0`, because `v0.6.0` existed already. The maintainer approved the three tags on 2026-12-30.
