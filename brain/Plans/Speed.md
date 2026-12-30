# Speed beside raylib 6.2

The review of [R8](Release-5-8.md#speed-beside-raylib) ran the same scenes with mrknlib and with raylib 6.2, after a check that all three programs
draw the same picture.

With 1 ms of game work in each frame:

- **Many 3D objects and 800 short texts are faster than in raylib.** 1,500 separate cubes take 1.3 instead of 4.3 ms.
- **20,000 sprites that show a whole picture** take the same time.
- **Small 2D scenes are 0.06 to 0.16 ms slower.** 20,000 sprites from a sheet and 8,000 sprites with changing textures are 0.2 to 0.4 ms slower. Without game work the changing
  textures are 0.6 to 0.8 ms faster than in raylib. At 60 frames per second a frame has 16.7 ms.

## Conditions

Windows 11, i7-9700K, RTX 2060, 1280 by 720, no vertical sync, optimized builds without checks. raylib is built from its source with its usual settings and draws with OpenGL 3.3.
Only the rows for JPEG and FLAC use a second build of raylib with these two formats switched on.
Measured on 2026-12-30 with commit `53cab6cc` in five rounds. For the time per frame each scene ran in a program run of its own. For the graphics card all scenes ran one after the
other in one program. The tables show the median of the rounds in milliseconds.

- **Faster** and **slower** need two things: the five results of both libraries do not overlap, and the medians differ by more than 10%, or 5% for a frame with game work.
  Everything else is **equal**. Memory and size only need results that do not overlap.
- **A second try** replaced each row where the rounds of one program were more than 25% apart. If they still were, there is **no winner**.
- **The place of the code counts.** The compiler arranges each program in another way, and that alone moves many results of mrknlib by 5 to 10%. For 30,000 rectangles it is more,
  so they have no winner. In 20 builds that differ only in unused code, drawing them took 1.19 to 1.89 ms. raylib took 1.92 to 2.00 ms.
- Another graphics card, driver or processor can give another order.

The [guide of the comparison](../../verification/scenarios/speed.md) tells how to repeat it.

## Time per frame

A game also works between two frames, so the first table adds 1 ms of work to each frame. The second one only draws.

### With 1 ms of game work

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| Empty window | 1.09 | 1.11 | 1.02 | slower |
| 500 sprites | 1.12 | 1.15 | 1.05 | slower |
| 20,000 sprites | 2.27 | 2.26 | 2.31 | equal |
| 20,000 sprites from a sheet, with a camera | 2.71 | 2.65 | 2.42 | slower |
| 500 sprites, 16 textures in turn | 1.17 | 1.22 | 1.06 | slower |
| 8,000 sprites, 16 textures in turn | 2.40 | 2.59 | 2.21 | slower |
| 500 rectangles | 1.11 | 1.14 | 1.05 | slower |
| 30,000 rectangles | 2.34 | 2.36 | 2.89 | no winner |
| 12 short texts | 1.11 | 1.15 | 1.06 | slower |
| 800 short texts | 2.30 | 2.36 | 3.30 | faster |
| 500 sprites in a render texture | 1.12 | 1.15 | 1.05 | slower |
| 20,000 sprites in a render texture | 2.29 | 2.25 | 2.31 | equal |
| 100 cubes, one call each | 1.10 | 1.14 | 1.33 | faster |
| 1,500 cubes, one call each | 1.25 | 1.37 | 4.30 | faster |
| 100 cubes in one call | 1.09 | 1.13 | 1.12 | equal |
| 64,000 cubes in one call | 1.76 | 1.82 | 2.90 | faster |
| 100 cubes with a light shader | 1.14 | 1.21 | 1.32 | faster |
| 1,500 cubes with a light shader | 1.69 | 1.70 | 4.06 | faster |
| 1 animated figure | 1.11 | 1.14 | 1.12 | equal |
| 96 animated figures | 1.95 | 2.07 | 2.35 | faster |

### Drawing alone

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| Empty window | 0.13 | 0.17 | 0.11 | slower |
| 500 sprites | 0.12 | 0.15 | 0.13 | no winner |
| 20,000 sprites | 1.26 | 1.27 | 1.35 | equal |
| 20,000 sprites from a sheet, with a camera | 1.70 | 1.65 | 1.44 | slower |
| 500 sprites, 16 textures in turn | 0.17 | 0.23 | 0.25 | faster on Vulkan, equal on Direct3D 12 |
| 8,000 sprites, 16 textures in turn | 1.41 | 1.59 | 2.21 | faster |
| 500 rectangles | 0.13 | 0.19 | 0.13 | no winner |
| 30,000 rectangles | 1.32 | 1.36 | 1.91 | no winner |
| 12 short texts | 0.13 | 0.14 | 0.14 | no winner |
| 800 short texts | 1.29 | 1.34 | 2.31 | faster |
| 500 sprites in a render texture | 0.17 | 0.18 | 0.17 | equal |
| 20,000 sprites in a render texture | 1.28 | 1.25 | 1.32 | equal |
| 100 cubes, one call each | 0.14 | 0.20 | 0.35 | faster |
| 1,500 cubes, one call each | 0.25 | 0.34 | 3.39 | faster |
| 100 cubes in one call | 0.13 | 0.19 | 0.12 | slower |
| 64,000 cubes in one call | 0.82 | 0.89 | 1.91 | faster |
| 100 cubes with a light shader | 0.13 | 0.17 | 0.36 | faster |
| 1,500 cubes with a light shader | 0.69 | 0.70 | 3.14 | faster |
| 1 animated figure | 0.13 | 0.14 | 0.14 | equal |
| 96 animated figures | 1.01 | 1.17 | 1.30 | faster |

## Graphics card

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| Empty window | 0.003 | 0.010 | 0.002 | slower |
| 500 sprites | 0.019 | 0.020 | 0.006 | slower |
| 20,000 sprites | 0.353 | 0.350 | 0.375 | equal |
| 20,000 sprites from a sheet, with a camera | 0.440 | 0.412 | 0.614 | faster |
| 500 sprites, 16 textures in turn | 0.016 | 0.022 | 0.030 | faster |
| 8,000 sprites, 16 textures in turn | 0.190 | 0.172 | 0.549 | faster |
| 500 rectangles | 0.015 | 0.019 | 0.004 | slower |
| 30,000 rectangles | 0.515 | 0.517 | 0.447 | slower |
| 12 short texts | 0.010 | 0.016 | 0.004 | slower |
| 800 short texts | 0.304 | 0.308 | 0.231 | slower |
| 500 sprites in a render texture | 0.038 | 0.043 | 0.034 | slower |
| 20,000 sprites in a render texture | 0.376 | 0.376 | 0.404 | equal |
| 100 cubes, one call each | 0.009 | 0.019 | 0.020 | faster on Vulkan, equal on Direct3D 12 |
| 1,500 cubes, one call each | 0.021 | 0.025 | 0.274 | faster |
| 100 cubes in one call | 0.007 | 0.019 | 0.002 | slower |
| 64,000 cubes in one call | 0.433 | 0.391 | 0.582 | faster |
| 100 cubes with a light shader | 0.010 | 0.020 | 0.015 | faster on Vulkan, slower on Direct3D 12 |
| 1,500 cubes with a light shader | 0.222 | 0.044 | 0.184 | slower on Vulkan, faster on Direct3D 12 |
| 1 animated figure | 0.009 | 0.019 | 0.002 | slower |
| 96 animated figures | 0.050 | 0.055 | 0.031 | slower |

## Files and sound

### Load a file

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| PNG picture | 0.54 | 0.54 | 0.50 | equal |
| JPEG picture | 1.97 | 1.98 | 2.37 | faster |
| WAV sound | 0.07 | 0.07 | 0.16 | faster |
| OGG sound | 1.91 | 2.00 | 2.00 | equal |
| OBJ model | 0.59 | 0.58 | 0.68 | faster |
| glTF model | 0.14 | 0.14 | 0.12 | slower |
| TrueType font | 0.88 | 0.86 | 0.39 | slower |

### Mix 512 frames, which last 11.6 ms

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| 64 sounds, rate of the output | 0.03 | 0.03 | 0.24 | faster |
| 400 sounds, rate of the output | 0.21 | 0.21 | 1.49 | faster |
| 64 sounds, half the rate | 0.36 | 0.36 | 0.24 | slower |
| 400 sounds, half the rate | 2.28 | 2.29 | 1.49 | slower |
| 64 sounds, pitch 1.5 | 0.79 | 0.79 | 0.58 | slower |
| 400 sounds, pitch 1.5 | 5.04 | 5.03 | 3.60 | slower |

### Read ten seconds of music

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| WAV | 0.15 | 0.15 | 0.74 | faster |
| OGG | 7.18 | 7.64 | 8.44 | faster |
| MP3 | 5.52 | 6.80 | 5.81 | equal on Vulkan, slower on Direct3D 12 |
| FLAC | 4.90 | 4.87 | 4.02 | slower |
| QOA | 3.00 | 3.00 | 4.35 | faster |
| XM | 5.90 | 5.87 | 16.80 | faster |
| MOD | 3.53 | 2.68 | 8.92 | faster |

## Start, memory and size

| | Vulkan | Direct3D 12 | raylib | mrknlib is |
| --- | ---: | ---: | ---: | --- |
| Time to the first picture, ms | 497.4 | 316.3 | 478.5 | equal on Vulkan, faster on Direct3D 12 |
| Memory, MiB | 62.3 | 77.7 | 64.7 | equal on Vulkan, larger on Direct3D 12 |
| Size of the game folder, MiB | 9.0 | 10.5 | 0.9 | larger |

A game folder holds the compiled shaders and the libraries that translate shaders at run time. raylib leaves both to the graphics driver.

## Why some results are slower

| Result | Reason | Worth a change |
| --- | --- | --- |
| Small scenes with game work | Handing over and showing the frame takes about 0.1 ms of the game's thread. raylib needs 0.02 ms, because NVIDIA's OpenGL driver does the rest on a second thread. | Not by [frame overlap](https://github.com/markinspencer/mrknlib/issues/79). It would save at most the wait of 0.002 ms. A thread of its own for drawing was not tried. |
| Empty window and 100 cubes in one call, drawing alone | On Direct3D 12, showing the frame and finishing the loop take 0.13 ms, about as long as a whole frame in raylib. Vulkan spends about 0.03 ms waiting for the graphics card. | No. With 1 ms of game work, the wait falls to about 0.002 ms and the 100 cubes take about as long as in raylib. |
| Many changes of texture with game work | The OpenGL driver does part of the work on a second thread. For 8,000 sprites mrknlib prepares all draws on the game's thread, about 1.4 ms. raylib needs 0.65 ms there. | No. Frame overlap could only save the wait, about 0.002 ms on Vulkan and less on Direct3D 12. |
| Sprites from a sheet | Looking up and checking the sheet for every sprite cost about 0.2 ms. The test assumed a ready sheet of 64 by 64 pixels. Skipping the check for tiles outside the sheet and the calculation of tile edges saved 0.13 to 0.15 ms. raylib reads the size from the texture and skips both steps. | Yes, [#149](https://github.com/markinspencer/mrknlib/issues/149). Looking up an unchanged sheet once could save about 0.2 ms per frame for 20,000 sprites. Keep checking each tile and excluding its neighbors. |
| Rectangles and letters on the graphics card | mrknlib sends six corners for each, raylib four. With four, 800 short texts take 0.24 ms, close to raylib. | Yes, with other work on 2D drawing, [#147](https://github.com/markinspencer/mrknlib/issues/147) |
| 1,500 lit cubes on Vulkan on the graphics card | Each cube reads its values from an address of its own. In a test with 1,500 draws at 100 repeated places, 200 instead of 1,500 addresses took 0.06 instead of 0.22 ms. | Low, [#148](https://github.com/markinspencer/mrknlib/issues/148). Drawing alone takes 0.69 ms for the whole frame, against 3.14 ms in raylib. |
| 96 animated figures on the graphics card | The card reads the moving meshes from system memory. With just those meshes in graphics memory, Vulkan took 0.0145 instead of 0.050 ms. On Direct3D 12, drawing from a copy in graphics memory took 0.024 instead of 0.055 ms. Both Direct3D 12 runs made the copy before timing the draw. | No. With 1 ms of game work, the median frame took 0.29 ms longer on Vulkan and 0.06 ms longer on Direct3D 12. |
| Small scenes on the graphics card | On Vulkan, putting the data for 500 sprites in graphics memory saved 0.008 ms. On Direct3D 12, preparing and clearing the window took about 0.009 ms for 100 cubes in one call. The remaining gaps of about 0.004 and 0.008 ms are unexplained. | No. With this data in graphics memory, Vulkan frames with many sprites, rectangles or letters took 0.17 to 0.60 ms longer. |
| Load a TrueType font | Up to size 64 mrknlib draws letters four times as large and shrinks them. That is most of the difference, about 0.4 ms. | No, it happens once per font. |
| Sounds at another rate | raylib converts a sound once while it loads, mrknlib while it plays. | A game can [convert it first](../../modules/mrknlib/waves.md#change-a-wave) and then needs 0.21 ms for 400 sounds. |
| Sounds at another pitch | mrknlib uses a [longer filter](../../modules/mrknlib/audio-streams.md#differences-from-raylib), which keeps more of the high tones and weakens false ones. | No |
| glTF | Not fully explained. Copying the numbers of the corners directly took 0.126 instead of 0.140 ms in a Vulkan test. | No. It saves 0.014 ms once per model. |
| FLAC | The decoder reads new bits more often than needed. That is about two thirds of the difference, 0.006 ms per tenth of a second of music. | No |
| MP3 with Direct3D 12 | The place of the code. With unused calls added, the same decoder took 5.5 instead of 6.8 ms. | No |

Some experiments changed several steps together. The two sheet results are rounded median savings from separate tests with 1 ms of game work.
Both tests saved time in all twelve pairs of builds on each renderer. The tests with 96 figures used five alternating rounds. [#144](https://github.com/markinspencer/mrknlib/issues/144) has the reviews.

## What the comparison changed

**2D drawing got faster.** Sprites and rectangles that are not turned skip the general calculation, also under a camera. In twelve pairs of builds, sprites that show a whole picture
took 10 to 13% less time, rectangles 7 to 12% and sprites from a sheet 3 to 5%. For the sheet with a camera in the tables above it was 1 to 3% in twenty pairs. By the rule for this
test no scene got slower, and the pictures are the same.
