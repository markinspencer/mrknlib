# Jai library reuse audit

[Parity tracker](../Parity.md) · [Product specification](../Specification.md#official-jai-and-the-temporary-compiler) · [Sources and limits](Jai-sources.md) · [Supporting contracts](#supporting-contracts) · [Recount](Audit.md)

**No current official module match is confirmed.** The 22 December 2026 public review found historical examples and a beta tutorial. We could not verify a current public Thekla module inventory. These are engineering decisions about where to look first. They leave all existing mrknlib coverage labels and release targets unchanged.

| Reference | Functions | Compare | Adapt | Own |
| --- | ---: | ---: | ---: | ---: |
| [Core](#core) | 221 | 31 | 74 | 116 |
| [Shapes](#shapes) | 75 | 16 | 0 | 59 |
| [Textures](#textures) | 125 | 26 | 27 | 72 |
| [Text](#text) | 59 | 20 | 16 | 23 |
| [Models](#models) | 73 | 10 | 5 | 58 |
| [Audio](#audio) | 66 | 5 | 6 | 55 |
| [Math](#math) | 146 | 79 | 67 | 0 |
| **Total** | 765 | 187 | 195 | 383 |

- **Compare** a library operation or language expression directly with the reference before writing anything equivalent.
- **Adapt** a reusable part if it exists. Expect to reconcile a convention, lifetime, data layout or error path.
- **Own** the public behavior in mrknlib. A module can still provide supporting operations. Keep renderer state, resource lifetimes and shared input under one owner.

Each function has one starting point. The counts measure neither availability nor effort. The **lead** column links to the actual scope of the evidence. A chapter on a topic can cover only part of a range. **Open** means no specific lead was found. No row says a capability is absent from Jai.

## First decisions

| Work | Try first | Keep independent |
| --- | --- | --- |
| R2 packaging and timing | Check the [executable path](Jai-sources.md#files) and [monotonic clock](Jai-sources.md#time) with a moved project. | Keep asset precedence, frame boundaries, pacing and skip handling in mrknlib. |
| R2 images and fonts | Use CPU decoders. [TrueType on Jacket](#truetype-on-jacket) reuses its FreeType bindings and static library. | Keep glyph data, fallback, metrics, texture upload and handle ownership under the shared mrknlib text contract. |
| R3 math | Start with the [five vector operations illustrated in the guide](Jai-sources.md#vectors). Verify representation and all operators before adopting a shared type. | Preserve the 146 behavior checks. No reason to design 146 new entry points or to assume a particular extension. |
| R3 files and R5 strings | Compare read, write, copy, split and join. Check ownership with an empty input and embedded zeros. | Keep callback dispatch, diagnostics and the promised return lifetime explicit. |
| R4, R6 and R7 | Look for independent pixel, geometry, importer and sample operations before implementing the algorithms. | Keep actual drawing, ordering, presentation and mixing under the library's public contract. |

## Reading the comparison

Find the function in the [tracker](../Parity.md#find-a-feature). Each range below includes both named endpoints and everything between them in header order. A link opens the source group. The [inventory check](Audit.md) rejects a missing, duplicated or reordered range. The checks here supplement each original row.

## Core

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`InitWindow`](Core.md#window-lifetime-and-state) | 1 | Adapt | [Window](Jai-sources.md#window) | Compare creation and usable client size. Keep renderer selection, startup errors and cleanup in mrknlib. |
| [`CloseWindow` → `RestoreWindow`](Core.md#window-lifetime-and-state) | 17 | Own | [Window](Jai-sources.md#window) | Observe actual flags, resize, minimize, restore and close events. A quit event alone cannot determine focus or readiness. |
| [`SetWindowIcon` → `GetWindowHandle`](Core.md#window-controls-and-displays) | 11 | Adapt | [Window](Jai-sources.md#window) | Check native window operations and lifetime. Distinguish program icon resources from changing an open window's icons. |
| [`GetScreenWidth` → `GetRenderHeight`](Core.md#window-controls-and-displays) | 4 | Own | [Window](Jai-sources.md#window) | Track logical dimensions, drawable pixels and active offscreen targets independently. |
| [`GetMonitorCount` → `GetMonitorName`](Core.md#window-controls-and-displays) | 11 | Adapt | [Open](Jai-sources.md#open) | Request display geometry, names, DPI and refresh. Recheck the monitor after a move. |
| [`SetClipboardText` → `GetClipboardImage`](Core.md#clipboard-event-waiting-and-cursor) | 3 | Adapt | [Open](Jai-sources.md#open) | Check text encoding, clipboard ownership and image layout. Copy before another application replaces the data. |
| [`EnableEventWaiting` → `IsCursorOnScreen`](Core.md#clipboard-event-waiting-and-cursor) | 8 | Own | [Window](Jai-sources.md#window) | Combine event waiting, pointer capture and visibility with the host event loop. Check focus loss. |
| [`ClearBackground` → `EndScissorMode`](Core.md#frame-lifetime-and-drawing-modes) | 15 | Own | [Drawing](Jai-sources.md#drawing) | Keep scope validation, state restoration and submission on both renderers. A clear or swap binding cannot supply the frame contract. |
| [`BeginVrStereoMode` → `UnloadVrStereoConfig`](Core.md#stereo-rendering) | 4 | Own | [Open](Jai-sources.md#open) | Check per-eye matrices, viewports, distortion and cleanup with asymmetric input. |
| [`LoadShader` → `UnloadShader`](Core.md#shader-loading-and-bindings) | 10 | Own | [Drawing](Jai-sources.md#drawing) | Match shader compilation, input locations, constants, textures and invalidation on both backends. |
| [`GetScreenToWorldRay` → `GetCameraMatrix2D`](Core.md#camera-projection-and-picking) | 8 | Adapt | [Math](Jai-sources.md#math) | Test projection and picking with a known viewport, vertical axis, depth range and off-center camera. |
| [`SetTargetFPS` → `GetFrameTime`](Core.md#frame-timing-and-manual-control) | 2 | Own | [Time](Jai-sources.md#time) | Uses SDL3 nanosecond ticks and precise delay from Jacket bindings. mrknlib owns the frame boundaries, frame limit, and [skip behavior](../../../modules/mrknlib/timing.md). |
| [`GetTime`](Core.md#frame-timing-and-manual-control) | 1 | Adapt | [Time](Jai-sources.md#time) | Converts SDL3 nanosecond ticks to monotonic seconds since the current window opened. |
| [`GetFPS`](Core.md#frame-timing-and-manual-control) | 1 | Own | [Time](Jai-sources.md#time) | Measures the latest ten successful presentation intervals and counts elapsed time across skipped attempts. |
| [`SwapScreenBuffer` → `PollInputEvents`](Core.md#frame-timing-and-manual-control) | 2 | Own | [Window](Jai-sources.md#window) | Ensure a single presentation and event pump per requested step, including host-driven loops. |
| [`WaitTime`](Core.md#frame-timing-and-manual-control) | 1 | Adapt | [Time](Jai-sources.md#time) | Check fractional seconds, zero and oversleep before relying on a millisecond sleep. |
| [`SetRandomSeed` → `GetRandomValue`](Core.md#random-values) | 2 | Adapt | [Random](Jai-sources.md#random) | Check repeatable seeding and an inclusive integer range including negative bounds. Float range examples are insufficient. |
| [`LoadRandomSequence` → `UnloadRandomSequence`](Core.md#random-values) | 2 | Own | [Random](Jai-sources.md#random) | Verify unique selection, impossible counts and release of the returned sequence. |
| [`TakeScreenshot`](Core.md#application-utilities) | 1 | Own | [Images](Jai-sources.md#images) | Capture the active image before encoding. Verify orientation and failure to write. |
| [`SetConfigFlags`](Core.md#application-utilities) | 1 | Own | [Window](Jai-sources.md#window) | Apply options before initialization. Reject a renderer substitution. |
| [`OpenURL`](Core.md#application-utilities) | 1 | Adapt | [Open](Jai-sources.md#open) | Look for OS dispatch and explicit failure reporting. Use a controlled local test handler. |
| [`SetTraceLogLevel` → `SetTraceLogCallback`](Core.md#application-utilities) | 3 | Adapt | [Memory](Jai-sources.md#memory) | Compare severity, formatting, callback context and lifetime. Verify filtering before delivery. |
| [`MemAlloc` → `MemFree`](Core.md#application-utilities) | 3 | Adapt | [Memory](Jai-sources.md#memory) | Pair allocation and release with the same allocator. Verify data survives resize and handle failure without losing the original. |
| [`LoadFileData` → `SaveFileData`](Core.md#file-contents-and-callbacks) | 3 | Adapt | [Files](Jai-sources.md#files) | Preserve embedded zeros, partial failure, empty reads and buffer ownership. A text return type alone cannot settle this. |
| [`ExportDataAsCode`](Core.md#file-contents-and-callbacks) | 1 | Own | [Files](Jai-sources.md#files) | Check that source emitted for a byte fixture reconstructs the exact input. |
| [`LoadFileText` → `SaveFileText`](Core.md#file-contents-and-callbacks) | 3 | Adapt | [Files](Jai-sources.md#files) | Check encoding, newline preservation and allocation lifetime for empty and non-ASCII files. |
| [`SetLoadFileDataCallback` → `SetSaveFileTextCallback`](Core.md#file-contents-and-callbacks) | 4 | Own | [Files](Jai-sources.md#files) | Allow caller replacements for both binary and text paths. Test a declined write. |
| [`FileRename` → `FileMove`](Core.md#file-contents-and-callbacks) | 4 | Compare | [Files](Jai-sources.md#files) | Compare rename, move, copy, delete and destination-exists behavior under Windows. |
| [`FileTextReplace` → `FileTextFindIndex`](Core.md#file-contents-and-callbacks) | 2 | Adapt | [Strings](Jai-sources.md#strings) | Combine byte search or replacement with file I/O. Check a missing match and a failed save. |
| [`FileExists` → `GetFileModTime`](Core.md#file-metadata-and-paths) | 6 | Compare | [Files](Jai-sources.md#files) | Check file versus directory, hidden attributes, extensions, lengths and timestamp units. |
| [`GetFileExtension` → `GetPrevDirectoryPath`](Core.md#file-metadata-and-paths) | 5 | Compare | [Files](Jai-sources.md#files) | Try a dotted directory, a filename without an extension, drive roots and a trailing separator. |
| [`GetWorkingDirectory` → `ChangeDirectory`](Core.md#file-metadata-and-paths) | 4 | Compare | [Files](Jai-sources.md#files) | Distinguish executable and working directories after relocation. Check nested creation and failures. |
| [`IsPathFile` → `IsFileNameValid`](Core.md#file-metadata-and-paths) | 4 | Compare | [Files](Jai-sources.md#files) | Compare relative and absolute paths, nonexistent entries and Windows reserved names. |
| [`LoadDirectoryFiles` → `UnloadDirectoryFiles`](Core.md#directory-scans-and-dropped-files) | 3 | Adapt | [Files](Jai-sources.md#files) | Compare filtered recursion, entries and ownership. Do not depend on enumeration order. |
| [`IsFileDropped` → `UnloadDroppedFiles`](Core.md#directory-scans-and-dropped-files) | 3 | Own | [Window](Jai-sources.md#window) | Associate drops with the right update and preserve paths through the documented lifetime. |
| [`GetDirectoryFileCount` → `GetDirectoryFileCountEx`](Core.md#directory-scans-and-dropped-files) | 2 | Adapt | [Files](Jai-sources.md#files) | Check that the unfiltered immediate count includes child directories and that the files-only count excludes them. |
| [`CompressData` → `DecompressData`](Core.md#compression-encoding-and-checksums) | 2 | Compare | [Open](Jai-sources.md#open) | Check the required DEFLATE representation and damaged input with an independent fixture. |
| [`EncodeDataBase64` → `DecodeDataBase64`](Core.md#compression-encoding-and-checksums) | 2 | Compare | [Open](Jai-sources.md#open) | Compare alphabet, padding, explicit length and an embedded zero byte. |
| [`ComputeCRC32` → `ComputeSHA256`](Core.md#compression-encoding-and-checksums) | 4 | Compare | [Open](Jai-sources.md#open) | Check output width and byte order using published test vectors. A private shader integrity check supplies no public API evidence. |
| [`LoadAutomationEventList` → `PlayAutomationEvent`](Core.md#event-recording-and-playback) | 8 | Own | [Window](Jai-sources.md#window) | Keep event order, frame offsets, persistence and playback under the same input contract. |
| [`IsKeyPressed` → `SetExitKey`](Core.md#keyboard-and-text-input) | 9 | Own | [Window](Jai-sources.md#window) | Check down, pressed, repeat, release and text queues individually. Preserve the host's events. |
| [`IsGamepadAvailable` → `SetGamepadVibration`](Core.md#gamepads) | 11 | Adapt | [Open](Jai-sources.md#open) | Check hot-plug, button edges, axes, mappings and vibration against hardware. |
| [`IsMouseButtonPressed` → `SetMouseCursor`](Core.md#mouse-buttons-motion-and-wheel) | 14 | Own | [Window](Jai-sources.md#window) | Verify movement, focus, capture, scaling, wheel axes and cursor choices in the shared event stream. |
| [`GetTouchX` → `GetTouchPointCount`](Core.md#touch-and-gestures) | 5 | Adapt | [Open](Jai-sources.md#open) | Check stable contact IDs as fingers enter and leave the surface. |
| [`SetGesturesEnabled` → `GetGesturePinchAngle`](Core.md#touch-and-gestures) | 8 | Own | [Open](Jai-sources.md#open) | Verify masks, distances, signed angles and durations from controlled contact traces. |
| [`UpdateCamera` → `UpdateCameraPro`](Core.md#camera-controls) | 2 | Own | [Math](Jai-sources.md#math) | Compare orbit, movement and zoom conventions. Vector arithmetic is only one part of camera control. |

## Shapes

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`SetShapesTexture` → `GetShapesTextureRectangle`](Shapes.md#shape-textures) | 3 | Own | [Drawing](Jai-sources.md#drawing) | Keep texture state, source bounds and the fallback texture consistent with batching. |
| [`DrawPixel` → `DrawLineDashed`](Shapes.md#pixels-and-lines) | 8 | Own | [Drawing](Jai-sources.md#drawing) | Check pixel centers, width, coverage, dash phase and clipping. A vertex primitive leaves these choices open. |
| [`DrawTriangle` → `DrawTriangleStrip`](Shapes.md#triangles) | 6 | Own | [Drawing](Jai-sources.md#drawing) | Check winding, interpolated colors and shared edges. Compare triangle, fan and strip output. |
| [`DrawRectangle` → `DrawRectangleRoundedLinesEx`](Shapes.md#rectangles) | 12 | Own | [Drawing](Jai-sources.md#drawing) | Use a quad only when rotation, corners, border placement and gradients match. |
| [`DrawPoly` → `DrawCircleLinesEx`](Shapes.md#regular-polygons-circles-and-sectors) | 12 | Own | [Drawing](Jai-sources.md#drawing) | Compare segment limits, centers and sweep direction. The guide builds its own circle. |
| [`DrawEllipse` → `DrawRingLinesEx`](Shapes.md#ellipses-and-rings) | 8 | Own | [Drawing](Jai-sources.md#drawing) | Check inner and outer arcs, elliptical radii and partial sweeps. |
| [`DrawSplineLinear` → `DrawSplineSegmentBezierCubic`](Shapes.md#spline-drawing) | 10 | Own | [Math](Jai-sources.md#math) | Preserve thickness, joins and endpoints when tessellating each curve. |
| [`GetSplinePointLinear` → `GetSplinePointBezierCubic`](Shapes.md#spline-coordinates) | 5 | Compare | [Open](Jai-sources.md#open) | Look for each exact curve basis. Compare endpoints and a known interior sample before reusing interpolation. |
| [`CheckCollisionRecs` → `GetCollisionRec`](Shapes.md#collision-tests) | 11 | Compare | [Open](Jai-sources.md#open) | Check boundaries separately for touching rectangles, circles, triangles, polygons and line intersections. |

## Textures

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`LoadImage`](Textures.md#cpu-image-input-and-output) | 1 | Adapt | [Images](Jai-sources.md#images) | Check each file decoder against the format list. A PNG declaration alone leaves other formats and image ownership open. |
| [`LoadImageRaw`](Textures.md#cpu-image-input-and-output) | 1 | Adapt | [Files](Jai-sources.md#files) | Read exact bytes, then enforce dimensions, offset and pixel layout. |
| [`LoadImageAnim` → `LoadImageFromMemory`](Textures.md#cpu-image-input-and-output) | 3 | Adapt | [Open](Jai-sources.md#open) | Check both animated inputs and memory decoders for ordered RGBA frames, counts and buffer lifetimes. |
| [`LoadImageFromTexture` → `LoadImageFromScreen`](Textures.md#cpu-image-input-and-output) | 2 | Own | [Drawing](Jai-sources.md#drawing) | Read back a texture and the window on each backend. Check synchronization, orientation and alpha. |
| [`IsImageValid` → `UnloadImage`](Textures.md#cpu-image-input-and-output) | 2 | Own | [Images](Jai-sources.md#images) | Define valid metadata and unambiguous release of caller-visible pixels. |
| [`ExportImage` → `ExportImageToMemory`](Textures.md#cpu-image-input-and-output) | 2 | Adapt | [Open](Jai-sources.md#open) | Compare file and memory encoders with a round trip and an unsupported export. |
| [`ExportImageAsCode`](Textures.md#cpu-image-input-and-output) | 1 | Own | [Files](Jai-sources.md#files) | Reconstruct the dimensions, format and bytes from the exported representation. |
| [`GenImageColor` → `GenImageChecked`](Textures.md#image-generation) | 5 | Own | [Colors](Jai-sources.md#colors) | Check gradient endpoints, interpolation and partial cells. Generic color math leaves pattern rules open. |
| [`GenImageWhiteNoise` → `GenImageCellular`](Textures.md#image-generation) | 3 | Own | [Random](Jai-sources.md#random) | Verify random, Perlin and cellular patterns independently. A generator alone supplies no noise function. |
| [`GenImageText`](Textures.md#image-generation) | 1 | Own | [Fonts](Jai-sources.md#fonts) | Check the generated image against the documented text layout. |
| [`ImageCopy` → `ImageFromChannel`](Textures.md#copies-formats-and-alpha) | 3 | Adapt | [Images](Jai-sources.md#images) | Check independent copies, clipped crops and channel selection. Alter the source after copying. |
| [`ImageText` → `ImageTextEx`](Textures.md#copies-formats-and-alpha) | 2 | Own | [Fonts](Jai-sources.md#fonts) | Check CPU text bounds and alpha separately from GPU drawing. |
| [`ImageFormat` → `ImageAlphaPremultiply`](Textures.md#copies-formats-and-alpha) | 7 | Adapt | [Images](Jai-sources.md#images) | Check power-of-two extension, cropping, format conversion, masking and premultiplied alpha rounding. |
| [`ImageBlurGaussian` → `ImageRotateCCW`](Textures.md#filtering-resizing-and-rotation) | 12 | Compare | [Open](Jai-sources.md#open) | Check filters, kernels, resize modes, mipmaps, dithering and rotations independently with an asymmetric image. |
| [`ImageColorTint` → `ImageColorReplace`](Textures.md#color-edits-and-inspection) | 6 | Adapt | [Colors](Jai-sources.md#colors) | Apply pixel edits to transparent and opaque inputs. Verify byte rounding and untouched channels. |
| [`LoadImageColors` → `GetImageColor`](Textures.md#color-edits-and-inspection) | 6 | Own | [Images](Jai-sources.md#images) | Specify array lifetime, palette limits, alpha bounds and access at the image edge. |
| [`ImageClearBackground` → `ImageDrawTriangleStrip`](Textures.md#cpu-pixels-lines-and-triangles) | 12 | Own | [Drawing](Jai-sources.md#drawing) | CPU pixels need independent line and triangle fill rules even with a working GPU drawing module. |
| [`ImageDrawRectangle` → `ImageDrawCircleGradient`](Textures.md#cpu-rectangles-and-circles) | 12 | Own | [Drawing](Jai-sources.md#drawing) | Compare clipped CPU borders, gradients and circle masks against the reference image. |
| [`ImageDrawImage` → `ImageDrawImagePro`](Textures.md#cpu-image-and-text-composition) | 4 | Own | [Images](Jai-sources.md#images) | Preserve source regions, rotation, tint and blending for CPU copies. |
| [`ImageDrawText` → `ImageDrawTextPro`](Textures.md#cpu-image-and-text-composition) | 3 | Own | [Fonts](Jai-sources.md#fonts) | Rasterize to CPU pixels with the requested origin and rotation. A window text example covers a different destination. |
| [`LoadTexture`](Textures.md#gpu-textures-and-render-targets) | 1 | Adapt | [Images](Jai-sources.md#images) | Separate decoding from texture upload. Retain one public handle and failure path on both renderers. |
| [`LoadTextureFromImage` → `UpdateTextureRec`](Textures.md#gpu-textures-and-render-targets) | 10 | Own | [Drawing](Jai-sources.md#drawing) | Keep upload, cubemap layout, attachments, partial updates and retirement under the renderer. |
| [`GenTextureMipmaps` → `SetTextureWrap`](Textures.md#texture-sampling) | 3 | Own | [Drawing](Jai-sources.md#drawing) | Compare mip levels, wrap boundaries and independent sampler choices. |
| [`DrawTexture` → `DrawTextureNPatch`](Textures.md#sprite-drawing) | 6 | Own | [Drawing](Jai-sources.md#drawing) | Check source orientation, anchors, rotation, nine-patch borders and ordering. |
| [`ColorIsEqual` → `GetColor`](Textures.md#colors-and-pixel-formats) | 14 | Compare | [Colors](Jai-sources.md#colors) | Look up each conversion and blend rule. Compare packed order, HSV wrap, saturation and alpha rounding. |
| [`GetPixelColor` → `GetPixelDataSize`](Textures.md#colors-and-pixel-formats) | 3 | Adapt | [Open](Jai-sources.md#open) | Verify typed pixel access, block alignment and sizes for odd extents. |

## Text

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`GetFontDefault`](Text.md#font-files-glyph-data-and-atlases) | 1 | Own | [Fonts](Jai-sources.md#fonts) | Guarantee text before any asset load and specify who owns the default font. |
| [`LoadFont` → `LoadFontFromMemory`](Text.md#font-files-glyph-data-and-atlases) | 4 | Adapt | [Fonts](Jai-sources.md#fonts) | Compare file, bitmap and memory loading. Test selected glyphs, missing fonts and lifetime of the source buffer. |
| [`IsFontValid` → `ExportFontAsCode`](Text.md#font-files-glyph-data-and-atlases) | 6 | Own | [Fonts](Jai-sources.md#fonts) | Preserve metrics, glyph ownership, atlas padding and export. Compare a missing glyph and release after use. |
| [`DrawFPS` → `DrawTextCodepoints`](Text.md#drawing-and-placement) | 6 | Own | [Fonts](Jai-sources.md#fonts) | Keep FPS formatting, baseline, rotation, spacing, source encoding and batching consistent across renderers. |
| [`SetTextLineSpacing` → `GetGlyphAtlasRec`](Text.md#measurement-and-glyph-lookup) | 7 | Own | [Fonts](Jai-sources.md#fonts) | Compare measurement with ink bounds and fallback. Verify glyph indices and atlas rectangles separately. |
| [`LoadUTF8` → `CodepointToUTF8`](Text.md#utf-8-and-codepoints) | 9 | Compare | [Open](Jai-sources.md#open) | Check forward and reverse UTF-8 decoding, byte counts, malformed sequences and ownership. A byte string by itself is insufficient. |
| [`LoadTextLines` → `UnloadTextLines`](Text.md#lines-and-byte-strings) | 2 | Adapt | [Strings](Jai-sources.md#strings) | Verify CRLF, trailing empty lines, line lifetime and release. |
| [`TextCopy` → `TextLength`](Text.md#lines-and-byte-strings) | 3 | Compare | [Strings](Jai-sources.md#strings) | Check byte length, exact equality and copied data after modifying its source. |
| [`TextFormat`](Text.md#lines-and-byte-strings) | 1 | Adapt | [Strings](Jai-sources.md#strings) | Match visible substitution, width, precision and temporary buffer lifetime with idiomatic Jai formatting. |
| [`TextSubtext` → `GetTextBetween`](Text.md#lines-and-byte-strings) | 3 | Compare | [Strings](Jai-sources.md#strings) | Check byte offsets, which spaces are removed and behavior with unmatched markers. |
| [`TextReplace` → `TextInsertAlloc`](Text.md#lines-and-byte-strings) | 6 | Adapt | [Strings](Jai-sources.md#strings) | Compare replace and insert variants. Preserve the distinction between temporary and owned output. |
| [`TextJoin` → `TextSplit`](Text.md#lines-and-byte-strings) | 2 | Compare | [Strings](Jai-sources.md#strings) | Check repeated separators, leading and trailing empties, and a join with no final separator. |
| [`TextAppend`](Text.md#lines-and-byte-strings) | 1 | Adapt | [Strings](Jai-sources.md#strings) | Compare the resulting bytes and the caller's updated cursor. |
| [`TextFindIndex`](Text.md#lines-and-byte-strings) | 1 | Compare | [Strings](Jai-sources.md#strings) | Verify first byte offset and the miss result. |
| [`TextToUpper` → `TextToLower`](Text.md#case-conversion-and-numbers) | 2 | Compare | [Strings](Jai-sources.md#strings) | Check complete strings, punctuation and non-ASCII input separately from a single ASCII byte. |
| [`TextToPascal` → `TextToCamel`](Text.md#case-conversion-and-numbers) | 3 | Own | [Open](Jai-sources.md#open) | Check word boundaries. Pascal and camel conversions distinguish spaces from underscores. |
| [`TextToInteger` → `TextToFloat`](Text.md#case-conversion-and-numbers) | 2 | Adapt | [Strings](Jai-sources.md#strings) | Check signs, decimal points, invalid input, trailing text and the public failure result. |

## Models

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`DrawLine3D` → `DrawGrid`](Models.md#shapes-in-a-3d-view) | 21 | Own | [Drawing](Jai-sources.md#drawing) | Keep 3D tessellation, winding, depth, wire edges and state restoration on both renderers. |
| [`LoadModel`](Models.md#model-loading-and-ownership) | 1 | Adapt | [Open](Jai-sources.md#open) | Look for importers by format. Check indices, multiple surfaces, material links and damaged assets. |
| [`LoadModelFromMesh` → `GetModelBoundingBox`](Models.md#model-loading-and-ownership) | 4 | Own | [Math](Jai-sources.md#math) | Preserve ownership on construction, validation and release. Compute bounds across every mesh. |
| [`DrawModel` → `DrawBillboardPro`](Models.md#model-views-and-billboards) | 8 | Own | [Drawing](Jai-sources.md#drawing) | Check transforms, wire modes, facing, pivots, tint and occlusion with a known camera. |
| [`UploadMesh` → `DrawMeshInstanced`](Models.md#mesh-upload-drawing-and-export) | 5 | Own | [Drawing](Jai-sources.md#drawing) | Keep upload, partial edits, retirement, material state and instance ordering consistent across backends. |
| [`GetMeshBoundingBox` → `GenMeshTangents`](Models.md#mesh-upload-drawing-and-export) | 2 | Compare | [Math](Jai-sources.md#math) | Look for mesh bounds and tangent generation. Check mirrored UVs and a degenerate face. |
| [`ExportMesh` → `ExportMeshAsCode`](Models.md#mesh-upload-drawing-and-export) | 2 | Adapt | [Files](Jai-sources.md#files) | Round-trip geometry and attributes. File output does not define the mesh format. |
| [`GenMeshPoly` → `GenMeshCubicmap`](Models.md#generated-meshes) | 11 | Own | [Math](Jai-sources.md#math) | Match topology, seams, normals, winding and UVs including height and block maps. |
| [`LoadMaterials`](Models.md#materials) | 1 | Adapt | [Open](Jai-sources.md#open) | Check linked resources, relative paths and a missing map. |
| [`LoadMaterialDefault` → `SetModelMeshMaterial`](Models.md#materials) | 5 | Own | [Drawing](Jai-sources.md#drawing) | Check default material, bindings, ownership and invalid assignments. |
| [`LoadModelAnimations`](Models.md#skeletal-animation) | 1 | Adapt | [Open](Jai-sources.md#open) | Compare clip timing, hierarchy, bind poses and multiple animation files. |
| [`UpdateModelAnimation` → `IsModelAnimationValid`](Models.md#skeletal-animation) | 4 | Own | [Math](Jai-sources.md#math) | Check interpolation, blending and skeleton compatibility with an independently known pose. |
| [`CheckCollisionSpheres` → `GetRayCollisionQuad`](Models.md#overlap-and-ray-hits) | 8 | Compare | [Open](Jai-sources.md#open) | Check contacts, parallel rays, inside origins, transformed meshes and returned hit normals and distances. |

## Audio

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`InitAudioDevice` → `GetMasterVolume`](Audio.md#playback-device-and-master-volume) | 5 | Own | [Audio](Jai-sources.md#audio) | Check unavailable devices, reopen and global gain with captured output. |
| [`LoadWave` → `LoadWaveFromMemory`](Audio.md#wave-data-and-sound-ownership) | 2 | Adapt | [Audio](Jai-sources.md#audio) | Check file and memory decoding, including truncated chunks. Distinguish a WAV header from decoded samples. |
| [`IsWaveValid` → `UnloadSoundAlias`](Audio.md#wave-data-and-sound-ownership) | 9 | Own | [Audio](Jai-sources.md#audio) | Specify playback assets, alias sharing, independent updates and release order. Check that surviving voices remain valid. |
| [`ExportWave` → `ExportWaveAsCode`](Audio.md#wave-data-and-sound-ownership) | 2 | Adapt | [Open](Jai-sources.md#open) | Round-trip sample count, format and channel order through each export. |
| [`PlaySound` → `SetSoundPan`](Audio.md#short-sounds-and-voice-controls) | 8 | Own | [Audio](Jai-sources.md#audio) | Compare simultaneous plays, pause, stop, gain, pitch and left/right balance. Check final silence. |
| [`WaveCopy` → `UnloadWaveSamples`](Audio.md#wave-editing-and-sample-conversion) | 5 | Compare | [Open](Jai-sources.md#open) | Compare crop endpoints, resampling, channel mapping and normalized samples. Verify returned storage ownership. |
| [`LoadMusicStream` → `LoadMusicStreamFromMemory`](Audio.md#streamed-music) | 2 | Adapt | [Audio](Jai-sources.md#audio) | Look for incremental decoding and seeking with both source kinds. Whole-file playback is insufficient. |
| [`IsMusicValid` → `GetMusicTimePlayed`](Audio.md#streamed-music) | 14 | Own | [Audio](Jai-sources.md#audio) | Verify bounded buffering, time position, seek, pause, repeat and teardown across a refill boundary. |
| [`LoadAudioStream` → `SetAudioStreamCallback`](Audio.md#raw-audio-streams) | 15 | Own | [Audio](Jai-sources.md#audio) | Check sample versus frame units, queue availability, callback lifetime, restart and underruns. |
| [`AttachAudioStreamProcessor` → `DetachAudioMixedProcessor`](Audio.md#stream-and-mix-processors) | 4 | Own | [Open](Jai-sources.md#open) | Measure a known signal before and after per-stream and mixed processing. Detach without stale calls. |

## Math

| Reference range | Count | Start | Lead | What to compare or retain |
| --- | ---: | --- | --- | --- |
| [`Clamp` → `Wrap`](Math.md#scalars) | 5 | Compare | [Math](Jai-sources.md#math) | Check scalar bounds, extrapolation, normalized ranges and wrapping a negative input. No exact signature follows from the chapter overview. |
| [`FloatEquals`](Math.md#scalars) | 1 | Adapt | [Open](Jai-sources.md#open) | Verify the reference tolerance scales with magnitude, including close values above one. |
| [`Vector2Zero` → `Vector2DistanceSqr`](Math.md#two-dimensions) | 12 | Compare | [Math](Jai-sources.md#math) | Check literals, scalar offsets, dot, signed cross, length and squared distance. A two-field type proves none of the operators. |
| [`Vector2Angle` → `Vector2LineAngle`](Math.md#two-dimensions) | 2 | Adapt | [Math](Jai-sources.md#math) | Compare signed vector angle with the opposite vertical convention of line angle. |
| [`Vector2Scale` → `Vector2Divide`](Math.md#two-dimensions) | 4 | Compare | [Math](Jai-sources.md#math) | Distinguish a scalar scale from per-component multiplication and division. |
| [`Vector2Normalize`](Math.md#two-dimensions) | 1 | Adapt | [Math](Jai-sources.md#math) | Check the zero vector and a 3–4 vector. Keep the zero result when no direction exists. |
| [`Vector2Transform`](Math.md#two-dimensions) | 1 | Adapt | [Math](Jai-sources.md#math) | Verify the 4×4 point transform includes translation with the implicit third coordinate zero. |
| [`Vector2Lerp` → `Vector2Rotate`](Math.md#two-dimensions) | 5 | Compare | [Math](Jai-sources.md#math) | Check interpolation, reflection, per-axis extrema and a positive quarter turn. |
| [`Vector2MoveTowards` → `Vector2Refract`](Math.md#two-dimensions) | 6 | Adapt | [Math](Jai-sources.md#math) | Compare movement near a target, reciprocal, length versus component clamps, tolerance and total internal reflection. |
| [`Vector3Zero` → `Vector3One`](Math.md#three-dimensions) | 2 | Compare | [Math](Jai-sources.md#math) | Try ordinary literals before adding constructors. Check every component. |
| [`Vector3Add` → `Vector3Scale`](Math.md#three-dimensions) | 5 | Compare | [Vectors](Jai-sources.md#vectors) | The guide demonstrates vector addition, subtraction and scalar scaling. Check scalar addition and subtraction separately. |
| [`Vector3Multiply` → `Vector3CrossProduct`](Math.md#three-dimensions) | 2 | Compare | [Math](Jai-sources.md#math) | Check component multiplication and a right-handed cross product with reversed arguments. |
| [`Vector3Perpendicular`](Math.md#three-dimensions) | 1 | Adapt | [Math](Jai-sources.md#math) | Check the chosen axis, length and tie handling. Many different perpendiculars are mathematically valid. |
| [`Vector3Length` → `Vector3DistanceSqr`](Math.md#three-dimensions) | 5 | Compare | [Math](Jai-sources.md#math) | Check dot products and squared results against hand-computed coordinates. |
| [`Vector3Angle` → `Vector3Normalize`](Math.md#three-dimensions) | 4 | Adapt | [Math](Jai-sources.md#math) | Distinguish unsigned angle, negation, component division and normalization. Include nearly parallel and zero vectors. |
| [`Vector3Project` → `Vector3Reject`](Math.md#three-dimensions) | 2 | Compare | [Math](Jai-sources.md#math) | Check projection onto a nonunit axis and that adding rejection recovers the original. |
| [`Vector3OrthoNormalize` → `Vector3MoveTowards`](Math.md#three-dimensions) | 5 | Adapt | [Math](Jai-sources.md#math) | Check orthonormalization, transform order, both rotation forms and the maximum movement step. |
| [`Vector3Lerp`](Math.md#three-dimensions) | 1 | Compare | [Math](Jai-sources.md#math) | Verify endpoints and a value outside the unit interval. |
| [`Vector3CubicHermite`](Math.md#three-dimensions) | 1 | Compare | [Open](Jai-sources.md#open) | Look for the exact tangent convention and parameter order. Test a nonsymmetric midpoint. |
| [`Vector3Reflect` → `Vector3Max`](Math.md#three-dimensions) | 3 | Compare | [Math](Jai-sources.md#math) | Compare reflection and extrema with mixed signs. |
| [`Vector3Barycenter` → `Vector3ToFloatV`](Math.md#three-dimensions) | 3 | Adapt | [Math](Jai-sources.md#math) | Verify barycentric weights, inverse projection, perspective division and packed component order. |
| [`Vector3Invert` → `Vector3Refract`](Math.md#three-dimensions) | 5 | Adapt | [Math](Jai-sources.md#math) | Test reciprocal, both clamp forms, magnitude-dependent equality and refraction independently. |
| [`Vector4Zero` → `Vector4Divide`](Math.md#four-dimensions) | 15 | Compare | [Math](Jai-sources.md#math) | Exercise all four components including a nonzero fourth lane, scalar offsets and componentwise division. |
| [`Vector4Normalize`](Math.md#four-dimensions) | 1 | Adapt | [Math](Jai-sources.md#math) | Test zero and a vector with only its fourth component nonzero. |
| [`Vector4Min` → `Vector4Lerp`](Math.md#four-dimensions) | 3 | Compare | [Math](Jai-sources.md#math) | Compare component minima, maxima and interpolation including the fourth lane. |
| [`Vector4MoveTowards` → `Vector4Equals`](Math.md#four-dimensions) | 3 | Adapt | [Math](Jai-sources.md#math) | Check overshoot, tiny target distance, reciprocal and all four component tolerances. |
| [`MatrixDeterminant` → `MatrixSubtract`](Math.md#matrices) | 7 | Compare | [Math](Jai-sources.md#math) | Check size, identity, transpose, trace, determinant, inverse and element arithmetic with a nonsymmetric matrix. |
| [`MatrixMultiply`](Math.md#matrices) | 1 | Adapt | [Math](Jai-sources.md#math) | The guide mentions matrix products. Verify order by composing translation and scale in both orders. |
| [`MatrixMultiplyValue`](Math.md#matrices) | 1 | Compare | [Math](Jai-sources.md#math) | Scale all 16 entries including translation and the last homogeneous component. |
| [`MatrixTranslate` → `MatrixScale`](Math.md#matrices) | 8 | Adapt | [Math](Jai-sources.md#math) | Check translation, axis and Euler rotations, both rotation orders and nonuniform scale against transformed basis points. |
| [`MatrixFrustum` → `MatrixToFloatV`](Math.md#matrices) | 5 | Adapt | [Math](Jai-sources.md#math) | Separate camera convention, depth range and packed output. Check both frustum planes and the locations of the translation components. |
| [`QuaternionAdd` → `QuaternionIdentity`](Math.md#quaternions) | 5 | Compare | [Math](Jai-sources.md#math) | Check component arithmetic, scalar offsets and the identity rotation. A documented type alone cannot settle these. |
| [`QuaternionLength` → `QuaternionSlerp`](Math.md#quaternions) | 9 | Adapt | [Math](Jai-sources.md#math) | Check nonunit length, zero, inverse, product order, component division, linear, normalized and spherical interpolation. Try opposite signs. |
| [`QuaternionCubicHermiteSpline`](Math.md#quaternions) | 1 | Compare | [Open](Jai-sources.md#open) | Look for normalized quaternion splines with both tangents. A vector cubic alone leaves normalization open. |
| [`QuaternionFromVector3ToVector3` → `QuaternionTransform`](Math.md#quaternions) | 8 | Adapt | [Math](Jai-sources.md#math) | Check opposite directions, axis sign, angle order, matrix conversions and the distinction between transforming four components and rotating a point. |
| [`QuaternionEquals`](Math.md#quaternions) | 1 | Adapt | [Open](Jai-sources.md#open) | Test both signs of the same rotation and a nearby, distinct rotation. Component equality alone fails. |
| [`MatrixCompose` → `MatrixDecompose`](Math.md#composition-and-decomposition) | 2 | Adapt | [Math](Jai-sources.md#math) | Check argument order and signed scales. Rebuild a rotated, translated and reflected basis and compare four transformed points. |

## TrueType on Jacket

Jacket 0.47.0 for Windows x64 supplies the `freetype` bindings and the
static archive in `native-libs/windows-x64`. The linked library reports
FreeType 2.15.0 through `FT_Library_Version`. The adapter uses the
Windows-width declarations and `FT_New_Memory_Face`, selects the Unicode
map and renders unhinted outlines into 8-bit grayscale masks. A 4×4 area
average reduces curve rasterization error at the final pixel size. The
adapter transfers coverage and metrics to the shared text layout and
closes the native face before returning.

The [TrueType scenario](../../../verification/scenarios/truetype.md)
compares independent masks on Vulkan and Direct3D 12 and uses
`dumpbin /dependents` on the moved executables. Built-in and BDF callers
link under their existing compiler setup. The package builder supplies
the bundled archive search path for the build invocation and stages the
FreeType attribution. Check version, bindings, mask output, archive
resolution and redistribution terms when changing toolchains. An
equivalent official Jai module remains unverified.

## Supporting contracts

The function counts exclude the following [public data, settings and formats](Support.md). The same evidence limit applies to each item. The linked tables enumerate all members, aliases and required cases.

| Inventory | Decision | Reuse test |
| --- | --- | --- |
| [Data and callbacks](Support.md#data-and-callbacks) | Compare ordinary vectors, matrices and quaternions first. Adapt file, trace and audio callbacks. Own the remaining public records and handles. | Verify sizes, component order, conversion and lifetimes, including the camera and texture aliases. Releasing a resource must invalidate stale handles on both renderers. |
| [21 enums and 305 entries](Support.md#options-and-flags) | Map platform inputs where available. Own rendering, asset and camera choices. | Test each public value in its consuming operation. Check aliases and masks independently of numeric representations. |
| [19 math values and six conveniences](Support.md#math-constants-and-conversions) | Compare constants, literal construction and packing with [Math](Jai-sources.md#math). | Check every component, angle units and packed order. A similarly named epsilon can describe a different tolerance. |
| [26 named colors](Support.md#named-colors) | Own the reference palette. Use any suitable matching value type. | Compare four bytes per color and swatches on each renderer. |
| [16 image switches](Support.md#files-and-codecs) | Check decoders and encoders separately. Only PNG has a concrete [historical binding lead](Jai-sources.md#images) here. | Include disabled switches. Check alpha, orientation, memory inputs, animation and compressed layouts where supported. |
| [Three font switches](Support.md#files-and-codecs) | Investigate [TrueType](Jai-sources.md#fonts). FNT and BDF remain open for official reuse. | Match metrics, missing glyphs and atlas output with the same font fixture. |
| [Six model switches](Support.md#files-and-codecs) | No specific importer evidence. Check OBJ, MTL, IQM, GLTF, VOX and M3D individually. | Test material references, mesh axes and animation independently of file parsing. |
| [Seven audio switches](Support.md#files-and-codecs) | Check [WAV and Ogg](Jai-sources.md#audio) first. MP3, QOA, FLAC, XM and MOD remain open. | Verify channel order, seek, duration and end of stream with decoded samples. |

## Temporary dependencies

A source inspection of the public library at `7e1a8c5` found these migration points. This is a list of current dependencies only. None establishes what Thekla will ship.

| Current use | What to isolate and recheck |
| --- | --- |
| [Backend selection](../../../modules/mrknlib/render_state/module.jai) reads compiler options and emits diagnostics. | Map the official build interface. Build each renderer separately and reject a duplicate or invalid choice. Keep selection out of the drawing API. |
| `Extensions/SDL3` serves eight files including [input](../../../modules/mrknlib/input.jai), [audio](../../../modules/mrknlib/audio.jai) and asset loading. | Check bindings, calling conventions, event layout and buffer release. Keep the host and library on one event stream. A module named SDL does not establish SDL3 compatibility. |
| `Extensions/Digest` checks shader files for both backends in [the shared loader](../../../modules/mrknlib/shader_files/module.jai). | Keep manifest bytes and failure behavior stable. Confirm that an unchanged package loads and a mismatched shader is rejected on each backend. |
| `Windows`, `Vulkan`, `d3d12` and `dxgi` supply native bindings. | Check structure layouts, feature switches and lifetimes before comparing images. Identify external SDK requirements independently. |
| `Basic`, `String`, `Unicode`, `Hash_Table` and `Math` support existing algorithms. | Verify overloads, temporary storage, text iteration and numeric precision. Preserve the contracts of [Vec2 and transforms](../../../modules/mrknlib/transforms.jai) and [Vec3 and cameras](../../../modules/mrknlib/camera.jai). |

The [mono and stereo resampler](../../../modules/mrknlib/resampler/filter.jai) uses Jacket's `Extensions/SIMD` in release
builds with array bounds and null pointer checks off (`-o`).
When changing compilers, check unaligned four-float loads and lane order against the [single-channel results](../../../verification/scenarios/waves.md#changing-the-rate-of-a-stream).
Repeat the [mixing timings](../../../verification/scenarios/audio-streams.md#speed) in both builds.

Release 2 uses the CPU-only `Extensions/Image` module supplied by the
Jacket 0.47.0 distribution for PNG and JPEG texture input. The
[image guide](../../../modules/mrknlib/images.md) describes the supported
files and limits. The dependency is private to mrknlib. Reuse in an
official Jai distribution remains unverified. Compare available decoders
against the [image format scenario](../../../verification/scenarios/image-formats.md)
and preserve the public pixels, size limits, cleanup and diagnostics.

The CPU calls for R3 and R4 add these private dependencies. Each stays behind
a mrknlib call with its own fixture, so another library can replace it without
a change for callers.

| Current use | What to isolate and recheck |
| --- | --- |
| `Extensions/Deflate`, `Base64` and `Extensions/Digest` serve [the codecs](../../../modules/mrknlib/codecs.jai). | Exchange data with an independent decoder. Check known digests, damaged input and size limits with the [codec scenario](../../../verification/scenarios/codecs.md). |
| `Extensions/File`, `File`, `File_Utilities`, `Windows` and `Windows_Utf8` serve [file contents](../../../modules/mrknlib/files.jai), [paths](../../../modules/mrknlib/paths.jai) and [directories](../../../modules/mrknlib/directories.jai). | Check non-ASCII and long paths, replacement of an existing file, links and refused access with the [file](../../../verification/scenarios/files.md) and [path](../../../verification/scenarios/paths.md) scenarios. |
| `PCG` and `Hash_Table` serve [random values](../../../modules/mrknlib/random.jai). | Check that a seed repeats its sequence and that ranges stay even. A different generator changes the values after a seed. |
| `Reflection` serves [input recordings](../../../modules/mrknlib/recording.jai). | Check that saved event names load again and that unknown names are refused with the [recording scenario](../../../verification/scenarios/recording.md). |
| `Extensions/Image` also decodes and encodes PNG, JPEG, BMP, GIF, QOI and PNM for the [image files](../../../modules/mrknlib/image_files.jai). | Repeat the damaged file, refused memory and size limit checks of the [image file scenario](../../../verification/scenarios/image-files.md). The size checks in front of it depend on how much memory its decoders use. |
| `Color_Interpolation` and `Float16` serve [colors](../../../modules/mrknlib/colors.jai) and [pixel formats](../../../modules/mrknlib/pixels.jai). | Compare hue conversions and half floats with raylib and with values worked out by hand. |

To repeat the scan, run `git grep -n '#import' -- 'modules/mrknlib/*.jai'` from the project root. Exclude local mrknlib imports. Check examples and verification callers as part of the later migration.

## How to resolve a row

1. Identify the exact official compiler and module distribution, public source or reference location, declaration, provider and dependencies. Separate built-in syntax, an imported Jai module, a third-party binding and example code.
2. Write a minimal caller for the reference behavior. Run against that official distribution without Jacket module paths. Compare a known answer and an edge or failure case with the pinned reference or independently derived output. For example, split a string with two adjacent separators and check every returned field and its lifetime.
3. Record a direct match, a documented difference requiring adaptation, or the specific gap. If the official artifact is unavailable, leave the result unknown. Split a range before recording different results for its members. Keep the target release and the original behavior check.
4. Attach a versioned example, actual results, known limits and independent review to the original row. Only the [parity rules](../Parity.md#record-a-result) can change coverage. Record timing and allocation measurements separately before claiming a performance benefit. Revisit results on a toolchain change.
