# Verify default text and named colors on Windows

Use the [standalone Windows setup](../../README.md#build-the-standalone-consumer)
and a desktop with one drawable pixel per logical unit. Repeat the
same commands and expectations with `$backend = 'vulkan'` and
`$backend = 'd3d12'`. Start each build from the library root.
Run the [existing BDF checks](measure.md) for explicit font metrics.

## Build an asset-free label

Create a fresh project with the [label example](../../examples/external/label/main.jai).
Use the same public package builder as the [earlier first-use trial](first-use.md).
The label renders a rectangle and centered text with one mrknlib import
and no application assets. The trial's indexed scene staged a BDF and
tile and called `package_asset_path` before drawing the overlay.
This example takes a font override directly at launch. The selected
handle reaches the same measurement and frame loop in either case.

```powershell
$lib = $PWD.Path
$backend = 'vulkan'
$project = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("Label " + [guid]::NewGuid()))
Copy-Item -LiteralPath "$lib/examples/external/label/main.jai" -Destination $project.FullName
Set-Location -LiteralPath $project.FullName
& "$lib/tools/build-project.ps1" -Source .\main.jai -Backend $backend -OutputDirectory .\label
if (Test-Path .\label\assets) { throw 'Unexpected packaged assets' }
.\label\main.exe
if ($LASTEXITCODE) { throw 'Label failed' }
.\label\main.exe "$lib/verification/fixtures/default_font/override.bdf"
if ($LASTEXITCODE) { throw 'Label override failed' }
```

The default prints `Label 90x39, baseline 33` and draws `Score` in ray
white over a violet rectangle on its dark blue background. Resize the
window and check that the rectangle and label stay centered. Close the
window to run again with the deliberately small override BDF. It prints
`Label 75x18, baseline 15` and draws five question marks. Close the
second window. An ordinary BDF that includes the letters in `Score`
will draw those letters instead.

## Measure and capture the same scene on both renderers

Stay in the fresh project. Build the [fixture](../fixtures/default_font.jai)
and confirm the package has no assets. The no-argument run verifies
the public measurement calls, borrowed and invalid handles, and the
four channels of all 26 colors with no window.

```powershell
& "$lib/tools/build-project.ps1" -Source "$lib/verification/fixtures/default_font.jai" -Backend $backend -OutputDirectory .\fixture
if (Test-Path .\fixture\assets) { throw 'Unexpected packaged assets' }
.\fixture\default_font.exe > headless.log
if ($LASTEXITCODE) { throw 'Check headless.log' }
$run = New-Item -ItemType Directory -Path .\captures
.\fixture\default_font.exe $run.FullName "$lib/verification/fixtures/default_font/override.bdf" > capture.log 2>&1
if ($LASTEXITCODE) { throw 'Check capture.log' }
```

Set the renderer diagnostics in the [renderer checks](renderers.md)
before the capture run. Expect `PASS headless default font and colors`
from the headless run. In `capture.log`, check for the selected renderer
and five full-window pixel matches. The fixture's `PASS` line must name
the selected backend and end with `default font and colors`.

- `built-in.bmp` draws and measures `A☃` with the no-font-argument
  calls before loading the explicit BDF. The literal masks on the
  320×144 image start at (148, 36), with the question mark at x=160.
  The layout is 24×26 with the guide on row 58.
- `combined.bmp` adds the explicit BDF glyphs at (24, 80). The two
  gold As have an advance of 15 and a line height of 18.
- `resized.bmp` retains both faces at 384×176. The centered built-in
  text moves to x=180. The guide and explicit text keep their rows.
- `recreated.bmp` draws with both original handles after closing and
  reopening the window. An unrelated texture appears at (10, 92).
  Releasing the explicit font before presentation preserves queued
  pixels and rejects additional draws with that handle.
- `replacement.bmp` uses a freshly loaded BDF while the old handle
  still fails measurement and release. Its pixels match the recreated
  frame. The borrowed font remains measurable and unreleasable.

Inspect the two rows of swatches in each image. The white and ray white
swatches produce RGB (255, 255, 255) and (245, 245, 245). The blank swatch
matches the dark blue background at RGB (0, 82, 172). The fixture checks
every client pixel. For an independent check of the input values, compare
the logged `COLOR` rows to the [pinned reference header](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h#L174-L200).

```powershell
$header = (Invoke-WebRequest 'https://raw.githubusercontent.com/raysan5/raylib/02566453880e06bec97f5b8160fa6fe1e98397ca/src/raylib.h').Content
$expected = foreach ($line in $header -split "`n") {
    if ($line -match '^#define (\w+) +CLITERAL\(Color\)\{ (\d+), (\d+), (\d+), (\d+) \}') {
        "COLOR $($Matches[1]) $($Matches[2]) $($Matches[3]) $($Matches[4]) $($Matches[5])"
    }
}
$actual = @(Get-Content headless.log | Where-Object { $_ -like 'COLOR *' })
if ($expected.Count -ne 26 -or ($expected -join "`n") -cne ($actual -join "`n")) {
    throw 'Palette differs from raylib 6.2'
}
```

Save build output, compiler and renderer versions, diagnostics and BMPs
under the [local run folder](../README.md#add-a-product-scenario).
