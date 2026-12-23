# Verify solid mesh drawing on Windows

Use the [R2 Vulkan checklist](release-2.md) and the
[Jacket, SDL3 and Vulkan setup](../../README.md#build-the-standalone-consumer).
Use a connected Windows x64 desktop at 100% scale. Start from the
repository root in a fresh PowerShell session. Leave the fixture
visible until it closes.

## Compare solid and textured meshes

```powershell
$run = (New-Item -ItemType Directory "verification/runs/issue-81/$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$vk = (New-Item -ItemType Directory "$run/vulkan").FullName
powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend vulkan -OutputDirectory $vk
if ($LASTEXITCODE) { throw 'Vulkan shaders failed' }
jaic verification/fixtures/solid_mesh.jai -import_dir modules -exe "$vk/solid_mesh.exe"
if ($LASTEXITCODE) { throw 'Vulkan fixture build failed' }

$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
& "$vk/solid_mesh.exe" $vk > "$vk/fixture.log" 2>&1
if ($LASTEXITCODE) { throw 'Vulkan fixture failed' }

$d3d = (New-Item -ItemType Directory "$run/d3d12").FullName
powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend d3d12 -OutputDirectory $d3d
if ($LASTEXITCODE) { throw 'Direct3D 12 shaders failed' }
jaic verification/fixtures/solid_mesh.jai -import_dir modules -exe "$d3d/solid_mesh.exe" - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Direct3D 12 fixture build failed' }
& "$d3d/solid_mesh.exe" $d3d > "$d3d/fixture.log" 2>&1
if ($LASTEXITCODE) { throw 'Direct3D 12 fixture failed' }

$reference = (Get-FileHash "$vk/reference.bmp").Hash
foreach ($path in "$vk/after-cancel.bmp","$vk/solid.bmp","$vk/culled.bmp","$d3d/reference.bmp") {
    if ((Get-FileHash $path).Hash -ne $reference) { throw "Image differs at $path" }
}
```

The [fixture](../fixtures/solid_mesh.jai) compares all 65,536 RGB pixels
in each scene with its expected colors. Look for blue at (64, 64), which
has a nearer depth than the green panel and wins a tie with the later
magenta panel. Green remains visible at (84, 64). Gold at (112, 64)
comes from triangles that keep their color against a mesh at the same
depth. The reflected panel leaves (152, 64) at the background color.
The shortest scalar draw produces white at (192, 64).

Find three pairs of teal and purple panels. Across the 1,025-copy split,
teal wins at (210, 152), and purple remains visible at (220, 152).
The culled scene feeds twice as many inputs to each group, alternating
visible panels and offscreen copies. It also submits a fully culled group
and a valid empty array. Both scenes must have the same images and draw
counts. Direct3D 12 checks the same textured output and shows three
explicit omission errors in a separate background-only frame.

Read the rejection diagnostics on Vulkan. A default, released or forged
texture is an error, including on an empty call. The final instance of
a 1,025-copy array is translucent and outside the view. Both instance
forms reject it before submitting any of the preceding magenta copies.
The pixel at (128, 208) and the native counts detect a partial draw.

## Check native draws and uploads

Read the API dump in `$vk/fixture.log`. On each of the first three
presentations, expect the following sequence of indexed instance counts.

```text
1,1,1,1,1,1,1023,1024,1024,1
```

One nonindexed draw of six vertices lies between indexed draw four
and five. Each resized frame and the restarted frame submits one
indexed draw. Check exact counts even when the image matches.

```powershell
$counts = @()
$indexed = $false
$frame = 0
$expected = @('1,1,1,1,1,1,1023,1024,1024,1') * 3 + @('1') * 3
foreach ($line in Get-Content "$vk/fixture.log") {
    if ($line -match '^\s+indexCount:.* = 6$') {
        $indexed = $true
    }
    if ($line -match '^\s+instanceCount:.* = (\d+)$' -and $indexed) {
        $counts += $Matches[1]
        $indexed = $false
    }
    if ($line -match '^vkQueuePresentKHR\(') {
        if (($counts -join ',') -ne $expected[$frame]) { throw "Wrong instance counts on frame $frame" }
        $counts = @()
        $frame++
    }
}
if ($frame -ne $expected.Count -or $counts.Count) { throw 'Incomplete trace' }

Select-String -Path "$vk/fixture.log" -Pattern '^BEGIN|^END|^vk(CmdCopyBufferToImage|QueueSubmit|WaitForFences|BindImageMemory|CreateDescriptorPool|DestroyDescriptorPool|DestroyImage\(|FreeMemory|DestroyInstance)|VUID|SYNC-HAZARD'
```

Expect three uploads to distinct live image allocations. The first is the
explicit white reference. The first solid presentation attempt uploads the
second. The restarted renderer uploads the third. The culled frame and
both resized frames use the same private image as the first solid frame.
Cancellation records neither a draw nor an upload. Inspect `resized-0.bmp`
and `resized-1.bmp` at 320 by 192 for teal and gold. Inspect `restarted.bmp`
at 256 by 256 for blue.

Match each image to its descriptor pool, memory, upload fence and last
draw submission. Expect successful waits before destroying each pool
and image and freeing its bound memory once. Verify synchronization and
object lifetime validation ran, with no warnings or errors, and both
devices reached `vkDestroyInstance`.

## Exercise presentation failure and recovery

Use a disposable Vulkan package. Move the mesh fragment out of its expected
path and launch the fixture in recovery mode.

```powershell
$missing = (New-Item -ItemType Directory "$run/missing-shader").FullName
Copy-Item "$vk/solid_mesh.exe","$vk/shaders" -Destination $missing -Recurse
$fragment = Join-Path $missing 'shaders/mesh.frag.spv'
Move-Item -LiteralPath $fragment -Destination "$fragment.held"
& "$missing/solid_mesh.exe" $missing 'could not load' $fragment > "$missing/fixture.log" 2>&1
if ($LASTEXITCODE) { throw 'Missing shader recovery failed' }
```

The failed presentation reports the missing shader and consumes its owner
with zero native draws. The fixture restores the shader and uses the same
mesh in the same window. The teal retry frame needs one indexed draw.
The trace has one upload across both attempts.

To exercise failure with the upload still in flight, copy `modules` into
another disposable folder. In its
[Vulkan module](../../modules/mrknlib/vulkan/module.jai), add a file-private
`solid_texture_fault_fired: bool;` next to `renderer`. Insert the following
immediately after the white image's `transfer_texture` call in
`prepare_solid_texture`.

```jai
if !error && !solid_texture_fault_fired {
    solid_texture_fault_fired = true;
    return failure("solid texture upload probe", .ERROR_OUT_OF_DEVICE_MEMORY);
}
```

Build the fixture with `-import_dir` pointing to the disposable modules
and put the executable beside a copy of the Vulkan shaders. Pass the
output folder and `'solid texture upload probe'` as arguments. Expect zero
draws on the failed presentation, a successful wait on the accepted
upload fence and destruction of its image and descriptors. The retry
creates a new mesh and renderer, rejects the stale mesh and displays the
teal frame using one draw. Keep the upload failure trace with both device
lifetimes.

## Check the standalone example and preserve evidence

Build and run the [external scene](first-use.md#move-to-an-indexed-scene)
on both renderers. Inspect the mint square, the tiled square and the
textured instance group. On Vulkan the example omits the white pixel
allocation, handle and release. The Direct3D 12 path still supplies its
white texture explicitly.

Keep revision, toolchain, Windows build, renderer, device, driver,
commands, images and validation logs. Clear the layer overrides by closing
the session. The [overlapping-frame follow-up](../../brain/Plans/Release-2.md#conditional-frame-overlap)
repeats lifetime checks if #79 starts. Dual-backend solid support
and full timing remain in [R2b](../../brain/Plans/Release-2b.md).
