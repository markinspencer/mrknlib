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

## Load

The first bytes of a file decide its format, so a PNG named `photo.jpg` loads.
Only TGA files have no such mark. They need the ending `.tga`, or the file type
`"tga"` or `".tga"`.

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
| DDS | Compressed blocks, or color | DXT1, DXT3, DXT5 and uncompressed files, with their smaller sizes |

`load_image_raw` reads pixels that have no format of their own. It skips
`header_size` bytes at the start.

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

This is raylib's gif example. `update_texture` needs the Vulkan renderer.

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
`jpg`, `jpeg`, `qoi` and `raw`.

- More than 8 bits per channel are rounded to 8.
- JPEG files have quality 90 and lose the alpha.
- BMP and QOI files store gray as color.
- `raw` writes the bytes as they are. It is the only choice for a compressed
  image.
- Only the largest size and the first frame are written.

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
data first, so a few wrong bytes cannot ask for a huge image.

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
- `GetClipboardImage` reads only the bitmap on Windows, without alpha.

[Images in memory](pixels.md) ·
[Image file scenario](../../verification/scenarios/image-files.md)
