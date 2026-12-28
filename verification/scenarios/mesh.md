# Verify indexed meshes on Windows

Use the [3D comparison](geometry.md) to run the same fixture on both
renderers. The commands below show the Vulkan checks. For optional vertex
normals and directional lighting, run the [lighting checks](lighting.md).
The [3D mesh checks](meshes-3d.md) cover colors on the vertices, transparency,
repeated textures, changes and who frees what. For filters, use the
[filtering checks](filtering.md).

Use a connected Windows x64 desktop with one pixel per logical unit.
Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run the commands from the root of a disposable checkout in one PowerShell
session. Leave the [fixture](../fixtures/mesh.jai) visible until it closes.

## Build and capture two frames

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic examples/mesh.jai -import_dir modules -exe build/mesh.exe
if ($LASTEXITCODE) { throw 'Example build failed' }
jaic verification/fixtures/mesh.jai -import_dir modules -exe build/mesh-check.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-28/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'mesh.log'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
.\build\mesh-check.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^ready|^Vulkan |^Rejected|pixels matched|^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
```

Expect `ready`, a Vulkan device, three native draws followed by one,
and `PASS Vulkan indexed meshes`. Check the validation log for active
synchronization and object lifetime checks. Investigate every warning,
error or hazard. The [capture helper](../fixtures/capture/module.jai)
checks all 196,608 pixels in each image with zero RGB tolerance.

## Inspect the two cubes

Open `cubes.bmp`. Count from zero at the top left. The camera looks
down negative Z with a 90-degree vertical field of view. At distance
`d`, a world unit covers `192/d` pixels. Both draws use the same
[cube](../../examples/shared/cube.jai) and 2 by 2 image. The cube
spans -1 to 1 on each local axis.
Red (240, 48, 48) and green (48, 208, 112) form the top row. Blue
(72, 128, 240) and yellow (252, 216, 72) form the bottom row.

| Cube center | Local face | Columns | Upper left and right | Lower left and right |
| --- | --- | --- | --- | --- |
| (-3, 0, -5) | +Z | 64 to 159 | Red, green | Blue, yellow |
| Same | +X | 160 to 191 | Red, green | Blue, yellow |
| (3, 0, -7) | +Y | 304 to 319 | Green, yellow | Red, blue |
| Same | +Z | 320 to 383 | Green, yellow | Red, blue |

The left front spans rows 144 to 239. The right front spans 160 to
223 and turns a quarter turn counterclockwise. The two inner faces
narrow toward the center. Their height in pixels equals their horizontal
distance from the center line at 256. On row 176, the side colors
must change between columns 178 and 179 and between 310 and 311.
These are the projected texture midpoints at `256 - 384/5` and
`256 + 384/7`. Linear interpolation in screen space would split the sides
at 176 and 312.

A white triangle at distance 5 separates the two indexed draws.
On row 202, expect blue at column 174 and white at 184 and 328.
The nearer part of the left side hides the triangle. The triangle
hides part of the right front. Losing depth at either pipeline switch
changes these samples. The background is (17, 24, 39).

## Check failure and reuse

1. Check the three `Rejected indices` lines. With three vertices, the
   last index of the second triangle is 3 in the first case. The next
   case starts with `0xffffffff`. The last case supplies only two indices.
   Each call must return a zero handle and an error. The cube must
   still render correctly.
2. Look for `Rejected stale cube`. Before the first submission, the
   fixture releases the queued cube and creates a three-vertex mesh.
   Drawing or releasing the old handle must fail. Both queued cube
   draws must survive.
3. Inspect `replacement.bmp`. The replacement scales the two local axes
   unequally and rotates them by about 26.6 degrees. Its projected
   corners are (220, 240), (316, 192), and (196, 192). Expect 2,880
   pixels of RGB (24, 128, 160) on the same background. The texture has the wrap
   mode `.CLAMP`, so UV (-1, 2) shows blue. The tint multiplies red by one third and blue by
   two thirds. Both the mesh and the texture were released before
   the second submission.

## Trace the shared allocation

```powershell
Select-String -LiteralPath $log -Pattern '^vk(CreateBuffer|AllocateMemory|BindBufferMemory|MapMemory|UnmapMemory|CmdCopyBuffer|CmdBindVertexBuffers|CmdBindIndexBuffer|CmdDraw|QueueSubmit|QueuePresent|WaitForFences|DestroyBuffer|FreeMemory|DestroyInstance)'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
```

Inspect the arguments and results in `mesh.log`. Track the actual
buffer, memory and fence handles through these calls.

1. Find one 624-byte buffer with vertex and index usage. Expect one
   memory allocation bound to it. During that allocation's lifetime,
   expect no map or unmap of its memory. Find one `vkCmdCopyBuffer`
   from the staging buffer into the cube, 624 bytes at destination offset 0.
   The cube contains 24 vertices of 20 bytes and 36 four-byte indices.
   The driver may pad the allocation.
2. Check both `vkCmdDrawIndexed` calls with 36 indices and one instance.
   Both use that buffer for vertices at byte 0 and for unsigned 32-bit
   indices at byte 480. A draw of three vertices separates them.
   Follow the last indexed draw's bindings to the replacement. It uses a
   distinct 72-byte buffer with three indices at byte 60. Expect no new
   upload of the cube.
3. Find each successful frame submission and presentation. Match the
   submission fence to a successful wait before the corresponding
   buffer destruction and memory release. Check that each buffer and
   allocation are released once. Verify shutdown reaches
   `vkDestroyInstance`.

## Detect incorrect texture interpolation

In the disposable copy, add `noperspective` before `float2 uv : TEXCOORD0`
in the mesh vertex **output** and mesh fragment **input** only. Rebuild
the shaders. Run the same fixture in a fresh output folder. Expect
exit code 1 and green instead of red at (176, 152) in `cubes.bmp`.
Restore both shaders, rebuild, and check both images again.

## Check the example

Keep API dumping off for the [interactive example](../../examples/mesh.jai).
Save lossless client captures before and after resizing.

```powershell
.\build\mesh.exe > "$run\escape.log" 2>&1
if ($LASTEXITCODE) { throw 'Check escape.log' }
.\build\mesh.exe > "$run\close.log" 2>&1
if ($LASTEXITCODE) { throw 'Check close.log' }
```

At 640 by 360, look for three visible faces on each cube. Check
mint (74, 237, 220) on the left and peach (255, 151, 101) on the
right. The left front arrow points up and the right front arrow
points left. Press Escape. Resize the second window to 800 by 480,
inspect the arrows again, then close the window with its title bar.

| Client | Mint pixels | Peach pixels |
| --- | --- | --- |
| 640 × 360 | (247, 204), (167, 198), (214, 129) | (392, 204), (472, 198), (425, 129) |
| 800 × 480 | (303, 273), (196, 264), (259, 172) | (496, 273), (603, 264), (540, 172) |

Keep the revision, Windows build, display scale, device, driver, commands,
exit codes, logs and captures in the run folder. A missing capture,
validation result or fence leaves the check incomplete. Stop only
a process you started if it hangs. Close the PowerShell session to
clear layer settings.
