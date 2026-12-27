# Verify frame ownership and recovery on Windows

Follow the [Jacket, MSVC and graphics setup](../../README.md#build-the-standalone-consumer)
on a connected Windows x64 desktop. Run from the repository root.
Let the fixture drive resize, minimize and reopen.

```powershell
$run = New-Item -ItemType Directory -Path "verification/runs/frame-recovery-$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_APIDUMP_DETAILED = 'false'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'
foreach ($backend in 'vulkan', 'd3d12') {
    $out = New-Item -ItemType Directory -Path "$($run.FullName)/$backend"
    $package = Join-Path $PWD "build/$($run.Name)-$backend"
    .\tools\build-project.ps1 -Source verification/fixtures/frame_recovery.jai -Backend $backend -OutputDirectory $package
    $exe = Join-Path $package 'frame_recovery.exe'
    Push-Location $out.FullName
    try {
        & $exe $out.FullName > recovery.log 2>&1
        if ($LASTEXITCODE) { throw "Check recovery.log for $backend" }
    } finally {
        Pop-Location
    }
}
```

Require exit zero and the final `PASS` line on each API. Inspect the
BMPs and check the renderer and format in `recovery.log`.

| Check | Expected result |
| --- | --- |
| Abandon a view while the prior frame used its mesh and texture | The triangle with a corner that is not a number reports its original diagnostic. Both released handles become invalid. `prior-mesh.bmp` is solid RGB 17, 83, 211 from the preceding submission. |
| Abandon an initialized and a fresh target | The two retained images match the previous frame. The initialized target contains exactly RGBA 39, 170, 99, 255 at each texel. Reading the fresh target reports that it has no submitted contents. In the first ready frame after abandoning it, `draw_texture(fresh.texture, ...)` fails with an uninitialized-target diagnostic before valid recovery drawing. |
| Abandon an active effect | The diagnostic about a position that is not a number reaches the caller after cancellation. A copy survives a temporary storage reset. `retained-after-effect.bmp` matches the previous frame. The next sprite succeeds with an empty diagnostic. |
| Draw the next frame after each error | The RGB 17, 24, 39 background surrounds an orange 48 by 32 rectangle at (8, 12) and a green 32 by 32 sprite at (96, 16). No canceled work appears. |
| Resize and cancel | The swapchain still reports 320 by 192 after cancellation. The next frame shows the same rectangle and sprite on a 400 by 240 drawable. |
| Minimize and reopen | While minimized the render size stays 400 by 240. An end while minimized consumes its owner and skips. A minimized begin has status `.SKIPPED`. Skipped, failed and stale owners leave restored and reopened frames intact. |
| Statistics | A canceled frame counts its rectangle calls with zero native draws. Rejected cleanup leaves the last counters intact. Close clears both counters. |

In Vulkan's trace, find each interval between `BEGIN cancel` and
`END cancel`. Require zero acquire, submit, present and fence wait calls.
Check for successful submission and completion of the prior frame.
Check validation for errors and synchronization or object-lifetime
hazards. On Direct3D 12, check the shutdown fences, device reference
counts and debug output. Record any unavailable validation layers.

Run the [public caller exercise](first-use.md#try-public-frame-ownership).
Compare the simple pointer loop with the helper that has multiple exits
and one deferred cancellation. The helper keeps the original draw
diagnostic and can recover on the same window.
