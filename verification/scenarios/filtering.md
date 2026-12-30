# Verify mesh texture filtering on Windows

Use the [R2 Vulkan checklist](release-2.md) for R2 and the
[Windows checklist](windows.md) for R2b. Follow the
[Jacket, SDL3 and Vulkan setup](../../README.md#build-the-standalone-consumer)
and enable the [Direct3D 12 debug layer](../../modules/mrknlib/renderers.md#direct3d-12).
Start from the repository root in a fresh PowerShell session with a connected
Windows x64 desktop at 100% scale. Leave each fixture visible until it closes.

## Capture the scenes

```powershell
$python = 'verification/.venv/Scripts/python.exe'
$run = (New-Item -ItemType Directory "build/filtering-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_LUNARG_api_dump;VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    $output = (New-Item -ItemType Directory "$run/$backend").FullName
    powershell.exe -NoProfile -File tools/build-project.ps1 -Source verification/fixtures/filtering.jai -Backend $backend -OutputDirectory $output
    if ($LASTEXITCODE) { throw "Fixture build failed for $backend" }
    & "$output/filtering.exe" $output > "$output/fixture.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $output/fixture.log" }
    foreach ($mode in 'nearest', 'linear', 'trilinear') {
        $scene = (New-Item -ItemType Directory "$output/$mode").FullName
        & "$output/filtering.exe" $scene $mode > "$scene/fixture.log" 2>&1
        if ($LASTEXITCODE) { throw "Check $scene/fixture.log" }
    }
    & $python -B verification/filtering.py $output --workloads
    if ($LASTEXITCODE) { throw "The $backend pixels differ from the declared oracle" }
}
```

Both renderers draw every scene of the [fixture](../fixtures/filtering.jai)
from the same source and must meet the same expected colors. Inspect the
captures from both renderers as well as the [oracle](../filtering.py) output.

In `first.bmp`, the four unlit panels at row 55 show default nearest,
explicit nearest, linear and trilinear from left to right. The last
two panels use the [shader for one sun](../../modules/mrknlib/lighting.md#a-shader-for-one-sun) at half strength. For the four unlit
panels, sample four pixels either side of center for exact texel
centers `(0, 16, 40)` and `(240, 16, 40)`. At the midpoint, expect
`(240, 16, 40)` for nearest and `(120, 16, 40)` for either smooth
mode. The late linear draw over the default panel loses the depth
tie. At row 90, inspect the instanced and culled panels. The culled
groups include offscreen inputs. In `alternate.bmp` the second and
third panels switch filters on the same texture. Their midpoint
colors swap.

The first and alternate frames each contain a pixel-art sprite using
a 2 by 2 source region on the same mipmapped texture with `.POINT`, a sprite
drawn from a render target and a built-in text overlay. Expect exact
edge and glyph pixels in the oracle. The magenta target mesh
sample at `(350, 55)` interpolates red and blue after writing the
target in the same frame.

Look at the receding checkerboard near row 154 in `first.bmp` and
`alternate.bmp`. Expect both red extremes under nearest, varying
interpolated red under bilinear filtering and a uniform red channel
of 120 under trilinear filtering. The single-mode files
`nearest.bmp`, `linear.bmp` and `trilinear.bmp` repeat the same
three-copy workload with the camera shifted from Z=0 to Z=1.
For #94, pass a single mode on the command line to run one recording
of that workload with the same texture and three transforms.
The comparison excludes the bottom-right 4 by 4 presentation marker
from the standalone captures and full fixture.
The marker identifies the presentation and differs with its frame order.

In `variants.bmp` every panel shrinks the checkerboard to four base texels
per pixel. The rows from 40 to 88 use one draw, an instanced group and a
culled group. The rows at 112 and 136 use one lit draw and a lit group. The columns from 40 to 240 switch
between nearest, trilinear, linear, trilinear, nearest and linear. Trilinear
takes a texture with smaller levels and the others take one without them, because
a mesh reads the levels that its texture has. [`meshes_3d`](meshes-3d.md) switches the
filter of one texture with levels. The sample point sits a quarter texel
from a texel center.

| Filter | Unlit RGB | Lit RGB | Meaning |
| --- | --- | --- | --- |
| Nearest | (0, 48, 88) | (0, 24, 44) | The texel that contains the point. |
| Linear | (60, 48, 82) | (30, 24, 41) | A quarter of the way to the neighboring texels at level zero. |
| Trilinear | (120, 48, 82) | (60, 24, 41) | Level two, where the red checks average out. |

Unlit nearest is exact and the rest allow one code value. A late nearest draw
right behind the trilinear panel at `(80, 40)` must not show. The
untextured mesh at `(300, 40)` keeps its tint and the trilinear draw after it
still reads level two. The reduced sprite at `(300, 88)` shows exact texels of a
texture without smaller levels.

## Check levels, uploads, rejection and lifetime

The `levels.bmp` probes use horizontal footprints of 2, `sqrt(8)`
and 4 base texels per pixel, at level-space texel centers or a clamped
edge. Before capture the expected LODs are 1, 1.5 and 2.

| Position | Expected RGB | Meaning |
| --- | --- | --- |
| (28, 46) | (120, 16, 52) | Level 1, one code value of tolerance. |
| (60, 46) | (120, 24, 64) | Halfway between levels 1 and 2, three code values of tolerance for LOD rounding. |
| (92, 46) | (120, 32, 76) | Level 2, one code value. |
| (124, 46) | (24, 80, 10) | The first 2 by 1 texel of a 5 by 3 texture includes its last source row, one code value. |
| (124, 78) | (204, 80, 90) | The second 2 by 1 texel includes the last source column, one code value. |
| (156, 46) | (114, 80, 50) | The 1 by 1 level includes the remaining three source columns, one code value. |
| (156, 78) | (114, 80, 50) | A footprint beyond the last level still reads the 1 by 1 level, one code value. |
| (188, 46) | (19, 83, 211) | A mip-enabled 1 by 1 clamps to its one texel, one code value. |
| (220, 46) | (240, 16, 208) | Bilinear coordinates outside the image clamp to the bottom-left texel, one code value. |
| (252, 46) and (280, 46) | (120, 0, 120) and (0, 0, 240) | Target midpoint under linear and nearest, one and zero code values respectively. |
| (312, 46) and (340, 46) | (120, 16, 40) and (17, 24, 39) | Ordinary static texture with linear filtering, and unchanged background after a rejected draw with a stale target. |

The fixture expects zero handles for an image missing one byte, one with three
levels but only the pixels of the first, a zero or negative dimension and a width
beyond the device limit. None of them may create a native image or buffer. Both complete source uploads must read back level
zero byte for byte after the caller overwrites its originals. The queued target and odd image still draw after release.
The next frame waits for the submitted image work before destroying
the resources. A cancelled frame queues a mipmapped texture that is released
before the cancellation. The fixture then resizes to 320 by 192 and
restarts at 384 by 256. Inspect the resized and restarted captures.
The old mipmapped handle must be rejected after restart.

Each draw mode reuses the texture without another upload. The first frame
that draws with the shader also uploads the renderer's own white texture. The first,
alternate, variant and level frames issue 20, 19, 35 and 13 native draws.
Each workload, resized and restarted capture needs two native draws
including the marker. Repeat the lifetime checks across overlapping
frames if #79 starts.

## Trace native work and recover from a failed upload

The [trace check](../fixtures/filtering_trace.py) compares both renderers with
one expected history of uploads, sampled levels, draws and shutdowns. It
follows allocations, submissions and waits with the
[trace readers](../fixtures/trace_readers.py).
Keep the API dump layer first so its buffer handles match the ones the
fixture sees before validation translates them. The reader reports validation
errors before checking the history. It replays pipelines, descriptors and
bindings and looks up what is in effect
at every draw. The [contract](#know-what-each-check-proves) states its limits.
`stage` copies `modules` to a disposable folder and prints a digest of every
level as the upload stages it. The [last section](#test-the-checks) judges
the `base` run.

```powershell
foreach ($probe in 'trace', 'upload', 'signal', 'base') {
    $modules = "$run/$probe-modules"
    & $python -B verification/fixtures/filtering_trace.py stage $probe $modules
    if ($LASTEXITCODE) { throw "Staging $probe failed" }
    $history, $arguments, $recovery = switch ($probe) {
        'upload' { 'upload', @('upload', 'mip upload probe'), @('--recovery', 'upload') }
        'signal' { 'signal', @('upload', 'Signal probe'), @('--recovery', 'upload') }
        default { 'frames', @(), @() }
    }
    $backends = if ($probe -eq 'signal') { , 'd3d12' } else { 'vulkan', 'd3d12' }
    foreach ($backend in $backends) {
        $package = (New-Item -ItemType Directory "$run/$probe-$backend").FullName
        jaic verification/fixtures/filtering.jai -import_dir $modules -exe "$package/filtering.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "Building $probe for $backend failed" }
        $shaders = if ($backend -eq 'vulkan') { 'shaders' } else { 'dxil' }
        Copy-Item "$run/$backend/$shaders", "$run/$backend/*.dll" -Destination $package -Recurse
        & "$package/filtering.exe" $package @arguments > "$package/fixture.log" 2> "$package/errors.log"
        Get-Content -LiteralPath "$package/errors.log" | Out-File -FilePath "$package/fixture.log" -Append
        if ($LASTEXITCODE) { throw "Check $package/fixture.log" }
        if ($probe -eq 'base') { continue }
        & $python -B verification/fixtures/filtering_trace.py check $backend $history "$package/fixture.log"
        if ($LASTEXITCODE) { throw "The $backend $probe trace is wrong" }
        & $python -B verification/filtering.py $package @recovery
        if ($LASTEXITCODE) { throw "The $backend $probe pixels are wrong" }
    }
}
```

- Every level must hold the texels of a separate Python reduction of the
  source and must be copied from the place where it was written. The format that
  the image was created with gives the size of a texel. The image receives each
  of its levels once, in any order, before the commands execute.
  A staging buffer may be written again after its copy completed, not before.
- Each copy must cover its whole level. The check derives the size of a level
  from the size that the image was created with. A draw cannot prove this. A
  1 by 1 texture in a 2 by 1 image draws the right color, because the sample
  clamps to the left texel.
- Each copy must use the row pitch that the rows were written with. On Vulkan
  a row length of zero means the width of the level. The pitch of a level with
  one row moves no texel. That level may be written or copied with any pitch
  that holds the row and, on Direct3D 12, is a multiple of 256 bytes.
- On Vulkan the image height of a copy or readback must be zero or at least
  the number of rows it moves. A larger height moves no other texel, because
  every image has one slice.
- On Vulkan every image must have one slice and one layer. The check reads
  `vkCmdCopyBufferToImage`, `vkCmdCopyImageToBuffer` and the mesh uploads
  in `vkCmdCopyBuffer`. Direct3D 12 reports `CopyTextureRegion` for textures
  and `CopyBufferRegion` for staged meshes. The staging script rejects other
  copy or resolve commands in the main module or texture code.
- Each fixture mesh fits in one staging range. At the index write the trace
  records the mesh, the staging buffer and the range ending with those indices.
  The native copy must match the command list, both buffers, both offsets and
  the full byte count before the draw. Overlapping writes must wait for the
  copy to complete. These fixtures do not check split copies or vertex values.
- A nearest or linear draw may read only level zero. A trilinear draw must
  read all seven levels of the checkerboard, all three of the 5 by 3 texture
  and the only level of the 1 by 1 texture.
- Each sprite must read level zero of its own texture, which is the
  checkerboard, the render target or the font. On both renderers an unlit
  nearest draw or a point sprite can keep a view of more levels because its
  shader loads level zero. A sprite whose
  own filter reads smaller levels is checked by its [pictures](texture-images.md#filter-and-wrap).
- A pipeline may draw only one of five kinds, which are plain rectangles,
  sprites, unlit nearest meshes, unlit smooth meshes and meshes with their own
  shader. A marker, sprite or mesh drawn by the pipeline of another kind fails.
- A draw reads the descriptors in effect when it executes. A binding may stay
  from an earlier draw, arrive in several calls in any order or be replaced
  before it is used. A Vulkan binding counts only for graphics, and only while
  its layout is compatible with the layout of the pipeline. A smooth draw and
  every draw with its own shader need a sampler. On Direct3D 12 a new descriptor
  heap clears the table.
- A readback copies level zero to the start of a buffer that has room for its
  rows and the padding between them. The buffer may be larger. An upload buffer
  must have exactly the size of its staged levels. On Vulkan the check also
  reads the layout of the readback. The Direct3D 12 trace does not print it, so
  there only the fixture's byte comparison catches a wrong pitch.
- A texture view must start at level zero and show only levels that the image
  has. A draw cannot use the view of a released texture. A Vulkan descriptor
  set or a Direct3D 12 descriptor cannot be written while a recorded draw that
  binds or reads it is unfinished. Other descriptors can. On Direct3D 12 a
  descriptor may also be written after its draw was recorded and before the
  draw executes.
- On both renderers a smooth draw must filter linearly, repeat the render
  target or clamp the other textures to the edge, and leave the level of
  detail bias at zero. One pipeline serves every filter of a mesh with its own
  shader, so its nearest draws must bind a sampler that does not blend. A sampler that reads several levels must blend them.
  Its maximum level must reach the last level of the view. A limit of 5.5 on seven
  levels would always mix level five into the smallest one.
- Every resource must finish its last use before release, and none may remain
  at shutdown. This covers images, buffers and pipelines on both renderers, the
  heap for texture descriptors on Direct3D 12, and memory, views, samplers,
  descriptor pools and sets and framebuffers on Vulkan. After the wait they may
  go in any order, except that an image or buffer goes before its memory. A
  wait on several fences for any one of them completes none.
- Vulkan layouts need no wait. A set layout must outlive the last write to its
  sets. A pipeline layout must outlive the recording of every command buffer
  that binds sets or pushes constants through it. None may remain at shutdown.
- A Vulkan call that returns an error has no effect. What it should have
  created, bound or allocated cannot be used. A presentation may return
  `VK_SUBOPTIMAL_KHR`, because the frame still reaches the window.

The check prints the texel, staging and image sizes of each upload. Direct3D
12 aligns staged rows to 256 bytes and levels to 512 bytes. Vulkan packs
them. The driver chooses the image size and its padding. The check requires
only that an image has room for all its texels.

| Upload | Texel bytes | Vulkan staging bytes | Direct3D 12 staging bytes |
| --- | --- | --- | --- |
| 64 by 64, one level | 16,384 | 16,384 | 16,384 |
| 64 by 64, seven levels | 21,844 | 21,844 | 32,260 |
| 5 by 3, three levels | 72 | 72 | 1,540 |
| 1 by 1, one level | 4 | 4 | 4 |
| Font, 128 by 128 with one byte per texel | 16,384 | 16,384 | 32,640 |

On Vulkan, each image and buffer must also fit into its memory allocation at
the offset and alignment that the driver asks for, without overlapping
another. Memory must be mapped where its buffer starts, so that the levels are
written to the bytes that the copy reads. The trace names the pointer that
`vkMapMemory` filled, not the address in it. The check cannot read a write
through any other pointer. Vulkan also allows one mapping to serve several
buffers. A renderer that does so needs an extension of the check.

The check follows the memory through the last use of an upload, draw or
readback. It reports two different faults in the release order.

- `released MEMORY ... before its last use completed` means that the GPU may
  still read or write the memory.
- `the renderer freed memory before it destroyed ...` means that no work was
  pending, but the order differs from this project's rule. The renderer waits,
  destroys the image or buffer and then frees its memory. Vulkan itself allows
  an application to free the memory first.

On Direct3D 12 the debug layer must be active. It may print warning 820 once
in a run of the full fixture, with the full text that the check expects, and
never in a recovery run. The warning is a performance hint about clearing a
render target that was created without a clear color. A run without it is just
as valid. The check accepts no other message. On Vulkan, core, synchronization
and object lifetime validation must be active and silent.

The `upload` probe reports an error for the first mipmapped upload after its
staging buffer was created. On Vulkan the memory of that buffer is already
bound and mapped. No level may be written or copied. The buffer and the image
must both be released before the next call creates its own. Either may go
first. On Vulkan each must still be destroyed before its own memory is freed.
The probe does not make a native allocation fail. The `signal` probe fails the
fence signal after the first mipmapped copy on Direct3D 12. The renderer waits
for the copy, releases everything and shuts down, and the next upload starts
it again. Inspect `recovered.bmp` for both.

The `base` probe swaps the levels that a draw can read. It gives trilinear
draws only level zero.

## Know what each check proves

A trace pass and a pixel pass prove different things. Both are required.

| Requirement | The trace check proves | Pixels, bytes and validation prove |
| --- | --- | --- |
| Pixels | Nothing about color. | The colors at the sampled points, the glyph edges, the marker color that ends each capture, and level zero of both read back uploads. |
| Depth | Nothing. It reads no depth state. | The late draws that lose the depth tie in `first.bmp` and `variants.bmp`. |
| Sampler isolation | For each draw, the texture and the levels that its descriptors allow. Both renderers check the active sampler's filter, address mode and level limits. No pipeline serves two kinds of draw. | Which filter the shader applies. Each panel, floor and level probe has its own expected color. |
| Native work | The order, vertex or index count and instance count of every draw, and one mesh buffer behind the vertices and indices of a mesh. The texels, placement and coverage of every mesh texture level. | That the draws reach the right place with the right tint, light and transform. On Direct3D 12, the row pitch of a readback. |
| Lifetime | The release rules above for the objects that they name, no leak of these at shutdown, and the cleanup of a failed upload before the retry. | The validation or debug layer reports image layout, synchronization and object errors. It must be active and silent. |

A renderer that switches from nearest to linear fails the trace check if a
pipeline then serves both kinds. A linear draw and a nearest draw can both read
only level zero, so the levels alone cannot tell them apart. The nearest panels
and floors must therefore match exactly in the captures.

On both renderers the trace leaves these questions open.

- Which shader a pipeline uses. The trace check accepts a pipeline built with
  the wrong shader and another pipeline of the same kind. It can also accept
  two kinds that exchange all of their pipelines. Only pixels show these.
  Vulkan prints the size of a shader but not its code, and the smooth mesh
  shader and the sprite shader have the same size.
- Shader constants, vertex offsets, index types, the instance data that a draw
  reads, image and view formats beyond the size of a texel, and whether the
  target was drawn before it was read.
- The texels of the font. The Python reduction covers only the mesh textures.
  The check knows the font as the only upload of 128 by 128 texels with one byte each
  and still requires its one level, its staging layout and the text draw that reads it.
  The captures here sample only the edge of one glyph, and the
  [default font check](default-font.md) compares two whole glyphs.

The Direct3D 12 trace also does not print these.

- Root signatures and root constants. The trace follows the dynamic sampler
  table used by smooth mesh draws, and the first texture and sampler of a draw
  with its own shader.
- The array size of an image, the footprint of a readback, a `CopyTextureRegion`
  call that is no upload or readback, and render target and depth bindings. The
  byte comparison catches a wrong readback. Pixels catch a copy that changes
  what a draw reads. An image with unused layers would pass.
- The heap that a descriptor was written to. The check rejects a write while no
  heap exists. While only one exists, it also rejects writes to more slots than
  that heap has. While two exist, it counts a write for both, so it accepts a
  draw through the heap that lacks the descriptor. The debug layer reports a
  table that lies outside the bound heap. Pixels show a draw that reads an empty
  slot of the bound heap. Any other descriptor in a wrong place passes if no
  draw reads it.
- The heaps for render target and depth descriptors. A leaked heap keeps a
  reference to the device, and the check requires none at shutdown. Commands
  copy these descriptors when they are recorded. The debug layer reports a
  heap that is released before that.
- The name of a released object. A second release of a dead object looks like
  the release of an object that the check does not follow.

On Vulkan the check follows swapchain images only until their swapchain is
destroyed. It does not check that work on them has completed. The renderer
destroys their framebuffers and views first, and the check requires those to
outlive the work. The check expects a different handle value for every live
object, which Vulkan does not promise. The value may return after its object
was destroyed. The check recognizes only `vkWaitForFences`, `vkQueueWaitIdle`
and `vkDeviceWaitIdle` as the end of work. It refuses `vkBindImageMemory2`,
`vkBindBufferMemory2`, `vkMapMemory2`, descriptor copies, arrays, templates and
pushes, immutable samplers, `vkCmdBindDescriptorSets2`, dynamic rendering and a
draw whose sets hold several textures or samplers.

This check follows the calls of the current renderer. A rejection after a
renderer change is a reason to investigate and may mean that the check needs an
extension. `the trace check cannot read` always means that, not that the
renderer is wrong. The same is true when a renderer selects the filter of
unlit meshes inside one pipeline.

## Exercise shader package failure

Run each fault in its own package, built from the traced modules above.

```powershell
foreach ($backend in 'vulkan', 'd3d12') {
    $folder, $type = if ($backend -eq 'vulkan') { 'shaders', 'spv' } else { 'dxil', 'dxil' }
    $mesh, $manifest = "mesh.filtered.frag.$type", 'filtering.sha256'
    $faults = @(
        @('mesh-missing', $mesh, '', "could not load {0}$mesh"),
        @('mesh-replaced', $mesh, "mesh.frag.$type", "{0}$mesh does not match {0}$manifest"),
        @('manifest-missing', $manifest, '', "missing or invalid {0}$manifest for {0}$mesh")
    )
    foreach ($fault in $faults) {
        $name, $file, $replacement, $diagnostic = $fault
        $package = (New-Item -ItemType Directory "$run/$name-$backend").FullName
        Copy-Item "$run/trace-$backend/*" -Destination $package -Recurse -Exclude *.bmp, *.log
        $target = "$package\$folder\$file"
        Move-Item -LiteralPath $target "$target.held"
        if ($replacement) { Copy-Item "$package\$folder\$replacement" $target }
        & "$package/filtering.exe" $package package ($diagnostic -f "$package\$folder/") $target > "$package/fixture.log" 2> "$package/errors.log"
        Get-Content -LiteralPath "$package/errors.log" | Out-File -FilePath "$package/fixture.log" -Append
        if ($LASTEXITCODE) { throw "Check $package/fixture.log" }
        & $python -B verification/fixtures/filtering_trace.py check $backend package "$package/fixture.log"
        if ($LASTEXITCODE) { throw "The $name trace is wrong on $backend" }
        & $python -B verification/filtering.py $package --recovery package
        if ($LASTEXITCODE) { throw "The $name pixels are wrong on $backend" }
    }
    $older = (New-Item -ItemType Directory "$run/older-$backend").FullName
    Copy-Item "$run/trace-$backend/*" -Destination $older -Recurse -Exclude *.bmp, *.log
    foreach ($file in $mesh, $manifest) { Remove-Item -LiteralPath "$older/$folder/$file" }
    & "$older/filtering.exe" $older nearest > "$older/nearest.log" 2>&1
    if ($LASTEXITCODE) { throw "Nearest drawing failed without the smooth shaders on $backend" }
    & "$older/filtering.exe" $older linear > "$older/missing.log" 2>&1
    if ($LASTEXITCODE -ne 1 -or !(Select-String "could not load.*$mesh" "$older/missing.log")) { throw "Check $older/missing.log" }
    powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend $backend -OutputDirectory $older
    if ($LASTEXITCODE) { throw "Shader rebuild failed for $backend" }
    & "$older/filtering.exe" $older linear > "$older/rebuilt.log" 2>&1
    if ($LASTEXITCODE) { throw "Smooth drawing failed after the rebuild on $backend" }
}
```

A nearest frame must present first. The first smooth presentation must name
the faulty file and submit no draws. The fixture then draws another nearest
frame, restores the file and draws the smooth meshes in the same window. All
three captures must exist. Inspect `nearest-only.bmp`, `nearest-again.bmp`
and `recovered.bmp`. The failed frame also holds two copies with a shader at
(200, 90) and (256, 90). The nearest frame after it draws its own two at (88, 90)
and (144, 90), so copies left over from the failed frame would show in the wrong
place. The older package has neither of the two smooth files. It
must still draw the nearest scene, and the linear scene after a rebuild.

## Test the checks

Judge the `base` run and edited copies of the traces and captures above.

```powershell
& $python -B verification/fixtures/filtering_controls.py $run
if ($LASTEXITCODE) { throw 'A check misjudged an input' }
```

The [controls](../fixtures/filtering_controls.py) give a specific reason for
every input that a check must reject. A rejection for another reason is a
failure, and so is a check that cannot read its input. The controls stop if the
trace check does not accept the unedited log that the edits start from.

- For `base`, expect the wrong level count in the first frame and a wrong
  trilinear strip at (312, 154).
- Mesh controls drop, repeat, move, shorten and redirect copies. They also
  overlap pending ranges and overwrite one before its fence completes.
  Shortening both the mesh and its draw must reach `expected six indices`.
- Broken traces change view ranges, samplers, sprite textures, image and buffer
  sizes, texel formats, levels, written and copied layouts, memory requirements, bound and
  mapped offsets, release order, waits, work and cleanup in the failed upload,
  warning 820 and the debug layer. Some also drop or repeat a copy, write a
  staging buffer before its copy completed or write through an unknown pointer.
- Other broken traces give a marker, sprite or mesh the pipeline of another
  kind, leave a smooth draw without a sampler, let a draw with its own shader
  keep the texture or sampler of the one before, bind for compute or through an
  incompatible layout, and write a descriptor while it is in use, before its
  heap exists, beyond the size of the heap or never. They also destroy objects
  before their draw, submission, frame or wait, or leak them. One early release is a depth
  image with the handle of a destroyed swapchain image.
- `stage` must refuse a copy of the Direct3D 12 module that calls
  `CopyBufferRegion` or `CopyResource`.
- Broken captures lack a frame of the package run or show the wrong filter.
- Valid near misses include other driver padding, an aligned offset, two
  resources side by side in one allocation, a view of all remaining levels,
  memory freed later than its image, unused bindings, an explicit row length
  equal to the width, a longer pitch for a level of one row where it is written,
  copied or both, a larger image height or readback buffer, the other release
  order after the failed upload, a repeated memory query, separate waits for
  each fence and a wait for any fence before a wait for all of them. Others copy
  the levels in reverse, write and copy an idle staging buffer again, give a
  texture the handle of a destroyed swapchain image, print a zero as `0.0` or
  return `VK_SUBOPTIMAL_KHR` for the last frame before a resize.
- Further near misses split a Vulkan binding in either order, keep a compatible
  one, add a compute binding, share one layout between pipelines, write two
  descriptors in one call, record an upload in the frame that reads it, retry a
  failed allocation, free a set, reset a pool, wait for an idle device or
  destroy layouts, samplers, views and pipelines last. On Direct3D 12 they write
  a descriptor late, write an unused one early, use a larger heap or fill it
  before they release the old one.

The edits do not need a run with warning 820, image padding, repeated memory
queries, a certain grouping of fence waits or a certain order of descriptor
writes and bindings.

Expect every result to start with `ok`, followed by the reason for each
rejected input.

Preserve hardware, toolchain, traces and captures. Close the PowerShell
session to clear the diagnostic settings. [R2b](../../brain/Plans/Release-2b.md)
tracks separate cost comparisons.
