# Verify image files on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer).
Run these four fixtures from the project root in PowerShell.

- [image_files.jai](../fixtures/image_files.jai) reads, damages and writes
  files and compares them with the raylib 6.2 library bundled with Jacket.
- [image_codecs.jai](../fixtures/image_codecs.jai) compares the formats that
  library leaves out with Jacket's `stb_image`. The two libraries define the
  same names, so they need separate programs.
- [image_code.jai](../fixtures/image_code.jai) compiles the source that
  `export_image_as_code` writes.
- [image_clipboard.jai](../fixtures/image_clipboard.jai) uses the clipboard
  inside SDL's dummy driver. It never touches the desktop clipboard.

```powershell
foreach ($backend in 'd3d12', 'vulkan') {
    foreach ($name in 'image_files', 'image_codecs', 'image_code') {
        jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The $name fixture build failed for $backend" }
        & ".\build\$name.exe"
        if ($LASTEXITCODE) { throw "The $name check failed for $backend" }
    }
}
$previous = $env:SDL_VIDEO_DRIVER
$env:SDL_VIDEO_DRIVER = 'dummy'
try {
    foreach ($backend in 'vulkan', 'd3d12') {
        jaic verification/fixtures/image_clipboard.jai -import_dir modules -exe build/image_clipboard.exe - "mrkn_backend=$backend"
        if ($LASTEXITCODE) { throw "The clipboard fixture build failed for $backend" }
    }
    & .\build\image_clipboard.exe
    if ($LASTEXITCODE) { throw 'The clipboard check failed' }
} finally {
    $env:SDL_VIDEO_DRIVER = $previous
}
```

The clipboard fixture uses the same driver as the
[dummy input fixtures](dummy-input.md) and refuses any other. That driver
cannot open a Vulkan window, so the fixture runs on Direct3D 12 and only has
to build for Vulkan.

Expect one line per group of checks, then `PASS image files`,
`PASS image codecs`, `PASS image code` and `PASS clipboard image`. Each
program exits with code `0` on success. The first mismatch prints `FAIL` with
the values and exits with code `1`. A read outside the file data hits a
protected page and ends the program.

The [guide](../../modules/mrknlib/image-files.md) defines each call.

## Know the sample files

[samples.py](../fixtures/image_samples/samples.py) builds 121 small files and
their expected pixels in Python, without Jai code. Most pictures are 9 by 5
and look different after any flip or channel swap. Pillow reads most files
back, and the script stops if it disagrees. To repeat it, install Pillow
12.2.0 and run `python verification/fixtures/image_samples/samples.py`. The
file `samples.jai` must not change.

| Format | Files | Cases | Expected pixels |
| --- | ---: | --- | --- |
| PNG | 30 | Gray, palette, gray with alpha, RGB and RGBA at every bit depth, `tRNS`, Adam7, split data, all five row filters | Calculated |
| BMP | 11 | 1, 4, 8, 16, 24 and 32 bits, padding, both row orders, OS/2 header, bit masks, unused alpha | Calculated, 16-bit within 1 |
| JPEG | 6 | Gray and color, baseline and progressive, halved color, restart markers | libjpeg through Pillow, within 2 |
| QOI | 2 | RGB and RGBA with every kind of chunk written by hand | Calculated |
| PNM | 5 | P2, P3, P5 and P6, comment, maximum of 15, 16 bits | Calculated |
| GIF | 8 | See the next table | Written by hand |
| TGA | 26 | Gray, gray with alpha, 16, 24 and 32 bits, palettes, wide indices, all four corners, each with and without runs | Calculated |
| PSD | 6 | 8 and 16 bits, alpha over white, an extra channel, each with and without runs | Calculated, alpha within 1 |
| HDR | 4 | Flat rows, run-length rows and both in one file, values from 0 to 3200 | Calculated |
| PIC | 5 | Raw, pure and mixed runs, alpha in its own packet, a missing channel | Calculated |
| DDS | 18 | 565, 1555, 555, 4444, 24 and 32 bits in both orders, DXT1, DXT3 and DXT5, with and without levels | Calculated, blocks unchanged |

Letters are palette colors and a dot is transparent. Rows are separated by a
slash.

| GIF | Frames |
| --- | --- |
| Kept frames | `ABCD/BBCC/DCBA`, `ABCD/BACC/DCAA`, `ABCB/BACB/DCAC` after 0.05, 1.2 and 0 seconds |
| Cleared frames | `ABCD/BBCC/DCBA`, `ABCD/BADC/DDAA`, `ABCD/B..C/BB.A` |
| Restored frames | `ABCD/BBCC/DCBA`, `ABCD/BADC/DDAA`, `ABCD/BBCC/BBBA` |
| Partial first frame | `..../..D./.D..`, `..../..D./.DCC` |
| Frame past the edge | `ABCD/BBCC/DCBA`, `ABCD/BBCC/DCBC` |
| Background color 2 | `..../.AD./.DA.` |

The other two are an interlaced picture with its own palette and 48 by 40
pixels of noise saved by Pillow.

## Compare with raylib and stb

The first fixture compares 61 samples with raylib, including animations. The
second compares 32 with Jacket's `stb_image`. All must agree within the
tolerance above. These are left out because the other library gives another
result or none:

| Samples | Result there |
| --- | --- |
| GIF with a cleared frame, a restored frame, a frame past the edge or a background color | raylib gives `ABCD/BBCC/BBBA`, misplaced pixels, one frame and opaque blue |
| DDS 555, 24-bit in the usual order, 32-bit red first, 32-bit without alpha | raylib gives 565, swapped colors twice and nothing |
| DXT levels after the first | raylib reserves too little memory to read them safely |
| TGA from the right or with a palette that starts at 3 | stb gives a mirror image and wrong colors |
| 16-bit PSD with runs, P2 and P3 | stb refuses them or gives wrong pixels |
| Progressive JPEG, HDR and PIC | Jacket's copy differs at block edges, adds half a step and has no PIC |

The bundled raylib cannot read JPEG, TGA, PSD, HDR, PIC and PNM. To see what
raylib 6.2 itself does with them, build its own
[stb_image.h](https://github.com/raysan5/raylib/blob/02566453880e06bec97f5b8160fa6fe1e98397ca/src/external/stb_image.h)
into a small C program that prints `stbi_load` or `stbi_loadf` results. On
2026-12-25 it gave the expected pixels for every sample not listed above for
stb, and for progressive JPEG, HDR and PIC as well.

## Check damaged files

| Input | Expected |
| --- | --- |
| Each sample cut at every length | An error, no image and no memory left |
| Each bit of each sample flipped | An error or a valid image, no memory left. Observed 85018 errors and 122262 images. |
| Sizes of 0, the largest value, over `MAX_IMAGE_BYTES`, and within it but without the data, also in files of 20 to 413 bytes | An error after requests below 1 MiB |
| A GIF of 56 bytes that hides a frame of 65535 by 65535 pixels in an extension | An error after requests below 2 MiB |
| A GIF of 4096 by 4096 pixels with 1 to 16 frames and 1 MiB of memory | An error about memory, because these sizes are allowed |
| The same with 17 frames, and 269 frames of 1000 by 1000 pixels | An error that names 1 GiB |
| A GIF of 4096 by 4097 or 4097 by 4096 pixels | An error that names 16777216 pixels |
| A GIF of one pixel with a frame of 4097 by 4096 or 65535 by 65535 pixels | An error that names 16777216 pixels, after requests below 1 MiB |
| A GIF of one pixel with 16 and 17 frames of 4096 by 4096 pixels | An error about memory with 1 MiB allowed, then an error that names 1 GiB |
| A JPEG of 64 by 8 pixels with 100 and 101 scans | The image, then an error that names 100 scans |
| A PNG, GIF, TGA, PSD, PIC or HDR for a model, damaged so that decoding stops halfway | It counts as much for the picture limit of a model as the healthy file |
| Each sample and each of the JPEG files below, for a model that has one byte less left than they cost | An error about 4 GiB, and no memory requested |
| For a model, a GIF of one pixel with a frame of 1000 by 1000, and JPEG with 1, 24, 25 and 100 scans | The size of the frame counts, and 1, 1, 2 and 5 times the pixels of the JPEG |
| PNG with 16-bit channels, interlaced, very wide, very tall, in chunks of 1, 8 and 100 bytes and with 131073 empty chunks, progressive JPEG with 1, 3 and 4 components, reduced colors, very wide and very tall, BMP with and without alpha, QOI, most of 1 to 2 million pixels | The image decodes in the memory of its largest single request, which stays within the limit per pixel in the fixture |
| Allocators limited to every step from 0 bytes up to enough | An error about memory or the full image, nothing left |
| Empty input, text, unknown types and a PNG with the wrong type | An error, and the PNG still loads |

The memory limits cover every sample, and encoding and decoding of 301 by 203
pixels of `UNCOMPRESSED_GRAYSCALE`, `UNCOMPRESSED_R8G8B8A8` and
`UNCOMPRESSED_R32G32B32` in each writable format.

## Check writing

- PNG files made from the 13 uncompressed formats must read in raylib as the
  corner pixels that were converted by hand.
- PNG, BMP and QOI files of 67 by 41 pixels must read in raylib without a
  changed byte, for gray, gray with alpha, RGB and RGBA.
- TGA files must read in stb without a changed byte.
- JPEG files of 83 by 37 pixels must read in stb within these limits.

| Picture | Largest difference | Mean difference |
| --- | ---: | ---: |
| Smooth | 4 | 1 |
| Noise | 40 | 7 |
| Alternating yellow and black pixels | 30 | 3 |

- JPEG and TGA must accept 65535 pixels on an edge and refuse 65536.
- `raw` must keep DXT blocks. Every other type must refuse them. An unknown
  type and an empty image must give an error.
- The source from `export_image_as_code` must compile and hold the same size,
  format, levels and bytes. `art/ship 2.jai` must give the constant
  `SHIP_2_IMAGE`, and `2nd-try.jai` must give `_2ND_TRY_IMAGE`.

## Check files and the clipboard

- A name with accents and Japanese characters, a capital extension and a name
  with two dots must save and load.
- Missing, empty, text and cut files, an empty path and a path with a null
  byte must give an error. So must an unknown extension and a missing folder.
- The error of a cut picture, a cut animation and a raw file without memory for
  its pixels must name the file.
- A refused export must leave the old file unchanged.
- A raw file must load after a header of 3 bytes. A size or header that does
  not fit must fail.
- The read and write callbacks must receive the path and the bytes.
- The clipboard must give no image without a window, when empty and with text
  only. With PNG and BMP it must return the PNG, and the BMP if the PNG is
  damaged.

An image copied from another Windows program has not been checked. That needs
the desktop clipboard.

Save the revision, Jacket version, output, and exit codes in the
[run folder](../README.md#add-a-product-scenario). After the programs exit,
remove only the files this run created in `build/`.
