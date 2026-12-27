# Image files

These calls read and write files as an [`Image`](pixels.md) in memory. Only
`clipboard_image` needs a window. To load a PNG, JPEG or BMP file straight to
the graphics card, use [`load_texture`](images.md).

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := create_image(3, 2, SKYBLUE);
    if error { print("%\n", error); return; }
    defer release_image(*image);
    write_pixel(image_row(image, 0), image.format, RED);

    exported, export_error := export_image("sky.png", image);
    if !exported { print("%\n", export_error); return; }

    loaded, load_error := load_image("sky.png");
    if load_error { print("%\n", load_error); return; }
    defer release_image(*loaded);
    print("% % % %\n", loaded.width, loaded.height, loaded.format, read_pixel(loaded, 0, 0));
}
```

This prints `3 2 RGBA8 {230, 41, 55, 255}`.

| raylib | Jai |
| --- | --- |
| `LoadImage` | `image, error := load_image(path);` |
| `LoadImageFromMemory` | `image, error := decode_image(bytes, file_type);` |
| `LoadImageRaw` | `image, error := load_raw_image(path, width, height, format, header_size);` |
| `LoadImageAnim` | `animation, error := load_image_animation(path);` |
| `LoadImageAnimFromMemory` | `animation, error := decode_image_animation(bytes, file_type);` |
| `UnloadImage` for an animation | `release_image_animation(*animation);` |
| `ExportImage` | `ok, error := export_image(path, image);` |
| `ExportImageToMemory` | `bytes, error := encode_image(image, file_type);` |
| `ExportImageAsCode` | `ok, error := export_image_code(path, image, name);` |
| `GetClipboardImage` | `image, error := clipboard_image();` |

## Reading

The first bytes of a file decide its format, so a PNG named `photo.jpg`
loads. TGA files have no such mark. They need the extension `.tga` or the
file type `"tga"`. A file type may start with a dot and may use capitals.

| Format | Result | Read |
| --- | --- | --- |
| PNG | `GRAY8`, `GRAY_ALPHA8`, `RGB8` or `RGBA8` | Every color type, bit depth and interlacing. A 16-bit channel keeps its high byte. |
| JPEG | `GRAY8` or `RGB8` | Baseline and progressive |
| BMP | `RGB8` or `RGBA8` | 1, 4, 8, 16, 24 and 32 bits without run lengths, in both row orders. A 32-bit file that names no alpha channel is opaque if its fourth byte is 0 everywhere. |
| QOI | `RGB8` or `RGBA8` | All |
| PNM | `GRAY8` or `RGB8` | P2, P3, P5 and P6. Values are scaled to 0 to 255. |
| GIF | `RGBA8` | The first frame, or every frame as an animation |
| TGA | `GRAY8`, `GRAY_ALPHA8`, `RGB8` or `RGBA8` | Gray, color and palettes, with and without run lengths, from any corner |
| PSD | `RGBA8` | The merged picture of an RGB file with 8 or 16 bits per channel |
| PIC | `RGB8` or `RGBA8` | Softimage files with 8 bits per channel. A missing color channel is 255. |
| HDR | `RGB32F` | Radiance RGBE from the top left. Values can be above 1. The exposure line is ignored. |
| DDS | See below | DXT1, DXT3, DXT5 and uncompressed color, with their mip levels |

A DDS file keeps its blocks as `DXT1_RGB`, `DXT1_RGBA`, `DXT3_RGBA` or
`DXT5_RGBA`. Uncompressed files become `R5G6B5`, `R5G5B5A1`, `R4G4B4A4`,
`RGB8` or `RGBA8`. A cube map gives its first face.

`load_raw_image` reads bytes that have no format of their own. It skips
`header_size` bytes and takes the pixels of one level. Bytes after them are
ignored.

## Animations

`Image_Animation.frames` holds the images. Each entry in `delays` gives the
seconds to show the corresponding frame. GIF frames are full `RGBA8` images.
Pixels that no frame has drawn are transparent. A still image gives one frame
with a delay of 0. It keeps the format and mip levels from `decode_image`.
Read `animation.frames[0].format` before interpreting its pixels.

Call `release_image_animation(*animation)` once for the whole animation.
It releases the pixels, frames and delays through their original allocators,
even if `context.allocator` has changed. Keep those allocators alive until
release. Releasing an empty animation is safe.

## Writing

`export_image` takes the format from the extension. `encode_image` takes it
as an argument. Both write `png`, `bmp`, `tga`, `jpg`, `jpeg`, `qoi` and
`raw`.

- An image with more than 8 bits per channel is converted to 8 bits. Gray
  stays gray and an image without alpha gets none.
- BMP and QOI store gray as color.
- JPEG has quality 90 and no alpha. It keeps the full color resolution.
- TGA files are not compressed.
- `raw` writes the bytes as they are in memory. It is the only choice for a
  compressed image.
- Only the first mip level is written.

`export_image_code(path, image, name)` writes a Jai file that declares the
image as a constant with every mip level. Load it next to your own code. The
importer needs `mrknlib` in its import path. The constant borrows its pixels
from the program, so copy it before you edit it.

```jai
#load "sky.jai";
editable, error := copy_image(SKY);
```

`name` must be ASCII letters, digits and underscores, must not start with a
digit and must not be a Jai keyword.

## Clipboard

`clipboard_image` needs an open window. It reads a PNG, BMP, JPEG or GIF
picture and prefers PNG, because that keeps alpha. If one kind is damaged it
tries the next. It returns an error if the clipboard holds no image.

## Ownership and errors

Every image comes from `context.allocator`. Free it with `release_image`.
Free the bytes of `encode_image` with `array_free`.

A failed call returns an empty result and an error in temporary storage. It
leaves its arguments as they were and keeps no memory. A failed export of an
invalid image does not touch the file on disk.

Files are read and written through the [file callbacks](files.md), so an
image can come from a package.

A damaged file is an error, not a crash. The size in a header is compared
with the amount of data before memory is allocated, so a few bytes cannot
ask for a large image. Only a GIF may hold small frames on a large empty
area. A file cut at any point is refused. PNG has checksums, so any changed
byte that matters is refused. In other formats a changed byte can give wrong
pixels.

An image can hold at most `MAX_IMAGE_BYTES`, and so can all frames of an
animation together. A read or write needs extra memory while it runs. For
PNG, JPEG, BMP, QOI, PNM and GIF the call first asks the allocator for one
block as large as everything it may need, and gives an error if that fails.
An allocator that then refuses a smaller request still ends the program.

## Differences from raylib

- raylib picks PNG, BMP and other stb formats by content once the type is one
  it knows, and QOI and DDS by the type. It needs the dot in `".png"`. Here
  the content always decides.
- raylib 6.2 leaves out JPEG, TGA, PSD, HDR, PIC and PNM unless you build it
  with their switches. Here they are always included.
- A GIF without its end mark loads in raylib. Here it counts as cut. raylib
  also loads frames with too few or too many pixels, and stops without an error
  at a stray byte after the first frame. Here each is an error.
- `LoadImageAnim` puts all frames in one buffer and drops the delays.
- For a GIF frame to be cleared, raylib restores the pixels from before the
  frame. Here the area becomes transparent, as in web browsers. For a frame
  to be undone, raylib reads the wrong memory. Here the earlier frame returns.
- raylib stops an animation at a frame that reaches past the edge. Here the
  frame is clipped.
- If a GIF names a background color other than the first, raylib fills
  undrawn pixels with it. Here they stay transparent.
- raylib reads a TGA stored from the right as a mirror image, and a palette
  that does not start at 0 with the wrong colors. An index outside the
  palette reads as the first color. Here it is an error.
- raylib refuses a 16-bit PSD with run lengths or gives it wrong pixels. The colors of partly
  transparent PSD pixels can differ by 1, because raylib drops the fraction.
- raylib gives wrong pixels for an HDR file in which only some rows have runs.
  Here each row can have runs or not.
- raylib does not read P2 and P3 files, and does not scale PNM values with a
  maximum below 255.
- raylib swaps red and blue in a 24-bit DDS file stored the usual way, and in
  a 32-bit one stored red first. It reads 555 as 565 and refuses 32-bit files
  without alpha. It reserves too little memory for the small mip levels of a
  compressed file.
- raylib starts at the first byte if the header and pixels of a raw file do
  not fit. Here that is an error.
- `ExportImageToMemory` writes only PNG, and reads other formats as `RGBA8`
  without converting them. `encode_image` writes every format.
- `ExportImage` writes QOI only for `RGB8` and `RGBA8`, turns the 16-bit and
  float formats into `RGBA8`, and drops the alpha of `GRAY_ALPHA8` in a BMP.
- raylib halves the color resolution of its JPEG files and compresses TGA.
- `ExportImageAsCode` writes a C header with the first level and takes the
  names from the file name.
- `GetClipboardImage` reads only the bitmap on Windows, without PNG, and
  needs no window.

[Image guide](pixels.md) · [Image file scenario](../../verification/scenarios/image-files.md)
