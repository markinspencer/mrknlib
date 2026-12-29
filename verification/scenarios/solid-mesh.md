# Verify solid mesh drawing on Windows

Use the [Jacket, SDL3 and Vulkan setup](../../README.md#build-the-standalone-consumer)
and the [Direct3D 12 debug layer](../../modules/mrknlib/renderers.md#direct3d-12).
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

$env:VK_INSTANCE_LAYERS = 'VK_LAYER_LUNARG_api_dump;VK_LAYER_KHRONOS_validation'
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
$env:MRKN_D3D12_DEBUG = '1'
& "$d3d/solid_mesh.exe" $d3d > "$d3d/fixture.log" 2>&1
if ($LASTEXITCODE) { throw 'Direct3D 12 fixture failed' }

$reference = (Get-FileHash "$vk/reference.bmp").Hash
foreach ($name in 'after-cancel','solid','culled') {
    if ((Get-FileHash "$vk/$name.bmp").Hash -ne $reference) { throw "Image differs at $name" }
}
foreach ($image in Get-ChildItem $vk -Filter *.bmp) {
    if ((Get-FileHash $image.FullName).Hash -ne (Get-FileHash "$d3d/$($image.Name)").Hash) { throw "The APIs differ at $($image.Name)" }
}
```

The [fixture](../fixtures/solid_mesh.jai) compares all 65,536 RGB pixels
in each scene with its expected colors. Look for blue at (64, 64), which
has a nearer depth than the green panel and wins a tie with the magenta panel
drawn before it. Green remains visible at (84, 64). Gold at (112, 64)
comes from triangles that cover a later mesh behind them. The reflected panel leaves (152, 64) at the background color.
The shortest scalar draw produces white at (192, 64).

Find three pairs of teal and purple panels. Across the 1,025-copy split,
teal wins at (210, 152), and purple remains visible at (220, 152).
The culled scene feeds twice as many inputs to each group, alternating
visible panels and offscreen copies. It also submits a fully culled group
and a valid empty array. Both scenes must have the same images and draw
counts on both renderers.

In `mixed.bmp`, find blue at (64, 64), teal at (128, 64) and gold at
(192, 64). The solid teal panel sits between two panels with their own
textures, which the fixture releases while the draws are queued.

Read the rejection diagnostics. A released or forged texture is an error,
including on a call without copies. An empty mesh and lists without memory or with a
negative length are refused too. The pixel at (128, 208) and the native counts
detect a draw that should have been refused.

## Check native draws and uploads

Read the API dump in `$vk/fixture.log`. On each of the first three
presentations, expect the following sequence of indexed instance counts.

```text
1,1,1,1,1,1,1023,1024,1024,1
```

One nonindexed draw of six vertices lies between indexed draw four
and five. The mixed frame submits three indexed draws. Each resized frame
and the restarted frame submits one. Check exact counts even when the
image matches.

```powershell
$counts = @()
$indexed = $false
$frame = 0
$expected = @('1,1,1,1,1,1,1023,1024,1024,1') * 3 + @('1,1,1') + @('1') * 3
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

Expect five uploads to distinct live image allocations. The first is the
explicit white reference. The first solid presentation attempt uploads the
second. The mixed frame's two textures are third and fourth. The restarted
renderer uploads the fifth. The culled, mixed and resized frames use the
same private image as the first solid frame.
The cancellation markers enclose the whole canceled frame, starting before
`begin_frame`. Between them, expect no new resource, draw, upload,
submission or presentation. Inspect `resized-0.bmp`
and `resized-1.bmp` at 320 by 192 for teal and gold. Inspect `restarted.bmp`
at 256 by 256 for blue.

Match each presentation to its own `vkQueueSubmit`. Match each image to its
descriptor pool, memory, upload fence and last draw submission. Expect successful waits before destroying each pool
and image and freeing its bound memory once. Verify synchronization and
object lifetime validation ran, with no warnings or errors, and both
devices reached `vkDestroyInstance`.

## Trace Direct3D 12 and recover from failures

The [probe script](../fixtures/solid_mesh.py) adds native events and
controlled faults to a disposable copy of `modules`. Launch each probe
in its own package.

```powershell
$python = 'verification/.venv/Scripts/python.exe'
$probes = @(
    @('trace', 'd3d12'),
    @('upload', 'd3d12', 'solid texture upload probe'), @('upload', 'vulkan', 'solid texture upload probe'),
    @('signal', 'd3d12', 'Signal probe'), @('deferred', 'd3d12', 'shutdown deferred'),
    @('missing', 'd3d12', 'could not load'), @('missing', 'vulkan', 'could not load')
)
foreach ($entry in $probes) {
    $probe, $backend = $entry[0..1]
    $arguments = @($entry | Select-Object -Skip 2)
    $package = (New-Item -ItemType Directory "$run/$probe-$backend").FullName
    & $python -B verification/fixtures/solid_mesh.py stage $probe "$package/modules"
    if ($LASTEXITCODE) { throw "Staging $probe failed" }
    jaic verification/fixtures/solid_mesh.jai -import_dir "$package/modules" -exe "$package/solid_mesh.exe" - mrkn_backend=$backend
    if ($LASTEXITCODE) { throw "Building $probe for $backend failed" }
    $shaders, $fragment = if ($backend -eq 'd3d12') { "$d3d/dxil", 'dxil/mesh.frag.dxil' } else { "$vk/shaders", 'shaders/mesh.frag.spv' }
    Copy-Item $shaders -Destination $package -Recurse
    if ($probe -eq 'missing') {
        $fragment = "$package/$fragment"
        Move-Item -LiteralPath $fragment -Destination "$fragment.held"
        $arguments += $fragment
    }
    & "$package/solid_mesh.exe" $package @arguments > "$package/fixture.log" 2>&1
    if ($LASTEXITCODE) { throw "The $probe probe failed on $backend" }
    if ($backend -eq 'd3d12') {
        & $python -B verification/fixtures/solid_mesh.py check $probe "$package/fixture.log"
        if ($LASTEXITCODE) { throw "The $probe trace is wrong" }
    }
}
```

The `trace` probe runs the full fixture. The check requires the same
instance counts and images in each frame as on Vulkan and five uploads.
It follows every command list through execution and completion on its own
device. Each presentation needs a newly executed frame. An empty,
unpresented or unfinished submission fails. The check then compares the
order of uploads, frames, rejected signals, shutdowns and markers with the
expected history, so a matching total cannot hide a missing or repeated step.

`stage` routes `CopyBufferRegion`, pipeline selection, vertex and index
bindings and draws through [wrappers](../fixtures/d3d12_calls.jai) that
print the native arguments. The check uses them to decide what each draw reads.

- The active pipeline declares the slots it reads. Each of them needs a
  buffer that is still allocated. Buffers at other slots do not count.
- An indexed draw takes its mesh vertices and its indices from the same
  mesh, each from the position where the upload wrote them. Other draws do
  not read a mesh.
- For each staged quad, the copy must use its command list and read the
  recorded range of the staging buffer into byte zero of that mesh. The
  check rejects a second copy or a write over a range still in use. A new
  index write before the copy replaces the earlier data. The draw uses every
  index, and each triangle has three different vertices.
- Bindings and draws belong to one command list. It must open, close and
  execute without an error, in that order.

Each private image uploads once, after the `BEGIN` marker of the first
frame that draws it. Earlier work can finish and release its resources
during the canceled frame. Anything new there fails.

Every resource and pipeline must finish its last use before release and end
with zero references. None may remain at shutdown. The debug layer must be active
and silent. Each shutdown must match the last fence signaled on its device.

The probe holds the GPU queue before each private upload until the
renderer blocks for it. A renderer that skips the wait resets commands
still in flight on every run, so the result does not depend on GPU speed.

Each other probe fails the first solid presentation. The failure consumes
its owner and submits no draws. The teal retry frame uses the same window
and one indexed draw. The check rejects a log from any other probe.

`END failed presentation` prints as soon as `end_frame` returns, before
the fixture reports the error or makes another call. Recovery after it is too
late for `upload` and `signal`. The check rejects an error reported
between the markers, because its log cannot show when the call returned.

- `missing` holds the mesh fragment shader back. The fixture restores it
  and retries with the same mesh. Expect one upload across both attempts.
- `upload` reports an error after the upload was accepted. The renderer
  waits for it, destroys the image and shuts down before `end_frame`
  returns. The retry rejects the stale mesh and creates a new mesh,
  renderer and image. Expect no rejected signal.
- `signal` rejects the first fence signal after the upload. The renderer
  signals again and shuts down before `end_frame` returns, then recovers
  like `upload`. Expect one rejected signal.
- `deferred` rejects two signals. The renderer keeps the image alive after
  `end_frame` returns. It signals again and shuts down when the window is
  next used. Expect two rejected signals.

Edit copies of the five Direct3D 12 logs to test the check itself.

```powershell
& $python -B verification/fixtures/solid_mesh_controls.py $run
if ($LASTEXITCODE) { throw 'The trace check misjudged a log' }
```

The [controls](../fixtures/solid_mesh_controls.py) drop, repeat and move
executions, presentations, uploads, signals, shutdowns and markers. Some
edits keep every total the same. Others remove or redirect mesh bindings,
start a draw past its first index, vertex or copy, destroy a pipeline before its
submission or never, break the command list or damage the index data and log lines.
Each edit starts from every valid history of its probe.

- The original log.
- An earlier frame retires during the canceled frame, a fence signal
  precedes its presentation, or both.
- Mesh bindings repeat, change order, share a call or fill slots that the
  pipeline ignores. A draw can also reuse the previous bindings.
- A frame uses another command list.
- The deferred recovery starts as soon as `end_frame` returns.

The check must accept each history and reject each edit. Expect every
result to start with `ok`. Each rejected log shows its reason.

On Vulkan, read the API dump for the `upload` and `missing` probes. Expect
zero draws on the failed presentation. After the upload fault, expect a
successful wait on its fence, then the destruction of the image and
descriptors, all before `END failed presentation`. Keep both device
lifetimes in the trace.

## Check the standalone example and preserve evidence

Build and run the [external scene](first-use.md#move-to-an-indexed-scene)
on both renderers. Inspect the mint square, the tiled square and the
textured instance group. The example supplies no white texture.

Keep revision, toolchain, Windows build, renderer, device, driver,
commands, images and validation logs. Clear the layer overrides by closing
the session. The [overlapping-frame follow-up](../../brain/Plans/Release-2.md#conditional-frame-overlap)
repeats lifetime checks if #79 starts. Full timing remains in
[R2b](../../brain/Plans/Release-2b.md).
