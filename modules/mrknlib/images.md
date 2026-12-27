# Load image files as textures

Open the window first. `load_texture(file_name)` reads a PNG, JPEG or BMP file
and returns a `Texture2D` and an error. It also writes the error to the log. After
an error the texture is empty. You can correct the file and load it again in the
same window.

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

The loader selects a decoder by the file signature. Each decoder
produces tightly packed RGBA8 rows with the upper-left pixel first.
Alpha is straight and RGB under zero alpha is preserved. The texture
upload preserves channel bytes. Gamma metadata and EXIF orientation
are ignored.

| Format | Encodings and conversion |
| --- | --- |
| BMP | Uncompressed Windows BMP with a 40-byte `BITMAPINFOHEADER`, 24-bit BGR or 32-bit BGRA. Both row orientations are supported. Alpha comes from the fourth byte in a 32-bit BMP and is 255 in a 24-bit BMP. |
| PNG | Grayscale, indexed, RGB, grayscale with alpha and RGBA, including Adam7 interlace. Low-bit-depth samples or palette indexes expand to 8-bit channels. For 16-bit channels the decoder takes the high byte. Alpha comes from the file channel or `tRNS` where present. An animated PNG yields its default image. |
| JPEG | 8-bit Huffman-coded sequential or progressive images. Grayscale is expanded to RGB. RGB, YCbCr, CMYK and YCCK inputs are converted to RGB with alpha 255. The final two file bytes must be the end-of-image marker. The codec may conceal damaged entropy-coded blocks in a stream that ends with this marker. |

Lossless, arithmetic-coded and 12-bit JPEG encodings are outside the
supported set. The color conversion uses the encoded components without
ICC profile transforms. The [rendered file checks](../../verification/scenarios/image-formats.md)
exercise 8-bit RGBA PNG and 8-bit baseline 4:4:4 color JPEG.

PNG and JPEG inputs are limited to 128 MiB on disk, 16384 pixels on
each edge and 16777216 pixels total. The renderer applies its texture
limits too. [Raw RGBA uploads](textures.md#pixels-from-memory) still take
an optional row stride. Call `unload_texture` when finished. The texture
cannot be drawn any more, but what you drew before still appears.

Jacket 0.47.0 supplies the CPU decoder in its bundled
`Extensions/Image` module. Use the [normal Windows toolchain setup](../../README.md#set-up-window-and-graphics-tools)
with the complete Jacket distribution. The package needs SDL3 and the
selected renderer runtime as usual. The decoder adds no native library
or runtime codec installation. The [external sample and verification](../../verification/scenarios/image-formats.md)
show how to build, move, and run a package with both file types.
