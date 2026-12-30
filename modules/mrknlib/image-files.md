# Load and save images

These calls read and write files as an [`Image`](pixels.md) in memory. Only
`get_clipboard_image` needs a window. To load a picture straight to the graphics
card, use [`load_texture`](images.md).

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := gen_image_color(3, 2, SKYBLUE);
    if error { print("%\n", error); return; }
    defer unload_image(image);
    image_draw_pixel(*image, 0, 0, RED);

    exported, export_error := export_image(image, "sky.png");
    if !exported return;

    loaded, load_error := load_image("sky.png");
    if load_error return;
    defer unload_image(loaded);
    print("% by %, first pixel %\n", loaded.width, loaded.height, get_image_color(loaded, 0, 0));
}
```

This prints `3 by 2, first pixel {230, 41, 55, 255}`.

| raylib | Jai |
| --- | --- |
| `LoadImage` | `image, error := load_image(file_name);` |
| `LoadImageRaw` | `image, error := load_image_raw(file_name, width, height, format, header_size);` |
| `LoadImageAnim` | `image, frames, error := load_image_anim(file_name);` |
| `LoadImageAnimFromMemory` | `image, frames, error := load_image_anim_from_memory(file_type, file_data);` |
| `LoadImageFromMemory` | `image, error := load_image_from_memory(file_type, file_data);` |
| `UnloadImage` | `unload_image(image);` |
| `ExportImage` | `ok, error := export_image(image, file_name);` |
| `ExportImageToMemory` | `file_data, error := export_image_to_memory(image, file_type);` |
| `ExportImageAsCode` | `ok, error := export_image_as_code(image, file_name);` |
| `GetClipboardImage` | `image, error := get_clipboard_image();` |
| Not in raylib | `ok, error := image_decompress(*image);` |

## Load

The first bytes of a file decide its format, so a PNG named `photo.jpg` loads.
Only TGA and PEP files have no such mark. They need the ending `.tga` or `.pep`, or
a file type such as `"tga"` or `".tga"`.

| Format | What you get | What is read |
| --- | --- | --- |
| PNG | Gray or color with 8 bits, with alpha if the file has it | Everything. A 16-bit channel keeps its high byte. |
| JPEG | Gray or color | Baseline and progressive files |
| BMP | Color, with alpha in 32-bit files | 1 to 32 bits per pixel, without run lengths |
| QOI | Color, with alpha if the file has it | Everything |
| PNM | Gray or color | P2, P3, P5 and P6 |
| GIF | Color with alpha | The first frame. `load_image_anim` reads all of them. |
| TGA | Gray or color, with alpha if the file has it | Gray, color and palettes, also with run lengths |
| PSD | Color with alpha | The merged picture of an RGB file with 8 or 16 bits per channel |
| PIC | Color, with alpha if the file has it | Softimage files with 8 bits per channel |
| HDR | `UNCOMPRESSED_R32G32B32` | Radiance files. Values can be above 1. |
| PEP | Color with alpha | Pictures with up to 256 colors and 4096 pixels on an edge |
| DDS | [Compressed blocks](#compressed-pictures), or color | DXT1, DXT3, DXT5 and uncompressed files, with their smaller sizes |
| KTX | Compressed blocks, or the stored format | KTX 1 files in every [`PixelFormat`](pixels.md#formats), with their smaller sizes |
| PVR | Compressed blocks, or the stored format | PVR 3 files with PVRT, ETC, DXT or ASTC blocks or whole numbers per channel, with their smaller sizes |
| PKM | Compressed blocks | ETC1, ETC2 RGB and ETC2 RGBA |
| ASTC | Compressed blocks | Blocks of 4 by 4 and 8 by 8 pixels |

`load_image_raw` reads pixels that have no format of their own. It skips
`header_size` bytes at the start.

## Compressed pictures

DDS, KTX, PVR, PKM and ASTC files usually hold blocks for the graphics card. A block of
4 by 4 pixels takes 8 or 16 bytes instead of 64. `load_image` returns the blocks as they
are, and `image.format` names them. You can copy such an image, save it as KTX and make a
texture from it. [`load_texture`](textures.md#compressed-textures) reads the same files
and keeps them small on the graphics card.

`image_decompress(*image)` turns the blocks into normal pixels,
`UNCOMPRESSED_R8G8B8A8`, in every stored size. Then all other image calls work. It
unpacks DXT and ETC. For ASTC and PVRT it returns an error and the image stays as it is.
An image that already has normal pixels does not change.

Put a DDS file with DXT blocks beside this program as `rock.dds`. The program saves it in
two other formats and shows it:

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    image, error := load_image("rock.dds");
    if error { print("%\n", error); return; }
    defer unload_image(image);
    print("% by % pixels in %\n", image.width, image.height, image.format);
    export_image(image, "rock.ktx");

    unpacked, unpack_error := image_decompress(*image);
    if !unpacked { print("%\n", unpack_error); return; }
    export_image(image, "rock.png");

    init_window(800, 450, "Compressed texture");
    defer close_window();
    set_target_fps(60);
    rock, texture_error := load_texture("rock.ktx");
    if texture_error return;
    defer unload_texture(rock);
    print("On the graphics card it is %\n", rock.format);

    while !window_should_close() {
        begin_drawing();
        clear_background(RAYWHITE);
        draw_texture(rock, 20, 20);
        end_drawing();
        reset_temporary_storage();
    }
}
```

With a file of 256 by 256 pixels it prints `256 by 256 pixels in COMPRESSED_DXT1_RGBA` and
`On the graphics card it is COMPRESSED_DXT1_RGBA`.

The library cannot make blocks from normal pixels. Use a tool such as `texconv`, `etcpak`
or `astcenc` for that. These files give an error: KTX 2, KTX with the highest byte first,
DDS with a `DX10` header, and KTX or PVR with a cubemap or several layers. A DDS file with the
six sides of a cubemap gives only its first side, as in raylib.

## Animations

`load_image_anim` puts all frames of a GIF one after the other into `image.data`.
`width` and `height` are the size of one frame. Load a texture from the image,
which shows the first frame, and give it the pixels of the next frame when it is
time:

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "GIF player");
    defer close_window();
    set_target_fps(60);

    frames_of_scarfy, frame_count, error := load_image_anim("scarfy_run.gif");
    if error return;
    defer unload_image(frames_of_scarfy);
    texture := load_texture_from_image(frames_of_scarfy);
    defer unload_texture(texture);

    frame_size := cast(s64) frames_of_scarfy.width * frames_of_scarfy.height * 4;
    current_frame, frame_counter := 0, 0;
    FRAME_DELAY :: 8;

    while !window_should_close() {
        frame_counter += 1;
        if frame_counter >= FRAME_DELAY {
            frame_counter = 0;
            current_frame = (current_frame + 1) % frame_count;
            update_texture(texture, array_view(frames_of_scarfy.data, frame_size * current_frame, frame_size));
        }

        begin_drawing();
        clear_background(RAYWHITE);
        draw_texture(texture, 20, 20);
        end_drawing();
        reset_temporary_storage();
    }
}
```

This is raylib's gif example.

A GIF stores how long each frame stays. Pass an array to get these times in
seconds, and free it afterwards:

```jai
delays: [..] float32;
defer array_free(delays);
image, frame_count, error := load_image_anim("scarfy_run.gif", *delays);
```

`delays[0]` belongs to the first frame. If the load fails, the array stays empty.

A file with a still picture gives one frame and a delay of 0. It keeps the format
of `load_image`. The frames of a GIF are always `UNCOMPRESSED_R8G8B8A8`, and
pixels that no frame has drawn yet are transparent.

## Save

`export_image` takes the format from the ending of the file name, and
`export_image_to_memory` from `file_type`. Both write `png`, `bmp`, `tga`,
`jpg`, `jpeg`, `qoi`, `pep`, `ktx` and `raw`.

- More than 8 bits per channel are rounded to 8.
- JPEG files have quality 90 and lose the alpha.
- BMP and QOI files store gray as color.
- PEP files are very small for pixel art. An image with more than 256 colors or 4096
  pixels on an edge gives an error.
- KTX files keep the format, also a compressed one, and all stored sizes.
- `raw` writes the bytes as they are.
- A compressed image can only become a KTX or a raw file. Call `image_decompress` first
  for the others.
- Only the largest size and the first frame are written, except for KTX.

Free the bytes of `export_image_to_memory` with `array_free`.

### As Jai code

`export_image_as_code(image, "sky.jai")` writes a file that builds the image into
your program. The constant has the name of the file in capitals and ends in
`_IMAGE`:

```jai
#load "sky.jai";

sky := load_texture_from_image(SKY_IMAGE);
```

The image borrows its pixels from the program. Use `image_copy(SKY_IMAGE)` if you
want to change it. The file imports `mrknlib` itself.

## Clipboard

`get_clipboard_image()` returns the picture that another program copied. It reads
PNG, BMP, JPEG and GIF, and takes PNG first because it keeps the alpha. It
returns an error if the clipboard holds no picture or no window is open.

## Errors and memory

Free every image with `unload_image`. A failed call returns an empty image and a
reason, and frees everything it used.

A damaged or cut file gives an error and not a crash. The calls that take a file
name put it into the error. The size in the file is compared with the amount of
data first, so a few wrong bytes cannot ask for a huge image. A PEP file does not tell how
much data its pixels need. A damaged one can take about 50 MB before it fails. The largest
ones, 4096 by 4096 pixels with 256 colors, load in about 2 seconds with `-o` and in more
than 10 with `-very_debug`.

A PNM file with its numbers as text (P2 and P3) can still load if it was cut
inside its last number. The format does not mark its end, so the last value is
wrong.

An image can hold `MAX_IMAGE_BYTES`. A GIF and each of its frames can have up to
16777216 pixels, and all frames of its animation together can hold 1 GiB. That is
enough for 129 frames of 1920 by 1080 pixels, and takes about twice the memory of its
frames while it loads, and about 500 bytes more for each frame. A frame that is larger
than the GIF counts with its own size.

A JPEG can have up to 100 scans. A progressive file stores its picture in several
scans, usually about ten.

Files go through the [file callbacks](files.md#callbacks), so images can come from
a package.

## Differences from raylib

- raylib picks some formats by the ending and leaves out JPEG, TGA, PSD, HDR, PIC
  and PNM unless you build it with their switches. Here the content decides, and
  all formats are always there.
- raylib drops the frame times of a GIF. It also loads a GIF without its end
  mark, and frames with too few pixels. Here these are errors.
- After a GIF frame that asks to be cleared, the area becomes transparent, as in
  web browsers. raylib restores the pixels from before the frame.
- raylib mirrors a TGA file that is stored from the right, swaps red and blue in
  some DDS files and gives wrong pixels for some 16-bit PSD and mixed HDR files.
- `ExportImageToMemory` writes only PNG. `ExportImage` drops the alpha of a gray
  image in a BMP and halves the color resolution of a JPEG.
- `ExportImageAsCode` writes a C header.
- raylib reads KTX, PKM, PVR, ASTC and PEP only if you build it with their switches. From
  KTX it reads only ETC1 and ETC2, from PVR only PVRT and uncompressed pixels, both without
  the smaller sizes. It rounds the size of a PKM up to whole blocks. Here the size is the one
  of the picture. It leaves out the last blocks of an ASTC picture whose width or height is no
  multiple of the block.
- The KTX files of raylib lack 4 bytes for each stored size and leave out the byte order. Here
  they load with the largest size, and the missing bytes become zeros. The KTX files of this
  library are complete.
- raylib makes the first color of every PEP transparent, and releases the pixels before
  it returns them. It saves more than 256 colors with wrong pixels. A picture with
  only black and white that starts with white comes back inverted from its file. Here the
  pixels stay as they are.
- `GetClipboardImage` reads only the bitmap on Windows, without alpha.

[Images in memory](pixels.md) ·
[Image file scenario](../../verification/scenarios/image-files.md) ·
[Texture file scenario](../../verification/scenarios/texture-files.md)
