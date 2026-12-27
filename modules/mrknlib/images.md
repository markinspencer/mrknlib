# Load image files as textures

Import `mrknlib` and open a window on the main thread before calling
`load_texture(path)`. It returns a `Texture` and an empty string on
success, or a zeroed texture and a diagnostic on failure. Read the
diagnostic before resetting temporary storage. You can correct a file
and load it again in the same window.

```jai
m :: #import "mrknlib";

load_tile :: (override_path: string = "") -> m.Texture, string {
    path, error := m.package_asset_path("tile.png", override_path);
    if error return .{}, error;
    return m.load_texture(path);
}
```

The path is nonempty UTF-8 without null bytes. A relative path passed
directly to `load_texture` starts in the working directory. Use
`package_asset_path` to locate a file under `assets` beside the executable,
including after moving the package. A nonempty override wins. Use an
absolute override to make it independent of the working directory.
A failed load names the attempted path and ends the search.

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
an optional row stride. Call `release_texture` when finished. A released
handle is stale immediately and any sprites queued before release still draw.

Jacket 0.47.0 supplies the CPU decoder in its bundled
`Extensions/Image` module. Use the [normal Windows toolchain setup](../../README.md#set-up-window-and-graphics-tools)
with the complete Jacket distribution. The package needs SDL3 and the
selected renderer runtime as usual. The decoder adds no native library
or runtime codec installation. The [external sample and verification](../../verification/scenarios/image-formats.md)
show how to build, move, and run a package with both file types.
