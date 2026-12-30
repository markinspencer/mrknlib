# Public values, callbacks and formats

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#supporting-contracts) · [Type declarations](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h) · [Math helpers](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) · [Format configuration](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/config.h)

These values sit alongside the function list. Count a type once even when the headers share it.
The [states](../Parity.md#coverage-rules) are those of the function tables. Each group must cover every named member
or alias before a review can verify it. Split a group when its members need different evidence.

## Data and callbacks

Compare behavior visible to a caller. For example, a resource handle can replace public fields only if a caller can still obtain the required information and perform the same operations. Opaque native details can stay private.

| Reference | mrknlib | State | Release | Note |
| --- | --- | --- | --- | --- |
| `Color` | `Color` | Both | R2 | `r`, `g`, `b`, `a`. A missing alpha is 255. |
| `Vector2`, `Vector3`, `Vector4`, `Quaternion` | The same names | Jai | R3 | The types of Jai's `Math`. |
| `Matrix`, `float3`, `float16` | `Matrix` | Jai | R3 | `Matrix4` of Jai's `Math`. Empty, it is all zeros. The [vector guide](../../../modules/mrknlib/vectors.md#raymath-to-jai) gives the packed floats. |
| `Camera2D` | `Camera2D` | Both | R3 | The same fields. `zoom` starts at 1. |
| `Camera3D`, `Camera` | `Camera3D`, `Camera` | Both | R6 | The same fields. `up` starts at (0, 1, 0) and `fovy` at 45. |
| `FilePathList`, `AutomationEvent`, `AutomationEventList` | `[] string`, `AutomationEvent`, `AutomationEventList` | Both | R3 | The events are a Jai array with [names for their fields](../../../modules/mrknlib/recording.md#events). |
| `TraceLogCallback`, `LoadFileDataCallback`, `SaveFileDataCallback`, `LoadFileTextCallback`, `SaveFileTextCallback` | The same names | Both | R3 | The file callbacks also get a pointer of yours. [Which calls use them](../../../modules/mrknlib/files.md#callbacks) |
| `Rectangle`, `NPatchInfo` | The same names | Both | R4 | The same fields. |
| `Image` | `Image` | Both | R4 | `data` is a `[] u8`. An image also remembers its allocator. |
| `Texture`, `Texture2D`, `RenderTexture`, `RenderTexture2D` | `Texture2D`, `RenderTexture2D` | Both | R4 | The two short names do not exist. `RenderTexture2D.depth` holds the depth of a 3D view. |
| `TextureCubemap` | `TextureCubemap` | Both | R6 | The [cubemap checks](../../../verification/scenarios/cubemaps.md) sample each side along the expected axis. |
| `Font` | `Font` | Both | R5 | `id` comes on top. `glyphs.count` takes the place of `glyphCount`. |
| `GlyphInfo` | `GlyphInfo` | Both | R5 | The same fields. |
| `Mesh`, `Model` | The same names | Both | R6 | Slices take the place of pointers and counts. `id` says [who releases them](../../../modules/mrknlib/3d.md). |
| `Transform` | `Transform` | Both | R6 | Position, rotation and scale of a bone. |
| `Shader`, `MaterialMap`, `Material` | The same names | Both | R6 | `locs` and `maps` are slices. |
| `ModelAnimPose`, `BoneInfo`, `ModelSkeleton`, `ModelAnimation` | The same names | Both | R6 | Slices take the place of pointers and counts. |
| `Ray` | `Ray` | Both | R6 | `position` and `direction`. |
| `RayCollision`, `BoundingBox` | The same names | Both | R6 | The same fields. |
| `Sound` | `Sound` | Both | R7 | `stream` and `frame_count`. |
| `Wave` | `Wave` | Both | R7 | The same fields. `data` is a `[] u8`. A wave also remembers its allocator. |
| `AudioStream` | `AudioStream` | Both | R7 | An `id` instead of pointers. Rate, bits and channels as in raylib. |
| `AudioCallback` | `AudioCallback` | Both | R7 | Has `user_data` as a third parameter. [Under load](../../../verification/scenarios/audio-streams.md#threads-under-load) the old callback never runs after a change. |
| `Music` | `Music` | Both | R7 | The [music check](../../../verification/scenarios/music.md) covers seek position, buffer size and final silence. `ctxType` and `ctxData` stay inside the library. |
| `rAudioBuffer`, `rAudioProcessor` | | Both | R7 | Opaque in C. Here they stay inside the library, behind `stream.id`. |
| `VrDeviceInfo`, `VrStereoConfig` | The same names | Both | R8 | The same fields. |

## Options and flags

Each link identifies the complete member list in the pinned header. An enum that is not marked `Later` has raylib's
name and all of its members without their prefix, so `KEY_SPACE` is `.SPACE`. Check the result in the call that uses the
option. An accepted value that does nothing cannot close a supported option.

| Reference | Members | State | Release | Note |
| --- | ---: | --- | --- | --- |
| [`ConfigFlags`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L555) | 16 | Both | R3 | `.INTERLACED_HINT` does nothing, as in raylib on Windows. The [window guide](../../../modules/mrknlib/windows.md#window-flags) lists each flag. |
| [`TraceLogLevel`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L576) | 8 | Both | R3 | The [trace check](../../../verification/scenarios/trace.md) covers each threshold and the callback. |
| [`KeyboardKey`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L589) | 110 | Both | R3 | `.MENU` is an Android key and never comes on Windows. The other keys arrive in the [check](../../../verification/scenarios/dummy-input.md#keyboard). |
| [`MouseButton`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L712) | 7 | Both | R3 | `.FORWARD` and `.BACK` never come on Windows, as in raylib. |
| [`MouseCursor`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L723) | 11 | Both | R3 | The driver without a desktop has only two of them. No check shows the others yet. |
| [`GamepadButton`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L738) | 18 | Both | R3 | A real controller waits for #102. |
| [`GamepadAxis`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L760) | 6 | Both | R3 | A real controller waits for #102. |
| [`MaterialMapIndex`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L770) | 11 | Both | R6 | Only `ALBEDO` changes the picture without a shader of your own. |
| [`ShaderLocationIndex`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L790) | 30 | Both | R6 | The places in `Shader.locs`. |
| [`ShaderUniformDataType`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L827) | 13 | Both | R4 | |
| [`ShaderAttributeDataType`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L844) | 4 | Both | R4 | No call takes it, as in raylib. |
| [`PixelFormat`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L853) | 24 | Both | R4 | The [pixel check](../../../verification/scenarios/pixels.md) covers bytes for each uncompressed format and block sizes for each compressed one. |
| [`TextureFilter`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L883) | 6 | Both | R4 | A mesh follows the filter of its texture. The driver mixes the anisotropic filters on meshes and in own shaders, so there both renderers can differ. |
| [`TextureWrap`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L893) | 4 | Both | R4 | A mesh follows the wrap mode of its texture. |
| [`CubemapLayout`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L901) | 5 | Both | R6 | The [cubemap checks](../../../verification/scenarios/cubemaps.md) compare the order and the direction of the sides for each layout. |
| [`FontType`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L910) | 3 | Both | R5 | `FontType` has all three. The [font checks](../../../verification/scenarios/fonts.md) compare them. |
| [`BlendMode`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L917) | 8 | Both | R4 | |
| [`Gesture`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L930) | 11 | Both | R3 | A real touch screen waits for #102. |
| [`CameraMode`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L945) | 5 | Both | R3 | |
| [`CameraProjection`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L954) | 2 | Both | R6 | |
| [`NPatchLayout`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L960) | 3 | Both | R4 | |

Names that share a value need one behavior check. Cover `MOUSE_LEFT_BUTTON`, `MOUSE_RIGHT_BUTTON` and `MOUSE_MIDDLE_BUTTON` through the matching mouse buttons. Cover `MATERIAL_MAP_DIFFUSE` and `MATERIAL_MAP_SPECULAR` through albedo and metalness. Apply the same alias rule to `SHADER_LOC_MAP_DIFFUSE` and `SHADER_LOC_MAP_SPECULAR`.

## Math constants and conversions

The [vector guide](../../../modules/mrknlib/vectors.md#raymath-to-jai) gives the Jai form of each constant and conversion. `PI` comes from
`Math`, `EPSILON` is the default tolerance of `nearly_equal`, and `DEG2RAD` and `RAD2DEG` keep their names.
`Vector3ToFloat` and `MatrixToFloat` are the packed floats. Header guards, compiler annotations, version strings and C
allocation macros add no calls.

The 19 [raymath constants](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h#L2820-L3147)
are literals in Jai, for example `Vector2.{1, 0}`. `QuaternionUnitX` is `Quaternion.{}`, the rotation that changes nothing.
`QuaternionZeros` is `Quaternion.{w = 0}`. `MatrixUnit` is `matrix_identity()`.

| Constant | Type | Components in declaration order | State | Release |
| --- | --- | --- | --- | --- |
| `Vector2Zeros` | `Vector2` | 0, 0 | Jai | R3 |
| `Vector2Ones` | `Vector2` | 1, 1 | Jai | R3 |
| `Vector2UnitX` | `Vector2` | 1, 0 | Jai | R3 |
| `Vector2UnitY` | `Vector2` | 0, 1 | Jai | R3 |
| `Vector3Zeros` | `Vector3` | 0, 0, 0 | Jai | R3 |
| `Vector3Ones` | `Vector3` | 1, 1, 1 | Jai | R3 |
| `Vector3UnitX` | `Vector3` | 1, 0, 0 | Jai | R3 |
| `Vector3UnitY` | `Vector3` | 0, 1, 0 | Jai | R3 |
| `Vector3UnitZ` | `Vector3` | 0, 0, 1 | Jai | R3 |
| `Vector4Zeros` | `Vector4` | 0, 0, 0, 0 | Jai | R3 |
| `Vector4Ones` | `Vector4` | 1, 1, 1, 1 | Jai | R3 |
| `Vector4UnitX` | `Vector4` | 1, 0, 0, 0 | Jai | R3 |
| `Vector4UnitY` | `Vector4` | 0, 1, 0, 0 | Jai | R3 |
| `Vector4UnitZ` | `Vector4` | 0, 0, 1, 0 | Jai | R3 |
| `Vector4UnitW` | `Vector4` | 0, 0, 0, 1 | Jai | R3 |
| `QuaternionZeros` | `Quaternion` | 0, 0, 0, 0 | Jai | R3 |
| `QuaternionOnes` | `Quaternion` | 1, 1, 1, 1 | Jai | R3 |
| `QuaternionUnitX` | `Quaternion` | 0, 0, 0, 1 | Jai | R3 |
| `MatrixUnit` | `Matrix` | 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 | Both | R3 |

## Named colors

The public module has these names as `Color` constants. The last byte is alpha.
The review of R2 compared all four bytes with the pinned header and looked at
all swatches on both renderers, so the colors are verified. [#93 review](https://github.com/markinspencer/mrknlib/issues/93) · [#75](https://github.com/markinspencer/mrknlib/issues/75) · [Checks](../../../verification/scenarios/default-font.md)

| Color | RGBA bytes | State | Release |
| --- | --- | --- | --- |
| `LIGHTGRAY` | 200, 200, 200, 255 | Both | R2 |
| `GRAY` | 130, 130, 130, 255 | Both | R2 |
| `DARKGRAY` | 80, 80, 80, 255 | Both | R2 |
| `YELLOW` | 253, 249, 0, 255 | Both | R2 |
| `GOLD` | 255, 203, 0, 255 | Both | R2 |
| `ORANGE` | 255, 161, 0, 255 | Both | R2 |
| `PINK` | 255, 109, 194, 255 | Both | R2 |
| `RED` | 230, 41, 55, 255 | Both | R2 |
| `MAROON` | 190, 33, 55, 255 | Both | R2 |
| `GREEN` | 0, 228, 48, 255 | Both | R2 |
| `LIME` | 0, 158, 47, 255 | Both | R2 |
| `DARKGREEN` | 0, 117, 44, 255 | Both | R2 |
| `SKYBLUE` | 102, 191, 255, 255 | Both | R2 |
| `BLUE` | 0, 121, 241, 255 | Both | R2 |
| `DARKBLUE` | 0, 82, 172, 255 | Both | R2 |
| `PURPLE` | 200, 122, 255, 255 | Both | R2 |
| `VIOLET` | 135, 60, 190, 255 | Both | R2 |
| `DARKPURPLE` | 112, 31, 126, 255 | Both | R2 |
| `BEIGE` | 211, 176, 131, 255 | Both | R2 |
| `BROWN` | 127, 106, 79, 255 | Both | R2 |
| `DARKBROWN` | 76, 63, 47, 255 | Both | R2 |
| `WHITE` | 255, 255, 255, 255 | Both | R2 |
| `BLACK` | 0, 0, 0, 255 | Both | R2 |
| `BLANK` | 0, 0, 0, 0 | Both | R2 |
| `MAGENTA` | 255, 0, 255, 255 | Both | R2 |
| `RAYWHITE` | 245, 245, 245, 255 | Both | R2 |

## Files and codecs

Every `SUPPORT_FILEFORMAT_*` switch is listed, including opt-in formats. The default column describes the pinned raylib build settings. No row promises that the reference can export every format it reads. Check each supported direction, memory input, encoded variants and animation where applicable. A switch alone is insufficient evidence.

- For images, use an asymmetric pattern with known alpha and orientation. Compare exact lossless pixels. Set tolerances for lossy formats first.
- For fonts, compare a measured label, its baseline and fallback glyph. R5 covers the remaining font operations.
- For models, use known faces, winding, material assignments and animated poses. Include linked and embedded resources where supported.
- For audio, check decoded channel order, pitch, duration and end-of-stream behavior. State any codec delay and tolerances before comparison.
- For each family, include a damaged file and successful recovery. Record fixture provenance and the exact reference build flags. Keep unsupported or untested cases visible.

| Format switch | Default | State | Release | Note |
| --- | --- | --- | --- |
| `PNG` | On | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover every color type, bit depth, transparency and interlacing, and export. |
| `BMP` | On | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover 1 to 32 bits, padding, both row orders and export. Run lengths are refused, as in raylib. |
| `TGA` | Off | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover gray, color and palettes, origins, run lengths and export. |
| `JPG` | Off | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover baseline and progressive gray and color, and export, with bounded loss. A file can have 100 scans. |
| `GIF` | On | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover frame count, order, disposal, transparency and delays. Cleared and restored frames differ from raylib. A GIF and each of its frames hold at most 16777216 pixels, all frames of an animation at most 1 GiB. |
| `QOI` | On | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover exact RGB and RGBA pixels and export. |
| `PEP` | Off | Both | R8 | [Texture file checks](../../../verification/scenarios/texture-files.md) cover files of `pep.h` with every channel order and depth, export byte for byte and damaged data. More than 256 colors are refused. |
| `PSD` | Off | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover the merged RGB picture with alpha at 8 and 16 bits. |
| `DDS` | On | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover DXT1, DXT3 and DXT5 blocks, 16, 24 and 32-bit color, and mip levels. [Textures](../../../verification/scenarios/block-textures.md) keep the blocks. |
| `HDR` | Off | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover flat and run-length rows with values up to 3200. |
| `PIC` | Off | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover raw and run-length channel packets. |
| `PNM` | Off | Both | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover gray and RGB as text and bytes. |
| `KTX` | Off | Both | R8 | [Texture file checks](../../../verification/scenarios/texture-files.md) cover all 24 pixel formats with mip levels, export, damaged files and the files that raylib writes. KTX 2 is refused. The first row is the top one, as in raylib. |
| `ASTC` | Off | Both | R8 | [Texture file checks](../../../verification/scenarios/texture-files.md) cover blocks of 4 by 4 and 8 by 8 pixels and sizes that do not fill the last block. Other blocks are refused. |
| `PKM` | Off | Both | R8 | [Texture file checks](../../../verification/scenarios/texture-files.md) cover ETC1, ETC2 RGB and ETC2 RGBA. The size is the one of the picture, not the padded one. |
| `PVR` | Off | Both | R8 | [Texture file checks](../../../verification/scenarios/texture-files.md) cover 10 block formats and 7 uncompressed ones with mip levels. |
| `TTF` | On | Both | R5 | [TrueType file checks](../../../verification/scenarios/truetype.md) cover a fixed Unicode face at two sizes with grayscale masks, metrics and failure recovery. The [font checks](../../../verification/scenarios/fonts.md) cover chosen characters and SDF glyphs. Collections of fonts remain open. |
| `FNT` | On | Both | R5 | The text form with up to 8 pictures. [Checks](../../../verification/scenarios/fonts.md) |
| `BDF` | Off | Both | R5 | A part of BDF. [What a file may contain](../../../modules/mrknlib/fonts.md#bdf-text) |
| `OBJ` | On | Both | R6 | [OBJ checks](../../../verification/scenarios/obj.md) cover parts, faces of any size, normals and damaged files. |
| `MTL` | On | Both | R6 | [OBJ checks](../../../verification/scenarios/obj.md) cover colors, pictures beside the model and missing files. |
| `IQM` | On | Both | R6 | [IQM checks](../../../verification/scenarios/iqm.md) cover meshes, bones and animations. |
| `GLTF` | On | Both | R6 | [glTF checks](../../../verification/scenarios/gltf.md) cover text and binary files with materials, bones and animations. Morph targets do not move. |
| `VOX` | On | Both | R8 | [VOX checks](../../../verification/scenarios/vox.md) cover places, colors, the usual palette, large models and damaged files. |
| `M3D` | On | Both | R8 | [M3D checks](../../../verification/scenarios/m3d.md) cover meshes, materials, voxels, bones, animations and damaged files. The text form gives an error, as in raylib. |
| `WAV` | On | Both | R7 | [WAV checks](../../../verification/scenarios/audio.md#check-the-decoded-samples) cover PCM, float, A-law, mu-law and ADPCM. RIFX, RF64, W64 and AIFF give an error. |
| `OGG` | On | Both | R7 | [Tone checks](../../../verification/scenarios/tones.md) cover Vorbis samples, cut and damaged pages, and exact seeks. Opus gives an error. |
| `MP3` | On | Both | R7 | [Tone checks](../../../verification/scenarios/tones.md) cover samples, encoder delay, tags, cut files and exact seeks. |
| `QOA` | On | Both | R7 | Read and written. [Wave checks](../../../verification/scenarios/waves.md) cover block ends and exact seeks. |
| `FLAC` | Off | Both | R7 | [Wave checks](../../../verification/scenarios/waves.md) cover exact samples, checksums and seeks. |
| `XM` | On | Both | R7 | [Song checks](../../../verification/scenarios/music.md#xm-and-mod-songs-without-raylib) cover effects, envelopes, loops, the way through the song and damaged files. Seeking is an error. |
| `MOD` | On | Both | R7 | [Song checks](../../../verification/scenarios/music.md#xm-and-mod-songs-without-raylib) cover up to 32 channels, effects, jumps between patterns and damaged files. Seeking is an error. |
