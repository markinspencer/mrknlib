# Verify PNG and JPEG textures on Windows

Use Windows x64 with a connected desktop at 100% display scale and the
[Jacket 0.47.0, MSVC and graphics setup](../../README.md#build-the-standalone-consumer).
Run the same checks for Vulkan and Direct3D 12. Pillow 12.1.1 provides
the independent libjpeg-turbo reference and makes the invalid inputs.
The [loader](../../modules/mrknlib/images.md) uses the CPU decoder bundled
with Jacket. Pillow is only needed for verification.

## Build and move the packages

Run from the library root. In a worktree with a reserved build and evidence
directory, keep the paths for this run within those directories.

```powershell
$lib = $PWD.Path
$run = Join-Path $lib "verification/runs/issue-74/$(Get-Date -Format yyyyMMdd-HHmmss)"
$build = Join-Path $lib "build/issue-74/$(Split-Path $run -Leaf)"
New-Item -ItemType Directory -Path $run -Force | Out-Null
python -m pip install --target "$run/reference" Pillow==12.1.1
if ($LASTEXITCODE) { throw 'Pillow setup failed' }
$env:PYTHONPATH = "$run/reference"
python -B verification/image_formats.py $run
if ($LASTEXITCODE) { throw 'Image reference setup failed' }

$sample = "$run/sample source"
New-Item -ItemType Directory -Path $sample | Out-Null
Copy-Item examples/external/images/*.jai $sample
foreach ($backend in 'vulkan', 'd3d12') {
    & ./tools/build-project.ps1 -Source "$sample/main.jai" -Backend $backend `
        -Assets assets/images -OutputDirectory "$build/$backend-sample"
    & ./tools/build-project.ps1 -Source verification/fixtures/image_formats.jai -Backend $backend `
        -Assets assets/images -OutputDirectory "$build/$backend-check"
    Move-Item -LiteralPath "$build/$backend-sample" -Destination "$run/Moved $backend sample"
    Move-Item -LiteralPath "$build/$backend-check" -Destination "$run/Moved $backend check"
}
```

## Draw from the relocated packages

Run the sample and check from the directory with valid magenta decoys at
both `alpha.png` and `assets/alpha.png`, and the corresponding JPEG paths.
Use the [renderer diagnostics](renderers.md#inspect-diagnostics) and keep
the captures and logs. Close each sample with Escape or the window close
button. The sample window should show a six-cell PNG above a six-cell JPEG,
duplicated over a dark and a light background. The upper-middle PNG cell
shows its background. Both copies of the JPEG have identical colors.

```powershell
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
Push-Location -LiteralPath "$run/decoy"
try {
    foreach ($backend in 'vulkan', 'd3d12') {
        $sample = "$run/Moved $backend sample/main.exe"
        & $sample
        if ($LASTEXITCODE) { throw "$backend default sample failed" }
        & $sample 'override/alpha.png'
        if ($LASTEXITCODE) { throw "$backend explicit sample failed" }
        & $sample 'override/missing/alpha.png'
        if ($LASTEXITCODE -ne 1) { throw "$backend missing override should fail" }

        $output = New-Item -ItemType Directory -Path "$run/$backend"
        & "$run/Moved $backend check/image_formats.exe" "$run/inputs" $output.FullName *> "$run/$backend.log"
        if ($LASTEXITCODE) { throw "Check $run/$backend.log" }
    }
} finally {
    Pop-Location
}
```

With the explicit override, both PNGs become solid RGB `211,44,199`.
The missing override must name `override/missing/alpha.png` in its
diagnostic. The fixture checks the override bytes and path before drawing
the packaged originals. The [sample images](../../assets/images/README.md)
are original color grids.

## Check the other formats

The [loader check](files.md#check-the-loaders) gives `load_texture` one or more
files of every format. It compares the pixels it reads back with the expected
pixels of the [image samples](image-files.md).

## Check results

- The 3×2 PNG readback matches all 24 RGBA bytes in order. The upper-middle
  pixel is `31,223,104,0`. The rightmost upper cell is `60,171,231,85`
  and renders as `32,81,113` over the dark background and `168,197,209`
  over the light one. The opaque colors match their original channels.
- The 48×32 baseline JPEG has six asymmetric 4:4:4 color patches. Compare
  every decoded RGB channel against Pillow's libjpeg-turbo output. Require
  the same dimensions, alpha 255 for every pixel, maximum RGB error at
  most 3 and mean absolute RGB error at most 1.0. IDCT and YCbCr conversion
  can round differently. The aligned, flat patches avoid chroma
  resampling differences. Inspect the recorded maximum and mean.
- Inspect `queued.bmp` and `reopened.bmp`. Each fixture capture must
  match all 96,000 client pixels. PNG compositing is compared to literal
  expected colors. The JPEG region must match the GPU readback that
  passed the independent comparison. Both textures are released after
  queuing the sprites. New draws with released IDs fail. After closing
  and reopening the window, both old IDs stay stale and both files load
  and draw again.
- Missing files, a bad signature, malformed PNG and JPEG headers, a PNG
  missing its last byte, and JPEG truncation into the scan or at the
  end marker must return a zero handle, zero dimensions, and a diagnostic
  naming the path and cause. So must a PNG with 100000 pixels and a JPEG with
  65500 pixels on one edge, which exceed the limits of the graphics card. A
  4097×4096 PNG must load, with 0 in the first pixel and 200 in the last. The fixture overwrites the truncated test
  file with a valid image and reads all its pixels in the same window.
- Keep the [existing BMP and raw-pixel checks](textures.md) on each
  backend. Build `verification/fixtures/textures.jai` with
  `build-project.ps1 -Backend $backend` and run `textures.exe` from the
  library root with a fresh output directory. Expect the original BMP
  variants and the pixels from memory to match their 24 expected RGBA
  bytes. Check the release, resize and reopen captures.

Both image checks must print `PASS` with the selected renderer. Record the
tested revision, GPU and driver, codec and reference versions, logs and
captures in the run directory.
