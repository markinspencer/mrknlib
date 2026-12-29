# Verify TrueType fonts on Windows

Use the [Windows build tools](../../README.md#set-up-window-and-graphics-tools)
and Jacket 0.47.0, with its bundled static FreeType 2.15.0 library.
The render checks need an interactive desktop at one drawable pixel
per logical unit. Run the Vulkan and Direct3D 12 checks serially on the
same desktop.

## Build an external project

Copy the [example](../../examples/external/truetype/main.jai) and
[Noto Sans fixture](../../assets/fonts/noto-sans) to a new project outside
the library source directories. Keep the font's OFL notice with the font.
Build the same source once with `$backend = 'vulkan'` and once with
`$backend = 'd3d12'`.

```powershell
$lib = $PWD.Path
$backend = 'vulkan'
$project = New-Item -ItemType Directory -Path (Join-Path $env:TEMP ("TrueType " + [guid]::NewGuid()))
New-Item -ItemType Directory -Path (Join-Path $project.FullName 'assets') | Out-Null
Copy-Item -LiteralPath "$lib/examples/external/truetype/main.jai" -Destination $project.FullName
Copy-Item -LiteralPath "$lib/assets/fonts/noto-sans" -Destination "$($project.FullName)/assets" -Recurse
Push-Location -LiteralPath $project.FullName
try {
    & "$lib/tools/build-project.ps1" -Source .\main.jai -Backend $backend -OutputDirectory .\label
    if ($LASTEXITCODE) { throw 'TrueType build failed' }
    Move-Item -LiteralPath .\label -Destination '.\Moved label'
    & '.\Moved label\main.exe'
    if ($LASTEXITCODE) { throw 'TrueType label failed' }
} finally {
    Pop-Location
}
```

Expect `Label 40x31, baseline 24, fallbacks 1` and a centered label
with an A, a space, an accented é and a question mark. Resize the window
and check that it stays centered. Press Escape or close the window.

The builder uses the static archive from the compiler directory when
present and includes `FreeType-NOTICE.txt` in its managed package files.
The notice travels with the package built with that archive available.
It is carried separately from the application assets, where the Noto
Sans OFL notice is stored. The
[package scenario](package.md) covers ownership and rebuild after a
failed shader compile.

## Check metrics, failure recovery and frames

From the repository root, install the independent reference dependency
into a local environment. Use a fresh evidence path for every run.

```powershell
python -m venv build/ttf-reference
.\build\ttf-reference\Scripts\python.exe -m pip install fonttools==4.69.1
.\build\ttf-reference\Scripts\python.exe -B verification/truetype.py --out verification/runs/truetype
```

Pass `--build-only` to build the relocated programs, inspect their DLL
dependencies and check metrics without opening a window. The full run
also checks both renderers. It puts a bad font at the asset path under
the working directory, then launches the moved package. The caller must
load the intended font and notice beside the executable.

FontTools reads the fixture's `head`, `hhea`, `hmtx`, `cmap` and
`glyf` tables independently. The fixture's ascent is 1069 and its descent
−293. The size of a font means what it means in raylib, so these 1362 units
fill the requested pixels. Independently determine
the installed glyph's bearings from the transformed outline. The
reference flattens each quadratic segment into 24 segments. It samples
nonzero winding on a 64×64 grid per pixel to estimate grayscale coverage.
The grid changes a coverage estimate in increments of 1/4096 of a
pixel's area. The renderer uses a 4×4 area average of FreeType
coverage. This limits the effect of FreeType's curve approximation at
the requested size.
Both sizes check individual advances, fallback count and trailing spaces.
The headless check also expects 4 pixels for `B` at size 10 and for space at
size 25. The font's advances of 650 and 260 units both give 4.77 pixels at
those sizes. raylib cuts an advance down to whole pixels.

| Size | A | Space | é | ? and ☃ | g | W | First baseline | Line height | Two-line extent |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 18 | 8 | 3 | 7 | 5 | 8 | 12 | 14 | 20 | 23×38 |
| 31 | 14 | 5 | 12 | 9 | 13 | 21 | 24 | 33 | 40×64 |

Each two-line label is `A é☃` followed by `g W`. The white glyphs
over black expose coverage in each RGB channel. Green bars show the
measured width, and brown ticks show the baselines. A repeat crosses the
left and bottom edges at size 18. Another crosses the top and right
edges at size 31. The reference derives both masks and clip boundaries
from the font and frame specification. Expect exact pixels outside a
one-pixel neighborhood of the outline. Within that neighborhood expect
grayscale, at most 20/255 absolute deviation per pixel, and summed
absolute deviation at most 2.5% of reference coverage. These tolerances
account for subpixel rounding and the reference's finite sampling.

- `before.bmp` and `held.bmp` have identical default and BDF control glyphs
  after excluding the frame marker. Between the frames a truncated
  TrueType file, a missing file and out-of-range sizes fail with their
  respective diagnostics.
- `labels.bmp`, `queued.bmp` and `reloaded.bmp` have identical labels,
  controls and clipped repeats after excluding the frame marker. The
  fixture unloads the size 31 font before submitting `queued.bmp`.
  Later measurement, drawing and release fail with the stale handle,
  even after a replacement font loads in the same window.
- `opentype.bmp` draws the size 18 label with an OpenType copy of the font. The
  launcher makes that copy with FontTools, with the same curves as CFF
  outlines. It must pass the same reference.
- `shifted.bmp` is a deliberate control with one label one pixel too
  low. The captured image must pass the shifted reference and fail the
  original reference.

Inspect the saved BMPs for both APIs as well as the reported pixel
comparisons. The launcher records backend, metrics, errors, dependency
list and bitmap checks under the supplied evidence path. Rerun
[bitmap measurement](measure.md), [bitmap text](text.md) and [default
font](default-font.md) when changing shared layout or atlas behavior.
