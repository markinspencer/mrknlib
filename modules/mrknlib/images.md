# Load image files as textures

Open the window first. `load_texture(file_name)` reads PNG, JPEG, BMP, QOI, PNM,
GIF, TGA, PSD, PIC, HDR, PEP, DDS, KTX, PVR, PKM and ASTC, as
[`load_image`](image-files.md#load) does. It returns a `Texture2D` and an error. It also writes the error to the log.
After an error the texture is empty. You can correct the file and load it again in
the same window.

```jai
load_tile :: (own_file: string = "") -> Texture2D {
    path, error := package_asset_path("tile.png", own_file);
    if error {
        print("%\n", error);
        return .{};
    }
    texture := load_texture(path);
    return texture;
}
```

A path such as `assets/tile.png` starts at the folder you run the program from.
`package_asset_path("tile.png")` finds the file in the folder `assets` beside the
program, also after you move it. If you pass a second path that is not empty,
that one is used. The error names the path that was tried.

The first bytes of the file decide the format. Only TGA and PEP files need their
endings `.tga` and `.pep`. The texture gets 8 bits for red, green, blue and alpha, or
[stays compressed](textures.md#compressed-textures). The color
under a fully transparent pixel stays as it is in the file. Gamma metadata and EXIF
orientation are ignored.

| Format | What the texture shows |
| --- | --- |
| BMP | 1 to 32 bits per pixel, without run lengths. Alpha comes from the fourth byte in a 32-bit BMP and is 255 in the others. If every fourth byte is 0, the file means no transparency, and the picture is opaque. |
| PNG | Grayscale, indexed, RGB, grayscale with alpha and RGBA, including Adam7 interlace. Low-bit-depth samples or palette indexes expand to 8-bit channels. For 16-bit channels the decoder takes the high byte. Alpha comes from the file channel or `tRNS` where present. An animated PNG yields its default image. |
| JPEG | 8-bit Huffman-coded sequential or progressive images with up to 100 scans. Grayscale is expanded to RGB. RGB, YCbCr, CMYK and YCCK inputs are converted to RGB with alpha 255. The file must reach its end-of-image marker. Data after that is ignored. Damaged blocks in front of it may stay hidden. |
| GIF | Up to 16777216 pixels, also in each frame. The first frame. [Play all frames](image-files.md#animations) with `load_image_anim`. |
| HDR | Colors above white are cut off at white. |
| DDS, KTX, PVR | With the smaller sizes that the file has. [What happens to compressed files](textures.md#compressed-textures) |

Lossless, arithmetic-coded and 12-bit JPEG encodings are outside the
supported set. The color conversion uses the encoded components without
ICC profile transforms. The [rendered file checks](../../verification/scenarios/image-formats.md)
exercise 8-bit RGBA PNG and 8-bit baseline 4:4:4 color JPEG.

The file can also come
[from your own archive](files.md#callbacks), and
[pixels from memory](textures.md#pixels-from-memory) need no file. Call
`unload_texture` when finished. The texture cannot be drawn any more, but what you
drew before still appears.

## Large files

The graphics card sets the largest width and height, usually 16384 or 32768
pixels. A larger picture gives an error. Before that, the library reads the whole file
and unpacks the picture in memory, up to [2 GiB](pixels.md#errors-and-limits). The limits
of `v0.2.1` for the size of a PNG or JPEG file, its edges and its pixels no longer apply.
A small file can unpack to a large picture. If your program opens files from strangers,
set limits of your own for the file before you load it and for `width` and `height`
afterwards.

## The decoder

Jacket 0.47.0 supplies the CPU decoder in its bundled
`Extensions/Image` module. Use the [normal Windows toolchain setup](../../README.md#set-up-window-and-graphics-tools)
with the complete Jacket distribution. The package needs SDL3 and the
selected renderer runtime as usual. The decoder adds no native library
or runtime codec installation. The [external sample and verification](../../verification/scenarios/image-formats.md)
show how to build, move, and run a package with both file types.
