# Verify KTX, PKM, PVR, ASTC and PEP files on Windows

The [fixture](../fixtures/texture_files.jai) reads, unpacks, writes and damages
these files in memory. It opens no window. Follow the
[Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and run it
from the project root in PowerShell.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    jaic verification/fixtures/texture_files.jai -import_dir modules -exe build/texture_files.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The build failed for $backend" }
    & .\build\texture_files.exe
    if ($LASTEXITCODE) { throw "The check failed for $backend" }
}
```

Expect one line per group of checks, `PASS texture files` and exit code `0`. The
first mismatch prints `FAIL` with the values and gives exit code `1`. A read
outside the file data hits a protected page and ends the program.

The [guide](../../modules/mrknlib/image-files.md#compressed-pictures)
defines the calls. [Block textures](block-textures.md) covers drawing.

## Know the sample files

[samples.py](../fixtures/texture_samples/samples.py) builds 76 small files and 21
unpacked pictures in Python without other packages and without Jai code. Run
`python verification/fixtures/texture_samples/samples.py` to repeat it. The file
`samples.jai` must not change.

| Format | Files | Cases |
| --- | ---: | --- |
| KTX | 40 | All 24 pixel formats of 7 by 5 pixels with three levels, sRGB and luminance codes, rows without padding, a note, four files that raylib wrote |
| PKM | 3 | ETC1, ETC2 RGB and ETC2 RGBA of 7 by 5 pixels |
| PVR | 18 | 10 block formats and 7 uncompressed ones of 9 by 6 pixels with three levels, a note |
| ASTC | 2 | Blocks of 4 by 4 and 8 by 8 with 10 by 6 pixels |
| PEP | 13 | One pixel, black and white, 256 colors, 257 pixels wide, four channel orders, 1, 2, 4 and 8 bits per channel, all three models of the coder. raylib's `pep.h` wrote them. |

The unpacked pictures cover DXT1 with and without alpha, DXT3, DXT5, ETC1, ETC2
RGB and ETC2 RGBA in 32 by 32, 13 by 7 (four levels) and 2 by 9 pixels (two
levels). The first size holds every kind of block that the format knows. The
[Python decoder](../fixtures/texture_samples/decoder.py) follows the
specifications with exact fractions. On 2026-12-29 its result for 65536 random
pixels of each format equaled what an NVIDIA driver for OpenGL returned, with two
exceptions. The driver rounds some exact halves of DXT1 down, a difference of 1.
It also returns the holes of DXT1 without alpha as transparent, but draws them in
opaque black like raylib.

## Check the results

- Each file must give the exact pixels or blocks, size, format and levels.
- `image_decompress` must give the exact colors in every level. ASTC, PVRT, an
  image that borrows its pixels and one without memory must stay unchanged and
  return a reason. An uncompressed image stays as it is.
- A DDS file with the six sides of a cubemap must give the first side.
- KTX files of all 24 formats must equal those of the Python script byte for byte.
- PEP files in the usual channel order must equal those of `pep.h` byte for byte.
  257 colors and 4097 pixels on an edge must give an error.
- PNG and PEP must refuse compressed pixels and leave no file.

| Damage | Expected |
| --- | --- |
| Each file cut at every length | An error, no image and no memory left |
| Each bit of each file flipped | An error or a valid image, no memory left. Observed 26631 errors and 72377 images. |
| Sizes of 0, sizes above the limit, too many levels, a wrong size of a level, notes past the end, other block shapes, KTX and PVR cubemaps, volumes and unknown formats | An error that names the reason after requests below 1 MiB |
| A PEP file of a few bytes that claims 4096 by 4096 pixels | An error after requests below 200 MiB |
| Allocators limited to every step from 0 bytes up to enough | An error about memory or the image, nothing left |

## Compare with raylib

raylib reads these formats only if it is built with them. This
[program](../fixtures/texture_samples/raylib_files.c) needs raylib 6.2 built from
[its source](https://github.com/raysan5/raylib/releases/tag/6.2) with
`SUPPORT_FILEFORMAT_KTX`, `PKM`, `PVR`, `ASTC` and `PEP` set to 1. Set `$source` to
the `src` folder and `$library` to the static library. Run this in a
developer PowerShell with `cl`.

```powershell
cl /O2 /MT "/I$source" verification/fixtures/texture_samples/raylib_files.c $library opengl32.lib gdi32.lib winmm.lib user32.lib shell32.lib /Fo:build/ /Fe:build/raylib_files.exe
python verification/fixtures/texture_samples/samples.py build/texture-samples
build/raylib_files.exe compare build/texture-samples
build/raylib_files.exe write build/raylib_files.py
```

The last command repeats
[raylib_files.py](../fixtures/texture_samples/raylib_files.py), which must not
change. The comparison leaves PEP out, because raylib releases those pixels before
it returns them. Of the other 63 files raylib reads 14 alike, and by
chance also the KTX file `etc2 from raylib`. These are the results:

| Files | raylib 6.2 |
| --- | --- |
| KTX with ETC1 or ETC2, 3 of 40 alike | It reads only these formats and leaves the format of all others at 0. |
| `etc2 from raylib` | Its own file lacks the last 4 bytes. It reads past the end and takes what lies there. mrknlib fills up with zeros. |
| PKM | The size is rounded up to whole blocks. |
| PVR with ETC, DXT or ASTC | It leaves the format at 0. The 7 uncompressed formats and PVRT are alike. |
| ASTC | Alike |
