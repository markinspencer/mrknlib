# Verify mesh texture filtering on Windows

Follow the [R2 Vulkan checklist](release-2.md) and the
[Jacket, MSVC and renderer setup](../../README.md#build-the-standalone-consumer).
Use a Windows x64 desktop at 100% display scale. Run from a clean checkout
in a fresh PowerShell session. Keep the fixture visible until it closes.

## Capture the Vulkan scenes

```powershell
$stamp = Get-Date -Format yyyyMMdd-HHmmss
$run = (New-Item -ItemType Directory -Path "verification/runs/filtering-$stamp" -Force).FullName
$build = (New-Item -ItemType Directory -Path "build/filtering-$stamp" -Force).FullName
$vk = (New-Item -ItemType Directory "$build/vulkan").FullName
$capture = (New-Item -ItemType Directory "$run/vulkan").FullName
$trace = Join-Path $capture 'fixture.log'
powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend vulkan -OutputDirectory $vk
if ($LASTEXITCODE) { throw 'Vulkan shaders failed' }
jaic verification/fixtures/filtering.jai -import_dir modules -exe "$vk/filtering.exe"
if ($LASTEXITCODE) { throw 'Filtering fixture build failed' }
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
& "$vk/filtering.exe" $capture > $trace 2>&1
if ($LASTEXITCODE) { throw "Check $trace" }
python -B verification/filtering.py vulkan $capture --trace $trace
if ($LASTEXITCODE) { throw 'Filtering pixel or native trace check failed' }
```

Inspect the lossless captures as well as the
[pixel and native trace check](../filtering.py).
In `first.bmp`, the four unlit panels at row 55 show default nearest,
explicit nearest, linear and trilinear from left to right. The last
two panels apply half-strength ambient lighting. For the four unlit
panels, sample four pixels either side of center for exact texel
centers `(0, 16, 40)` and `(240, 16, 40)`. At the midpoint, expect
`(240, 16, 40)` for nearest and `(120, 16, 40)` for either smooth
mode. The late linear draw over the default panel loses the depth
tie. At row 90, inspect the instanced and culled panels. The culled
groups include offscreen inputs. In `alternate.bmp` the second and
third panels switch filters on the same texture. Their midpoint
colors swap.

The first and alternate frames each contain a pixel-art sprite using
a 2 by 2 source region on the same mipmapped texture, a sprite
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

```powershell
foreach ($mode in 'nearest', 'linear', 'trilinear') {
    $modeCapture = (New-Item -ItemType Directory "$capture/$mode").FullName
    & "$vk/filtering.exe" $modeCapture $mode > "$modeCapture/fixture.log" 2>&1
    if ($LASTEXITCODE) { throw "Check $modeCapture/fixture.log" }
}
python -B verification/filtering.py vulkan $capture --workloads
if ($LASTEXITCODE) { throw 'Standalone filtering scenes differ from the fixture' }
```

The comparison excludes the bottom-right 4 by 4 presentation marker
from the standalone captures and full fixture.
The marker identifies the presentation and differs with its frame order.

## Check levels, uploads, rejection and lifetime

The `levels.bmp` probes use horizontal footprints of 2, `sqrt(8)`
and 4 base texels per pixel, at level-space texel centers or a clamped
edge. Before capture the expected LODs are 1, 1.5 and 2.

| X at row 46 | Expected RGB | Meaning |
| --- | --- | --- |
| 28 | (120, 16, 52) | Level 1, one code value of tolerance. |
| 60 | (120, 24, 64) | Halfway between levels 1 and 2, three code values of tolerance for LOD rounding. |
| 92 | (120, 32, 76) | Level 2, one code value. |
| 124 | (24, 80, 10) | The first 2 by 1 texel of a 5 by 3 texture includes its last source row, one code value. |
| 156 | (114, 80, 50) | The 1 by 1 level includes the remaining three source columns, one code value. |
| 188 | (19, 83, 211) | A mip-enabled 1 by 1 clamps to its one texel, one code value. |
| 220 | (240, 16, 208) | Bilinear coordinates outside the image clamp to the bottom-left texel, one code value. |
| 252 and 280 | (120, 0, 120) and (0, 0, 240) | Target midpoint under linear and nearest, one and zero code values respectively. |
| 312 and 340 | (120, 16, 40) and (17, 24, 39) | Ordinary static texture with linear filtering, and unchanged background after a rejected draw with a stale target. |

The fixture expects zero handles for a padded source missing one byte.
Both complete source uploads must read back level zero byte for byte
after the caller overwrites its originals. A trilinear draw with an
ordinary static image or render target rejects the whole call,
including an empty lit group. Draw counts stay unchanged after
rejections. The queued target and odd image still draw after release.
The next frame waits for the submitted image work before destroying
the resources. Cancel a filtered frame, resize to 320 by 192, then
restart at 384 by 256. Inspect the resized and restarted captures.
The old mipmapped handle must be rejected after restart.

The single-level and seven-level 64 by 64 uploads use 16,384 and 21,844
staging bytes. The odd mip chain packs 60, 8 and 4 bytes in one upload.
Expect one image allocation per texture, plus alignment or tiling
padding reported by the driver. Each draw mode reuses the texture
without another upload. The first and alternate frames issue 20
and 19 native draws, and the level frame issues 11. Each workload,
resized and restarted capture needs two native draws including
the marker. Check synchronization and object lifetime validation across
both device lifetimes. Repeat the lifetime checks across overlapping
frames if #79 starts.

## Check an older shader package

Copy the Vulkan executable, SDL runtime and shaders to a disposable
package. Remove its two filtered fragments and filtering manifest.
The explicit nearest workload must still present. The linear workload
must exit with a diagnostic naming the missing fragment. Rebuild
into the same package and retry the linear workload.

```powershell
$older = (New-Item -ItemType Directory "$build/older").FullName
$recovery = (New-Item -ItemType Directory "$run/recovery").FullName
Copy-Item -LiteralPath "$vk/filtering.exe", "$vk/SDL3.dll", "$vk/shaders" -Destination $older -Recurse
foreach ($name in 'mesh.filtered.frag.spv', 'lit_mesh.filtered.frag.spv', 'filtering.sha256') {
    Remove-Item -LiteralPath "$older/shaders/$name"
}
& "$older/filtering.exe" $recovery nearest > "$recovery/nearest.log" 2>&1
if ($LASTEXITCODE) { throw 'Nearest draw failed without the filtering set' }
& "$older/filtering.exe" $recovery linear > "$recovery/missing.log" 2>&1
if ($LASTEXITCODE -ne 1 -or !(Select-String 'could not load.*mesh.filtered.frag.spv' "$recovery/missing.log")) {
    throw 'Expected missing fragment diagnostic'
}
powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend vulkan -OutputDirectory $older
if ($LASTEXITCODE) { throw 'Shader rebuild failed' }
& "$older/filtering.exe" $recovery linear > "$recovery/rebuilt.log" 2>&1
if ($LASTEXITCODE) { throw 'Rebuilt package failed' }
```

## Check Direct3D 12 compatibility

```powershell
$d3d = (New-Item -ItemType Directory "$build/d3d12").FullName
$d3dCapture = (New-Item -ItemType Directory "$run/d3d12").FullName
powershell.exe -NoProfile -File tools/build-shaders.ps1 -Backend d3d12 -OutputDirectory $d3d
if ($LASTEXITCODE) { throw 'Direct3D 12 shaders failed' }
jaic verification/fixtures/filtering.jai -import_dir modules -exe "$d3d/filtering.exe" - mrkn_backend=d3d12
if ($LASTEXITCODE) { throw 'Direct3D 12 fixture build failed' }
& "$d3d/filtering.exe" $d3dCapture > "$d3dCapture/fixture.log" 2>&1
if ($LASTEXITCODE) { throw "Check $d3dCapture/fixture.log" }
python -B verification/filtering.py d3d12 $d3dCapture
if ($LASTEXITCODE) { throw 'Direct3D 12 pixels differ from nearest reference' }
```

Expect exact default and explicit nearest panels, an immediate Vulkan
requirement for the smooth modes and mipmapped creation, and a
background-only region at the two rejected draws. Preserve hardware,
toolchain, traces and captures. Close the PowerShell session to clear
the Vulkan layer settings. [R2b](../../brain/Plans/Release-2b.md) tracks
smooth filtering on Direct3D 12 and separate cost comparisons.
