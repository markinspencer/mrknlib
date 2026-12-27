# Public values, callbacks and formats

[Parity tracker](../Parity.md) · [Jai reuse audit](Jai.md#supporting-contracts) · [Type declarations](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h) · [Math helpers](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h) · [Format configuration](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/config.h)

These requirements sit alongside the function list. Count a type once even when the headers share it. Each group must cover every named member or alias before verification. Split a group when its members need different evidence. The target marks the release responsible for the full result.

## Data and callbacks

Compare behavior visible to a caller. For example, a resource handle can replace public fields only if a caller can still obtain the required information and perform the same operations. Opaque native details can stay private.

| Reference | Coverage | Target | Public behavior to check |
| --- | --- | --- | --- |
| `Color` | Mapped | R2 | `Color` carries red, green, blue and alpha bytes. Check explicit transparency and the opaque default. |
| `Vector2`, `Vector3` | Mapped | R3 | `Vec2` and `Vec3` carry floating-point coordinates. Test axis order through transforms. |
| `Vector4`, `Quaternion`, `Matrix`, `float3`, `float16` | Mapped | R3 | `Vec4`, `Quaternion` and `Matrix` hold the values. `(cast(*[3] float32) *v).*` and `(cast(*[16] float32) *matrix).*` give the packed floats. The [matrix guide](../../../modules/mrknlib/matrices.md) lists the operations. |
| `Camera2D` | Mapped | R3 | `Camera2` has center, zoom, rotation in radians and an offset from the middle of the viewport. The [camera guide](../../../modules/mrknlib/cameras.md) converts raylib's fields. |
| `Camera3D`, `Camera` | Partial | R6 | `Camera3` covers perspective views. Verify orthographic views and angle conversion. |
| `FilePathList`, `AutomationEvent`, `AutomationEventList` | Mapped | R3 | `scan_directory` returns the paths as `[] string` until `release_paths`. `dropped_files` lends them until the next poll. `Input_Event` is one recorded event and `[] Input_Event` a list of them. |
| `TraceLogCallback`, `LoadFileDataCallback`, `SaveFileDataCallback`, `LoadFileTextCallback`, `SaveFileTextCallback` | Partial | R3 | `Trace_Callback` receives `trace_log` messages. `Read_File_Callback`, `Write_File_Callback`, `Read_Text_Callback` and `Write_Text_Callback` round-trip binary and text content and report declined access. Library diagnostics do not reach the trace callback and asset loaders still read the disk. |
| `Rectangle`, `NPatchInfo` | Partial | R4 | `Rectangle` holds fractional bounds for the collision tests. `draw_rectangle` still takes four scalars and `Sprite_Source` covers integer regions. Drawing from a `Rectangle`, flipping and patch borders remain. |
| `Image` | Mapped | R4 | `Image` owns its pixels, format and mip levels. The [image check](../../../verification/scenarios/pixels.md) covers copies, levels and release. |
| `Texture`, `Texture2D`, `RenderTexture`, `RenderTexture2D` | Partial | R4 | `Texture` supports uploads and 2D targets. Check formats, dimensions, mip counts, attachments and invalidation. |
| `TextureCubemap` | Missing | R6 | Sample each labeled face along the expected axis. |
| `Font`, `GlyphInfo` | Partial | R5 | `Font` and `Text_Metrics` cover the built-in font, BDF and size-selected TrueType layout. Metrics report layout width and baseline, and TrueType drawing uses glyph bearings. Public per-glyph images, advances, bearings and atlas regions remain to be exposed. |
| `Mesh`, `Model`, `Transform` | Partial | R6 | `Mesh`, `Model` and `Transform3` cover static geometry. Check multiple surfaces, transforms and dynamic updates. |
| `Shader`, `MaterialMap`, `Material` | Missing | R6 | Bind independent shaders, maps and parameters. Detect accidental reuse on the next draw. Basic effects arrive in R4. |
| `ModelAnimPose`, `BoneInfo`, `ModelSkeleton`, `ModelAnimation` | Missing | R6 | Verify hierarchy order, bind pose and animated transforms at fixed times. |
| `Ray`, `RayCollision`, `BoundingBox` | Partial | R6 | `Ray` holds a start and a direction from `screen_to_ray`. Hits and bounding boxes remain. Check distance, contact point and surface normal for hits, misses and inside origins. |
| `Sound` | Partial | R7 | `Sound` and playback voices separate clip lifetime from mixing. Verify aliases and controls. |
| `Wave`, `AudioStream`, `Music`, `AudioCallback` | Missing | R7 | Check decoded samples, seek position, buffer size, callback lifetime and final silence. |
| `rAudioBuffer`, `rAudioProcessor` | Missing | R7 | These are opaque in C. Verify equivalent buffer and processor lifetimes through public stream operations. |
| `VrDeviceInfo`, `VrStereoConfig` | Missing | R8 | Confirm two eye transforms, viewports and distortion parameters with known device inputs. |

## Options and flags

Each link identifies the complete member list in the pinned header. Include combined flags, edge values and an invalid choice where defined. Check the result in the consuming operation. An accepted value that does nothing cannot close a supported option.

| Reference | Members | Coverage | Target | Check |
| --- | ---: | --- | --- | --- |
| [`ConfigFlags`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L555) | 16 | Partial | R3 | Window creation fixes some options. Exercise each requested state and combination. |
| [`TraceLogLevel`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L576) | 8 | Mapped | R3 | `Trace_Level` has all eight members. The [trace check](../../../verification/scenarios/trace.md) covers each threshold and the callback. |
| [`KeyboardKey`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L589) | 110 | Partial | R3 | `Key` names 109 members, with `.NONE` for `KEY_NULL`. Gap: the Android key `KEY_MENU` has no Windows source. |
| [`MouseButton`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L712) | 7 | Partial | R3 | `Mouse_Button` names five members. Gap: `MOUSE_BUTTON_FORWARD` and `MOUSE_BUTTON_BACK` have no Windows source in SDL or in raylib. |
| [`MouseCursor`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L723) | 11 | Partial | R3 | `Cursor_Shape` has ten shapes. `.DEFAULT` covers `MOUSE_CURSOR_ARROW`. Gap: creation of the other nine not observed. |
| [`GamepadButton`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L738) | 18 | Partial | R3 | `Gamepad_Button` names all 18 members by position, with `.NONE` for `GAMEPAD_BUTTON_UNKNOWN`. Gap: a real controller not observed. |
| [`GamepadAxis`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L760) | 6 | Partial | R3 | `Gamepad_Axis` names all six members. Triggers go from 0 to 1. Gap: a real controller not observed. |
| [`MaterialMapIndex`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L770) | 11 | Missing | R6 | Give each material slot a different test image. |
| [`ShaderLocationIndex`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L790) | 30 | Missing | R6 | Check positions, maps, skinning and instance inputs. |
| [`ShaderUniformDataType`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L827) | 13 | Missing | R4 | Read back colors encoding each parameter type. |
| [`ShaderAttributeDataType`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L844) | 4 | Missing | R4 | Detect swapped components and widths. |
| [`PixelFormat`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L853) | 24 | Mapped | R4 | `Pixel_Format` has all 24 members with the same values. The [pixel check](../../../verification/scenarios/pixels.md) covers bytes for each uncompressed format and block sizes for each compressed one. |
| [`TextureFilter`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L883) | 6 | Partial | R4 | Distinguish nearest, linear, mip and anisotropic modes on receding geometry. |
| [`TextureWrap`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L893) | 4 | Partial | R4 | Check negative UVs and both sides of every border. |
| [`CubemapLayout`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L901) | 5 | Missing | R6 | Verify face order and orientation for each source layout. |
| [`FontType`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L910) | 3 | Partial | R5 | Compare ordinary, bitmap and signed-distance glyph coverage. |
| [`BlendMode`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L917) | 8 | Partial | R4 | Read back alpha, additive and custom blends over a known background. |
| [`Gesture`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L930) | 11 | Mapped | R3 | `Gesture` has the same 11 members and values as flags. |
| [`CameraMode`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L945) | 5 | Mapped | R3 | `Camera_Mode` has the same five values. Apply the same inputs to each control mode. |
| [`CameraProjection`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L954) | 2 | Partial | R6 | Check equal sizes at different depths under orthographic projection. |
| [`NPatchLayout`](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L960) | 3 | Missing | R4 | Stretch the center without resizing fixed borders. |

Names that share a value need one behavior check. Cover `MOUSE_LEFT_BUTTON`, `MOUSE_RIGHT_BUTTON` and `MOUSE_MIDDLE_BUTTON` through the matching mouse buttons. Cover `MATERIAL_MAP_DIFFUSE` and `MATERIAL_MAP_SPECULAR` through albedo and metalness. Apply the same alias rule to `SHADER_LOC_MAP_DIFFUSE` and `SHADER_LOC_MAP_SPECULAR`.

## Math constants and conversions

R3 checks `PI`, `EPSILON`, `DEG2RAD`, `RAD2DEG`, `Vector3ToFloat` and `MatrixToFloat` with [math](Math.md). The last two are conveniences for the packed vector and matrix results. Header guards, compiler annotations, version strings and C allocation macros do not add callable operations.

Compare the 19 [raymath constants](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raymath.h#L2820-L3147) component by component. Use `Vec2` and `Vec3` literals for the first nine. Check that `QuaternionUnitX` leaves a rotated point unchanged. Its fourth component is one. Apply `MatrixUnit` to an asymmetric point and check that all coordinates survive.

The [vector guide](../../../modules/mrknlib/vectors.md#raymath-to-jai) gives the Jai form of each constant and conversion. `PI` comes from `Math`, `EPSILON` is the default tolerance of `nearly_equal`, and `DEG2RAD` and `RAD2DEG` are plain expressions. `QuaternionUnitX` is `Quaternion.{}`, `QuaternionZeros` is `Quaternion.{w = 0}` and `MatrixUnit` is `Matrix.{}`.

| Constant | Type | Components in declaration order | Coverage | Target |
| --- | --- | --- | --- | --- |
| `Vector2Zeros` | `Vector2` | 0, 0 | Mapped | R3 |
| `Vector2Ones` | `Vector2` | 1, 1 | Mapped | R3 |
| `Vector2UnitX` | `Vector2` | 1, 0 | Mapped | R3 |
| `Vector2UnitY` | `Vector2` | 0, 1 | Mapped | R3 |
| `Vector3Zeros` | `Vector3` | 0, 0, 0 | Mapped | R3 |
| `Vector3Ones` | `Vector3` | 1, 1, 1 | Mapped | R3 |
| `Vector3UnitX` | `Vector3` | 1, 0, 0 | Mapped | R3 |
| `Vector3UnitY` | `Vector3` | 0, 1, 0 | Mapped | R3 |
| `Vector3UnitZ` | `Vector3` | 0, 0, 1 | Mapped | R3 |
| `Vector4Zeros` | `Vector4` | 0, 0, 0, 0 | Mapped | R3 |
| `Vector4Ones` | `Vector4` | 1, 1, 1, 1 | Mapped | R3 |
| `Vector4UnitX` | `Vector4` | 1, 0, 0, 0 | Mapped | R3 |
| `Vector4UnitY` | `Vector4` | 0, 1, 0, 0 | Mapped | R3 |
| `Vector4UnitZ` | `Vector4` | 0, 0, 1, 0 | Mapped | R3 |
| `Vector4UnitW` | `Vector4` | 0, 0, 0, 1 | Mapped | R3 |
| `QuaternionZeros` | `Quaternion` | 0, 0, 0, 0 | Mapped | R3 |
| `QuaternionOnes` | `Quaternion` | 1, 1, 1, 1 | Mapped | R3 |
| `QuaternionUnitX` | `Quaternion` | 0, 0, 0, 1 | Mapped | R3 |
| `MatrixUnit` | `Matrix` | 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 | Mapped | R3 |

## Named colors

The public module exposes these exact spellings as `Color` constants.
The last byte is alpha. Compare all four bytes with the pinned header
and inspect all swatches on both renderers. [#93 review](https://github.com/markinspencer/mrknlib/issues/93) · [#75](https://github.com/markinspencer/mrknlib/issues/75) · [Checks](../../../verification/scenarios/default-font.md)

| Color | RGBA bytes | Coverage | Target |
| --- | --- | --- | --- |
| `LIGHTGRAY` | 200, 200, 200, 255 | Verified | R2 |
| `GRAY` | 130, 130, 130, 255 | Verified | R2 |
| `DARKGRAY` | 80, 80, 80, 255 | Verified | R2 |
| `YELLOW` | 253, 249, 0, 255 | Verified | R2 |
| `GOLD` | 255, 203, 0, 255 | Verified | R2 |
| `ORANGE` | 255, 161, 0, 255 | Verified | R2 |
| `PINK` | 255, 109, 194, 255 | Verified | R2 |
| `RED` | 230, 41, 55, 255 | Verified | R2 |
| `MAROON` | 190, 33, 55, 255 | Verified | R2 |
| `GREEN` | 0, 228, 48, 255 | Verified | R2 |
| `LIME` | 0, 158, 47, 255 | Verified | R2 |
| `DARKGREEN` | 0, 117, 44, 255 | Verified | R2 |
| `SKYBLUE` | 102, 191, 255, 255 | Verified | R2 |
| `BLUE` | 0, 121, 241, 255 | Verified | R2 |
| `DARKBLUE` | 0, 82, 172, 255 | Verified | R2 |
| `PURPLE` | 200, 122, 255, 255 | Verified | R2 |
| `VIOLET` | 135, 60, 190, 255 | Verified | R2 |
| `DARKPURPLE` | 112, 31, 126, 255 | Verified | R2 |
| `BEIGE` | 211, 176, 131, 255 | Verified | R2 |
| `BROWN` | 127, 106, 79, 255 | Verified | R2 |
| `DARKBROWN` | 76, 63, 47, 255 | Verified | R2 |
| `WHITE` | 255, 255, 255, 255 | Verified | R2 |
| `BLACK` | 0, 0, 0, 255 | Verified | R2 |
| `BLANK` | 0, 0, 0, 0 | Verified | R2 |
| `MAGENTA` | 255, 0, 255, 255 | Verified | R2 |
| `RAYWHITE` | 245, 245, 245, 255 | Verified | R2 |

## Files and codecs

Every `SUPPORT_FILEFORMAT_*` switch is listed, including opt-in formats. The default column describes the pinned raylib build settings. No row promises that the reference can export every format it reads. Check each supported direction, memory input, encoded variants and animation where applicable. A switch alone is insufficient evidence.

- For images, use an asymmetric pattern with known alpha and orientation. Compare exact lossless pixels. Set tolerances for lossy formats first. R2 adds PNG and JPEG file loading. R4 covers the rest of the image contract except the formats that target R8.
- For fonts, compare a measured label, its baseline and fallback glyph. R2 adds file-based TrueType. R5 covers the remaining font operations.
- For models, use known faces, winding, material assignments and animated poses. Include linked and embedded resources where supported.
- For audio, check decoded channel order, pitch, duration and end-of-stream behavior. State any codec delay and tolerances before comparison.
- For each family, include a damaged file and successful recovery. Record fixture provenance and the exact reference build flags. Keep unsupported or untested cases visible.

| Format switch | Default | Coverage | Target | Required case |
| --- | --- | --- | --- |
| `PNG` | On | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover every color type, bit depth, transparency and interlacing, and export. |
| `BMP` | On | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover 1 to 32 bits, padding, both row orders and export. Run lengths are refused, as in raylib. |
| `TGA` | Off | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover gray, color and palettes, origins, run lengths and export. |
| `JPG` | Off | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover baseline and progressive gray and color, and export, with bounded loss. |
| `GIF` | On | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover frame count, order, disposal, transparency and delays. Cleared and restored frames differ from raylib. |
| `QOI` | On | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover exact RGB and RGBA pixels and export. |
| `PEP` | Off | Missing | R8 | Match the optional decoder with a known fixture |
| `PSD` | Off | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover the merged RGB picture with alpha at 8 and 16 bits. |
| `DDS` | On | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover DXT1, DXT3 and DXT5 blocks, 16, 24 and 32-bit color, and mip levels. |
| `HDR` | Off | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover flat and run-length rows with values up to 3200. |
| `PIC` | Off | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover raw and run-length channel packets. |
| `PNM` | Off | Mapped | R4 | [Image file checks](../../../verification/scenarios/image-files.md) cover gray and RGB as text and bytes. |
| `KTX` | Off | Missing | R8 | Orientation and mip layout |
| `ASTC` | Off | Missing | R8 | Block dimensions and edge blocks |
| `PKM` | Off | Missing | R8 | Padded texture extent |
| `PVR` | Off | Missing | R8 | Levels and alpha layout |
| `TTF` | On | Partial | R5 | [TrueType file checks](../../../verification/scenarios/truetype.md) cover a fixed Unicode face at two sizes with grayscale masks, metrics and failure recovery. Memory input, explicit glyph selection and other TrueType variants remain open. |
| `FNT` | On | Missing | R5 | Descriptor and atlas pairing |
| `BDF` | Off | Partial | R5 | Existing BDF subset, glyph metrics and unsupported records |
| `OBJ` | On | Partial | R6 | Existing triangulated UV subset and additional reference cases |
| `MTL` | On | Missing | R6 | Material assignment and relative texture paths |
| `IQM` | On | Missing | R6 | Joints and animated poses |
| `GLTF` | On | Missing | R6 | JSON and binary GLB with materials and animation |
| `VOX` | On | Missing | R6 | Palette index and axis order |
| `M3D` | On | Missing | R6 | Geometry and hierarchy |
| `WAV` | On | Partial | R7 | Existing PCM16 path and other supported encodings |
| `OGG` | On | Missing | R7 | Vorbis stream boundary and seek |
| `MP3` | On | Missing | R7 | Frame boundaries and encoder delay |
| `QOA` | On | Missing | R7 | Slice boundaries and final frame |
| `FLAC` | Off | Missing | R7 | Lossless sample values |
| `XM` | On | Missing | R7 | Tracker pattern order and loop point |
| `MOD` | On | Missing | R7 | Channel mix and pattern transitions |
