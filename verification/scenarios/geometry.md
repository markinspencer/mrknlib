# Compare 3D drawing on Windows

Use a clean copy on one Windows x64 desktop at 100% scale. Follow the
[graphics setup](../../README.md#set-up-window-and-graphics-tools)
and [renderer checks](renderers.md). Keep the adapter, display and
driver fixed. Record the revision, commands and tool versions.

## Capture the same scenes

Start a fresh PowerShell session in the repository root. Each fixture
checks the compiled selection against the renderer name and the loaded
runtime. Require an exact RGB match for every pixel. These scenes use
opaque colors, fixed views and nearest sampling. Each fixture also
checks a known result so a shared rendering bug can fail both runs.

```powershell
$ErrorActionPreference = 'Stop'
$run = New-Item -ItemType Directory -Path "verification/runs/issue-40/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:MRKN_D3D12_DEBUG = '1'
$env:VK_LOADER_LAYERS_DISABLE = $null
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_DETAILED = 'true'
$env:VK_APIDUMP_FLUSH = 'true'
$captures = [ordered]@{camera3 = 4; mesh = 2; instances = 1; frustum = 8}
foreach ($backend in 'vulkan', 'd3d12') {
    $out = New-Item -ItemType Directory -Path "$run\$backend"
    & { $ErrorActionPreference = 'Continue'; powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend > "$out\shaders.log" 2>&1 }
    if ($LASTEXITCODE) { throw "Check $out\shaders.log" }
    foreach ($name in $captures.Keys) {
        $folder = New-Item -ItemType Directory -Path "$out\$name"
        $exe = ".\build\$name-$backend.exe"
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe $exe - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "Build failed for $name on $backend" }
        $log = "$folder\scene.log"
        & { $ErrorActionPreference = 'Continue'; & $exe $folder.FullName > $log 2>&1 }
        if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -Pattern '^PASS ')) { throw "Check $log" }
        $images = Get-ChildItem -LiteralPath $folder -Filter *.bmp
        if ($images.Count -ne $captures[$name]) { throw "Missing captures in $folder" }
        if ($backend -eq 'd3d12') {
            foreach ($image in $images) {
                $reference = Get-FileHash -LiteralPath "$run\vulkan\$name\$($image.Name)"
                if ((Get-FileHash $image.FullName).Hash -ne $reference.Hash) { throw "Mismatch in $image" }
            }
        }
    }
}
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
```

Inspect all 15 captures per renderer. Use the linked scenarios for
pixel locations and deliberate failures. Keep the same checks for
both renderers. For Direct3D 12 use `-Backend d3d12` on the shader
build, `- mrkn_backend=d3d12` on the Jai build and `build\dxil`
with its `.dxil` files and digests for shader failure checks.

| Scenario | Draws per frame | What to inspect |
| --- | --- | --- |
| [Camera](camera3.md) | 3, 3, 3, 3 | Orange stays in front in both orders. Check the turquoise near cut, hidden back face, resized marker and second view. |
| [Mesh](mesh.md) | 3, 1 | Check both cubes, the white triangle, texture orientation and the replacement mesh. |
| [Instances](instances.md) | 8 | Check the rectangle over the panels, the triangle between mesh draws and the overlap across a split. |
| [Frustum](frustum.md) | 7, 7, 7, 7, 6, 5, 6, 5 | Each camera pose must match with culling off and on, including single-row slivers. |

## Check native work and lifetimes

Group `vkCmdDraw` and `vkCmdDrawIndexed` calls by successful
`vkQueuePresentKHR`. On Direct3D 12, use a graphics capture or a
second disposable build that logs arguments at `DrawInstanced` and
`DrawIndexedInstanced`. Group calls by successful `Present` and check
the instrumented captures against the originals. Check index and
instance counts, vertex offsets and the first instance. Match the
[frustum sequences](frustum.md#check-every-indexed-draw) even where
dropping a contact would leave all pixels unchanged.

Follow each queued mesh, texture and upload through the submission
that uses it. Check that stale handles fail immediately. Require a
completed fence before the backend overwrites or releases GPU data.
Check depth recreation on resize. The first 3D draw of a frame clears the depth, and
later views of the frame do not.
Inspect [diagnostics](renderers.md#inspect-diagnostics) for each
renderer through shutdown. Record unavailable debug layers and
investigate warnings, errors, hazards, unfinished fences or live objects.

## Check models and the example

The [model checks](models-3d.md) compare models and billboards on both renderers. They
also describe what the [models example](../../README.md#load-a-model) shows.

Keep the logs and images locally. Stop only hung fixtures you started.
Close the session to clear diagnostics. Run the [benchmark](benchmark.md)
on both renderers before interpreting changes in rendering cost.
