# Verify mesh instances on Windows

Use the [3D comparison](geometry.md) to run the same fixture on both
renderers. The commands below show the Vulkan checks.

Use a connected Windows x64 desktop at 100% scale. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Start in the root of a disposable checkout in a fresh PowerShell session.

## Capture the mixed frame

Leave the [fixture](../fixtures/instances.jai) visible until it closes.
Record the revision, OS, device, driver, tools, and commands.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/instances.jai -import_dir modules -exe build/instances.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-32/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'mixed.log'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
.\build\instances.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^ready|^Vulkan |^Rejected|^Reused|pixels matched|^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
Select-String -LiteralPath $log -Pattern '^vkCmdDraw|^\s+(indexCount|vertexCount|instanceCount):'
```

Expect `ready`, a Vulkan device, eight draws, all 98,304 pixels
matched and `PASS Vulkan mesh instances`. Confirm synchronization
and object lifetime validation. Investigate every warning or error.
Check that the trace reaches `vkDestroyInstance`.

Read the eight draws in order. Each indexed draw uses six indices
and the same quad. The second bulk call crosses the renderer's
current 1,024-instance boundary.

| Draw | Geometry | Instance count |
| ---: | --- | ---: |
| 1 | Left mesh | 1 |
| 2 | Overlapping panels | 5 |
| 3 | Triangle with three vertices | 1 |
| 4 and 5 | Split panels | 1,024 then 1 |
| 6 | Right mesh | 1 |
| 7 | Mesh with a render target as its texture | 1 |
| 8 | 2D rectangle with six vertices | 1 |

## Check depth and order

Inspect `mixed.bmp` from the top left, starting at zero. The
[capture helper](../fixtures/capture/module.jai) compares every RGB
channel exactly. Both views look down negative Z with a 90-degree
vertical field. One world unit at distance 128 spans one pixel.

| Pixel | Expected RGB | Reason |
| --- | --- | --- |
| (96, 96) | 56, 120, 248 | The left mesh at distance 96 covers the orange panel at 112. |
| (64, 112) | 96, 224, 128 | The green panel at distance 64 covers the left mesh. |
| (168, 160) | 251, 146, 60 | Orange covers magenta at 128 and the triangle at 120, both drawn later. |
| (224, 160) | 252, 216, 72 | The triangle covers the teal panel at 128. |
| (240, 80) | 45, 212, 191 | Teal covers purple at 144, across the split. |
| (320, 96) | 169, 96, 224 | The last instance extends beyond teal and hides the farther gray mesh. |
| (344, 96) | 88, 96, 112 | The right mesh remains visible at its edge. |
| (288, 116) | 60, 180, 246 | The second view shows a stamp at distance 16 in front of the first view. It samples the translucent target as straight RGB. |
| (288, 128) | 255, 255, 255 | The 2D rectangle covers both views. |

The second camera moves 16 units right. At distance 16, the target
spans columns 272 through 319 and rows 112 through 143 before the
overlay. The background is (17, 24, 39). Expect no magenta. The
reflected quad faces away, and the collapsed quad covers no pixels.

## Check rejection and ownership

Check the `Rejected` lines. A missing 3D view, an uninitialized target,
null data with a positive count and a negative count must each fail.
An empty array with valid handles in a view must succeed without a draw.

In four calls the first 1,024 instances are valid. The last has a
translucent tint, NaN, infinity, or finite values beyond the projected
range. Each call must fail without changing the queued panels. A partial
submission would expose magenta at (176, 8) or add draws to the trace.

The fixture overwrites the first input and reuses temporary storage
before presentation. It releases the uploaded texture, mesh, and
target while the frame still needs them. Further uses of the released
texture and mesh must fail. Both views must still match.

## Challenge the image checks

In the disposable fixture, swap `split[1023]` and `split[1024]` just
before the successful call with `split`. Rebuild and rerun in a new
output folder. Expect exit 1 and purple instead of teal at (240, 80).
Restore the fixture. Remove only `split[0] = split[1];` and repeat.
Expect exit 1 and magenta at (176, 8). Restore, rebuild and confirm the
original image again.

Keep the logs and captures locally. Stop only a fixture you started if it
hangs. Close the session to clear layer overrides. Run the
[benchmark](benchmark.md) separately for counts, images, and timings at
each scene size.
