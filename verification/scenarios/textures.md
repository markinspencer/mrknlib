# Verify Vulkan textures on Windows

For PNG and JPEG loading, run the [image file checks](image-formats.md)
on Vulkan and Direct3D 12. For images in memory, run the
[texture image checks](texture-images.md). Keep the BMP checks below.

Use a connected Windows x64 desktop with one drawable pixel per logical
unit. Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run these commands from the project root in a fresh PowerShell session.
The [fixture](../fixtures/textures.jai) resizes and closes its own windows.

## Build and run

```powershell
jaic examples/texture.jai -import_dir modules -exe build/texture.exe
if ($LASTEXITCODE) { throw 'Texture example build failed' }
jaic verification/fixtures/textures.jai -import_dir modules -exe build/textures.exe
if ($LASTEXITCODE) { throw 'Texture fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-17/$(Get-Date -Format yyyyMMdd-HHmmss)"
$example = (Resolve-Path build/texture.exe).Path
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'

.\build\textures.exe $run.FullName > "$run\textures.log" 2>&1
if ($LASTEXITCODE) { throw 'Check textures.log' }

$env:VK_APIDUMP_DETAILED = 'false'
& $example > "$run\example.log" 2>&1
if ($LASTEXITCODE) { throw 'Check example.log' }
Push-Location $run
try {
    & $example > missing.log 2>&1
    if ($LASTEXITCODE -ne 1) { throw 'Expected missing BMP failure' }
} finally {
    Pop-Location
}
Select-String -Path "$run\*.log" -Pattern 'Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^Vulkan|^Rejected|^Released|^Could not read|^Reused|RGBA \[|pixels RGB|^PASS|^FAIL'
```

The [example](../../examples/texture.jai) uploads and releases both
textures without drawing. In `example.log`, expect `Released 2x1 RGBA texture.`
and `Released 3x2 BMP texture.` with exit code 0. In `missing.log`, expect
the first line, a read error naming
`verification/fixtures/texture.bmp`, and exit code 1.

## Check the uploaded bytes

Look for `Reused` with a positive byte count in `textures.log`. The fixture
creates both textures before the first frame. It overwrites the caller's
pixels and reuses temporary storage before reading either texture from
the GPU. Each read must match all 24 RGBA bytes, including RGB under
zero alpha. Count pixels from the upper left.

| Input | Top left | Top right | Bottom left | Bottom right |
| --- | --- | --- | --- | --- |
| Raw | 19,41,201,0 | 207,52,21,255 | 3,113,87,184 | 251,229,17,63 |
| [Original BMP](../fixtures/texture.bmp) | 255,17,3,255 | 4,117,57,128 | 31,47,233,64 | 2,5,9,254 |

The replacement is uploaded from the same raw bytes again. The original 3×2 BMP
has a 54-byte header followed by two bottom-up BGRA rows. The fixture
also writes three variants in `$run` and deletes them before readback.
All must keep the same RGB values. A 32-bit BMP whose fourth bytes are all 0 means no
transparency, so expect alpha 255, as in raylib. With a 1 in one of them the file has alpha,
so expect 1 there and 0 elsewhere. The top-down 24-bit BMP with padded rows has alpha 255.

Check the rejection messages for a missing window, invalid dimensions,
a buffer one byte too short, a size that overflows, bad paths, an invalid BMP
signature, and a final pixel missing one byte. Each failed creation must
return zero for the ID and both dimensions, plus a diagnostic. The fixture
must be able to delete each malformed file and load the next variant.

## Check release and recovery

1. In `textures.log`, find `BEGIN pending upload`. Record the destination
   image of `vkCmdCopyBufferToImage` and the fence on the subsequent
   successful `vkQueueSubmit`.
2. Find `Released pending id` and the rejection of that ID before
   `BEGIN replacement`. The first successful wait for that submission
   must come after release and before destruction of the image. Match
   the fence handle and check that `waitAll` is 1. A wait before submission
   only covers the preceding frame.
3. Check that reads and releases of the stale ID still fail after creating
   the replacement, resizing, and reopening. The first window closes with
   the raw texture still live. Its ID must also fail after reopening.
   Verify that the new texture reads back the original BMP pixels.
4. Look for the Vulkan device name and inspect the client captures in
   `$run`. The [capture helper](../fixtures/capture/module.jai) compares
   every pixel against the expected clear color.

| Capture | Size | RGB |
| --- | --- | --- |
| `uploaded.bmp` | 400×240 | 17, 83, 211 |
| `resized.bmp` | 520×320 | 229, 121, 34 |
| `reopened.bmp` | 400×240 | 40, 179, 102 |

Expect `PASS Vulkan textures` and exit code 0. In all three logs, check
each instance for active synchronization and object lifetime validation
and matching destruction. Investigate any warning, error, or hazard.
Missing validation, a missing capture, or a timeout leaves verification
incomplete. Stop only the process you started if it hangs.

Keep the logs, captures, revision, Windows build, and driver version in
`$run`. Close the PowerShell session to clear the layer settings.
