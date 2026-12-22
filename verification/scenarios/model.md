# Verify static OBJ models on Windows

Use the [3D comparison](geometry.md) to run the same fixture on both
renderers. The commands below show the Vulkan checks.

Use a connected Windows x64 desktop with one pixel per logical unit.
Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run these commands from the root of a disposable checkout in one
PowerShell session. Leave the fixture visible until it closes.

## Compare the cabin with a direct mesh

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/model.jai -import_dir modules -exe build/model.exe
if ($LASTEXITCODE) { throw 'Example build failed' }
jaic verification/fixtures/model.jai -import_dir modules -exe build/model-check.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-29/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'model.log'
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
.\build\model-check.exe $run.FullName > $log 2>&1
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^ready|^Vulkan |^Rejected|^Reused|^26 vertices|pixels matched|^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
Get-FileHash -LiteralPath "$run\direct.bmp","$run\loaded.bmp"
```

Expect `ready`, the Vulkan device name, and `PASS Vulkan OBJ model`.
Check that synchronization and object lifetime validation ran.
Investigate every warning, error, or hazard.

The [fixture](../fixtures/model.jai) supplies the [cabin](../../assets/models/cabin.obj)
directly as 26 vertices and 48 indices. It checks every position, UV,
and index from [`load_obj`](../../modules/mrknlib/README.md#static-obj-models).
Bounds must be (-1.5, -1, -1) to (1.5, 1.5, 1). The front triangles
share indices 0 and 2. Vertices 3 and 4 share a position where the
gable meets the wall, with separate UVs (0, 0) and (0.03125, 0.3125).

Between two successful loads, check both `Rejected` lines.
The [bad index](../fixtures/bad-index.obj) uses UV 2 on line 7 after
one valid face. Only UV 1 exists. The [quad](../fixtures/quad.obj)
uses four corners on line 6. Expect the line and the cause in each
diagnostic. Neither failure may return partial data. Both successful
loads must survive a reset and overwrite of the temporary allocator.
The fixture releases both CPU models after upload and checks that
their arrays and bounds clear.

## Inspect all three images

Compare `direct.bmp` and `loaded.bmp`. Expect identical hashes.
The [capture helper](../fixtures/capture/module.jai) checks all 196,608
RGB pixels in each frame with zero tolerance. Count from zero at the
top left. At a distance of 3 and a 90-degree vertical field of view,
one world unit spans 64 pixels.

The front wall spans columns 160 to 351. The left half ends at 255.
Check the four rows of the 2 by 4 texture.

| Rows | Left RGB | Right RGB |
| --- | --- | --- |
| 160 to 183 | 240, 48, 48 | 48, 208, 112 |
| 184 to 207 | 252, 176, 64 | 24, 199, 211 |
| 208 to 231 | 169, 96, 224 | 252, 216, 72 |
| 232 to 255 | 72, 128, 240 | 224, 88, 160 |

Check row 96 at the tip of the orange gable. Expect orange at columns
223 and 224. The background is (17, 24, 39). In `back.bmp`, the
camera looks at the solid red back. Only column 287 is red on row 96.
Pixel centers on the steep slope count on the left edge of the front
view and fall outside the right edge of the rear view. This different
middle frame prevents a stale front capture from passing on reload.

## Check the uploads and releases

```powershell
Select-String -LiteralPath $log -Pattern '^vk(CreateBuffer|AllocateMemory|BindBufferMemory|MapMemory|UnmapMemory|CmdBindVertexBuffers|CmdBindIndexBuffer|CmdDraw|QueueSubmit|QueuePresent|WaitForFences|DestroyBuffer|FreeMemory)'
```

Trace the three vertex and index buffers by handle in `model.log`.
Each needs 712 bytes, with 26 vertices of 20 bytes followed by
48 unsigned 32-bit indices at offset 520. Check one indexed draw
of 48 indices and one instance per frame. The fixture releases each
queued mesh before submission. Match the successful submission to
its fence. Expect a successful wait before the renderer destroys
the buffer and frees its memory. Check each release happens once
and shutdown reaches `vkDestroyInstance`.

## Detect a missing face

In the disposable fixture, insert these lines before the line that
calls `mrknlib.create_mesh` in `load_cabin`.
This reverses one front triangle after the CPU checks.

```jai
model.indices[1] = 2;
model.indices[2] = 1;
```

Build and run the fixture again in a new output folder. Expect exit
code 1 and background instead of green at (351, 160) in `loaded.bmp`.
Restore the fixture, rebuild, and repeat the three image checks.

## Check the example

Keep API dumping off for the [interactive example](../../README.md#load-a-static-obj-model).
Save lossless client captures before and after resizing.

```powershell
.\build\model.exe > "$run\escape.log" 2>&1
if ($LASTEXITCODE) { throw 'Check escape.log' }
.\build\model.exe > "$run\close.log" 2>&1
if ($LASTEXITCODE) { throw 'Check close.log' }
```

Press **Escape** in the first window. Resize the second window to
800 by 480, inspect the image, then close the window. Compare these
RGB values exactly. The cabin must hide the ground behind it.

| Feature | RGB | 640 by 400 | 800 by 480 |
| --- | --- | --- | --- |
| Roof | 245, 101, 78 | 333, 141 | 415, 169 |
| Gable | 255, 219, 160 | 285, 161 | 359, 193 |
| Right wall | 185, 104, 77 | 398, 232 | 493, 279 |
| Door | 24, 139, 143 | 251, 246 | 318, 295 |
| Knob | 255, 232, 86 | 259, 240 | 326, 287 |
| Window | 255, 232, 86 | 303, 244 | 380, 293 |
| Left ground | 62, 178, 152 | 212, 244 | 270, 293 |
| Right ground | 28, 130, 122 | 396, 313 | 492, 375 |

At both sizes, check the sprite's door at (34, 46), knob at (38, 42),
and window at (58, 38) against the same colors. Look for the white
`cabin.obj` label beside the sprite. Its first letter has a white
pixel at (98, 33) and background (21, 34, 58) at (96, 33).

Keep the revision, Windows build, display scale, driver, device,
commands, exit codes, logs, and images in the run folder. Stop only
processes you started. Close the PowerShell session to clear layer
settings.
