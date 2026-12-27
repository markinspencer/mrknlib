# Textures and render textures

A texture is an image on the graphics card. Open the window before you create
or load one. Every call here that can fail returns a reason, and a failed load
or create gives an empty texture.

```jai
player := load_texture("assets/player.png");
defer unload_texture(player);

draw_texture(player, 40, 60);
```

## Load or create

| Call | What it does |
| --- | --- |
| `load_texture(file_name)` | Loads a PNG, JPEG, BMP, GIF, TGA, QOI or another [supported file](images.md). |
| `load_texture_from_image(image)` | Makes a texture from an [image](image-editing.md) in memory. |
| `load_texture_cubemap(image, layout)` | Makes a [cubemap](cubemaps.md) for a shader from an image with six sides, for example a sky. |
| `is_texture_valid(texture)` | True while the texture can be used. |
| `unload_texture(texture)` | Frees the texture and returns `ok, error`. `ok` is `false` if it is empty or already unloaded. |

`Texture2D` has the fields `id`, `width`, `height`, `mipmaps` and `format`.
Copies mean the same texture. After `unload_texture` all of them are invalid.
What you drew in the current frame still appears.

Textures survive a resize of the window. They are gone after `close_window` and
after an error that shuts the renderer down, such as a lost graphics card. A
drawing call then says that the texture is empty or already unloaded. Load
them again and go on.

### From an image

```jai
image, error := gen_image_checked(64, 64, 8, 8, ORANGE, BEIGE);
defer unload_image(image);
tiles := load_texture_from_image(image);
defer unload_texture(tiles);
```

The texture is a copy. You can change or free the image right after the call.

Every uncompressed `PixelFormat` works. The texture itself always stores
`UNCOMPRESSED_R8G8B8A8`, and `tiles.format` says so. Values above 1 in a float
format become 255. Compressed formats return an error. raylib keeps the format of
the image. There `UpdateTexture` takes one byte per pixel for a gray image, here
`update_texture` takes four for every texture from an image.

An image with `mipmaps` above 1 brings its own smaller levels along, for example
after [`image_mipmaps`](image-editing.md#size-and-direction). `tiles.mipmaps` has
the same number. On Direct3D 12 this is the only way to smaller levels for a
[mesh](3d.md#the-texture-on-a-mesh).

### Pixels from memory

Write the pixels and their size into an `Image`. No file and no copy is needed.

```jai
pixels := u8.[255, 0, 0, 255,   0, 0, 255, 255];
flag, error := load_texture_from_image(.{data = pixels, width = 2, height = 1});
```

Supply four bytes per pixel in the order red, green, blue, alpha, with the top
row first and without gaps between the rows. Set `format` for
[other pixels](pixels.md#formats). You can free them as soon as the call returns.

Alpha is straight. Do not multiply the colors by it. The library stores the
bytes as they are, without gamma conversion.

### Rows with gaps

Some programs give you rows with unused bytes at the end. The distance from the start of one
row to the next is often called stride or pitch. Copy the used part of each row into an
image. Here a `stride` of 0 stands for rows without gaps:

```jai
texture_with_gaps :: (pixels: [] u8, width: int, height: int, stride: int) -> Texture2D, string {
    image, error := gen_image_color(width, height, BLANK);
    defer unload_image(image);
    if error return .{}, error;
    row_bytes := width * 4;
    pitch := ifx stride == 0 then row_bytes else stride;
    if pitch < row_bytes || !pixels.data || pixels.count < row_bytes ||
       (pixels.count - row_bytes) / pitch < height - 1 {
        return .{}, "Supply a full row of RGBA pixels for every row of the image.";
    }
    for 0..height - 1 {
        row := array_view(pixels, it * pitch, row_bytes);
        memcpy(image_row(image, it).data, row.data, row.count);
    }
    texture:, error = load_texture_from_image(image);
    return texture, error;
}
```

If you want [smaller levels](#averages-on-both-renderers), make them in `image` before
`load_texture_from_image`.

### Smaller levels

A texture that is drawn much smaller than it is flickers and loses details.
Smaller copies of the picture, the mip levels, help with that.

```jai
floor := load_texture("floor.png");
gen_texture_mipmaps(*floor);
```

`gen_texture_mipmaps(*texture)` makes all levels from the full-size picture and
sets `mipmaps`. The handle stays the same. It returns `ok, error` and needs the
Vulkan renderer. It waits for the graphics card, so call it while loading.

It works for render textures too. After you draw into one or change a texture,
the smaller levels still show the old picture until you call it again.

Each level has half the width and height of the one before, rounded down, until
both are 1. Each pixel is the average of the box it covers, rounded to the
nearest byte with halves up. For an odd size the last box takes the extra pixel.
Colors are averaged as stored, without regard to alpha.

A 64 by 64 texture grows from 16,384 to 21,844 bytes. `draw_texture` uses the
smaller levels only after [`set_texture_filter`](#filter).

### Averages on both renderers

[`image_mipmaps`](image-editing.md#size-and-direction) works on both renderers, but it
resizes smoothly and gives slightly other colors. A row of eight pixels, the first one
with red 255 and the rest black, starts with red 128, 64 and 32 in the smaller levels of
`gen_texture_mipmaps`. With `image_mipmaps` it is 128, 62 and 29.

If you need the averages on Direct3D 12 too, let `image_mipmaps` make the room and write
the levels yourself. This procedure gives the bytes of `gen_texture_mipmaps`:

```jai
average_levels :: (image: Image) {
    for 1..image.mipmaps - 1 {
        large, small := image_level(image, it - 1), image_level(image, it);
        for y: 0..small.height - 1 for x: 0..small.width - 1 {
            left, right := x * large.width / small.width, (x + 1) * large.width / small.width;
            top, bottom := y * large.height / small.height, (y + 1) * large.height / small.height;
            count := (right - left) * (bottom - top);
            for channel: 0..3 {
                sum := count / 2;
                for from_y: top..bottom - 1 for from_x: left..right - 1 {
                    sum += large.data[(from_y * large.width + from_x) * 4 + channel];
                }
                small.data[(y * small.width + x) * 4 + channel] = xx (sum / count);
            }
        }
    }
}
```

It expects four bytes per pixel, so choose that format first:

```jai
image, error := load_image("floor.png");
defer unload_image(image);
image_format(*image, .UNCOMPRESSED_R8G8B8A8);
image_mipmaps(*image);
average_levels(image);
floor := load_texture_from_image(image);
```

You can also put finished levels behind the picture in `data`, from large to small, and
write their number into `mipmaps`:

```jai
reds := u8.[255, 0, 0, 0, 0, 0, 0, 0,   128, 0, 0, 0,   64, 0,   32];
pixels: [reds.count] Color;
for * pixels it.* = .{reds[it_index], 0, 0, 255};
row := load_texture_from_image(.{data = .{size_of(type_of(pixels)), xx pixels.data}, width = 8, height = 1, mipmaps = 4});
```

## Change the pixels

| Call | What it does |
| --- | --- |
| `update_texture(texture, pixels)` | Replaces the whole picture. |
| `update_texture(texture, rec, pixels)` | Replaces the part `rec`, in pixels from the top left corner. |

```jai
noise: [32 * 32] Color;
screen := load_texture_from_image(.{data = .{size_of(type_of(noise)), xx noise.data}, width = 32, height = 32});

while !window_should_close() {
    for * noise {
        gray := cast(u8) get_random_value(0, 255);
        it.* = .{gray, gray, gray, 255};
    }
    update_texture(screen, .{size_of(type_of(noise)), xx noise.data});

    begin_drawing();
    draw_texture(screen, .{0, 0, 32, 32}, .{0, 0, 320, 320}, .{}, 0);
    end_drawing();
}
```

- Supply four bytes per pixel, top row first and without gaps between the rows.
  Only [one kind of render texture](#colors-above-white) takes eight.
  Fractions in `rec` are dropped. The rest of the texture stays as it is.
- The size and the handle never change. Load a new texture for another size.
- You can call it anywhere, also between two drawings of one frame. Drawings
  from before the call show the old pixels.
- Only the full-size level changes. Call `gen_texture_mipmaps` again afterwards if
  you use smaller levels.
- For a render texture, supply straight alpha as for any other. If the window
  already shows it in the current frame, change it after `end_drawing`. A render
  texture without a picture needs a whole update first.
- `update_texture` returns `ok, error`. After an error the old picture stays. The
  part must lie inside the texture, and the pixels must be enough for it.
- A successful `update_texture`, `gen_texture_mipmaps` or `load_image_from_texture`
  can carry out the drawings into render textures so far, and `cancel_frame`
  cannot take those back. A refused call changes nothing.
- This needs the Vulkan renderer.

## Read a texture back

`load_image_from_texture(texture)` copies the pixels of a texture into an
[image](image-editing.md). You own the image. Free it with `unload_image`.

This draws a badge once and saves it, without a frame. It needs Vulkan:

```jai
badge := load_render_texture(64, 64);
begin_texture_mode(badge);
clear_background(BLANK);
draw_circle(32, 32, 30, GOLD);
end_texture_mode();

image, error := load_image_from_texture(badge.texture);
defer unload_image(image);
if !error export_image(image, "badge.png");
```

Direct3D 12 can read a render texture only after the next `end_drawing`.

- The top row comes first, also for render textures. Do not flip the image.
- The image has the `format` of the texture and only its full-size level.
- A loaded texture comes back byte for byte.
- A render texture comes back with straight alpha. Where alpha is zero, the
  pixel is black. Dark or nearly transparent colors can differ by a step.
- The program waits for the graphics card. Do not read large textures in every
  frame.

A failed call returns an empty image and a reason, and prints the reason:

| Error | What to do |
| --- | --- |
| `Provide a live texture. This one is empty or already unloaded.` | Load it first. |
| `This is the depth of a render texture. ...` | Use `target.texture`. The [depth](#the-depth-of-a-render-texture) can only be drawn. |
| `This render texture has no contents. Draw into it after begin_texture_mode() first.` | A new render texture has no picture yet. |
| `Call end_texture_mode() before reading this render texture.` | You are still drawing into it. |
| `The window shows an earlier picture of a render texture that was drawn again in this frame. Call end_drawing() first.` | Read it after the frame, or draw it to the window after its last change. |
| `This render texture was drawn in the current frame. Read or change it after end_drawing(). ...` | Only on Direct3D 12. |

## Take a screenshot

```jai
if is_key_pressed(.F12) take_screenshot("screenshot.png");
```

`take_screenshot(file_name)` saves what the window shows and returns `ok, error`.
The ending of the name chooses the format: `png`, `bmp`, `tga`, `jpg` or `qoi`. A
file with the same name is replaced.

A relative name belongs to the folder that was the working directory when the
window opened, as in raylib. It stays the same if the program changes its working
directory later.

`load_image_from_screen()` returns the same picture as `image, error`. It has one
pixel for every pixel of the window, starts with the top row, and its alpha is
always 255. Free it with `unload_image(image)`.

- Both calls give the last frame that the window has shown. Between
  `begin_drawing` and `end_drawing` that is the frame before. raylib reads the
  unfinished frame there.
- They also work while the window is fullscreen, minimized or behind another
  window. After a change of size, the picture has the new size from the next
  frame on.
- Before the first frame of a window they return an error. They return another one
  if the renderer had to restart after an error. The last picture is gone then,
  and the next frame gives a new one.
- An error is also printed.
- raylib saves a screenshot by itself when F12 is pressed. Here your program
  decides, as in the example.
- raylib refuses a file name with an apostrophe. Here it is allowed.
- A program that contains one of these calls copies every frame on the graphics
  card and keeps two copies there. So does one with `play_automation_event`, which
  can [play a screenshot](recording.md#play-a-new-window-size). Other programs do
  not.
- This needs the Vulkan renderer.

The [screenshot checks](../../verification/scenarios/reading-window.md) compare the
picture with the window.

## Draw a texture

| Call | What it does |
| --- | --- |
| `draw_texture(texture, x, y, tint)` | Top left corner at `x, y`. |
| `draw_texture(texture, position, tint)` | The same with a `Vector2`. |
| `draw_texture(texture, position, rotation, scale, tint)` | Scaled and turned around the top left corner. |
| `draw_texture(texture, source, position, tint)` | The part `source` at its own size. |
| `draw_texture(texture, source, dest, origin, rotation, tint)` | The part `source`, stretched to the size of `dest`. |

In the last form, `origin` is a point inside `dest`, measured from its top left
corner in window units. It lands on `dest.x, dest.y`, and the texture turns
around it. To turn a picture around its middle, use half the size of `dest`.

```jai
draw_texture(player, .{0, 0, 16, 16}, .{400, 225, 64, 64}, .{32, 32}, angle);
```

`rotation` is in degrees, clockwise. `tint` is `WHITE` if you leave it out. It
multiplies each channel, so `.{255, 255, 255, 128}` makes the texture half
transparent.

A negative width or height in `source` mirrors the part. The sign of a size in
`dest` does not matter. Numbers that are not finite return an error. After an
error you can go on drawing in the same frame.

`source` may be larger than the texture or cross its edge. The
[wrap mode](#wrap) decides what appears there. Direct3D 12 returns an error
instead.

## Frames and buttons of any size

`draw_texture_npatch` stretches a picture but keeps its borders. A window frame
or a button keeps its corners at any size.

```jai
info := NPatchInfo.{source = .{0, 0, 48, 48}, left = 12, top = 12, right = 12, bottom = 12};
draw_texture_npatch(button, info, .{100, 80, 300, 60}, .{}, 0);
```

`left`, `top`, `right` and `bottom` are the borders of `source` in pixels. The
corners keep their size. The edges stretch in one direction, the middle in both.
`dest`, `origin`, `rotation` and `tint` work as in `draw_texture`.

| Layout | What it does |
| --- | --- |
| `.NINE_PATCH` | Stretches both ways. The start value |
| `.THREE_PATCH_HORIZONTAL` | Stretches the width only. The height is that of `source`, and `top`, `bottom` and `dest.height` do not count. |
| `.THREE_PATCH_VERTICAL` | Stretches the height only. The width is that of `source`, and `left`, `right` and `dest.width` do not count. |

- If `dest` is smaller than two borders together, both shrink in proportion and
  show only their outer part. Nothing is left of the middle.
- A `dest` narrower or lower than 1 draws nothing.
- A negative width or height in `source` mirrors the whole patch with its
  borders.
- Negative borders return an error.

## Filter

The filter decides how a texture looks when it is drawn larger or smaller. It
belongs to the texture, stays until you change it and counts from the next
drawing on.

```jai
map := load_texture("map.png");
gen_texture_mipmaps(*map);
set_texture_filter(map, .TRILINEAR);
```

| Filter | Look | Good for |
| --- | --- | --- |
| `.POINT` | The nearest pixel, with sharp edges. The start value, except for a [cubemap](cubemaps.md#smooth-and-blurred-sides) | Pixel art, drawings at full size |
| `.BILINEAR` | A smooth mix of the four nearest pixels | Enlarged or turned pictures |
| `.TRILINEAR` | As `.BILINEAR`, and a mix of the two smaller levels that fit best | Pictures that shrink a lot |
| `.ANISOTROPIC_4X`, `_8X`, `_16X` | As `.TRILINEAR`, but with up to 4, 8 or 16 samples along the axis that shrinks more | Pictures squeezed in one direction |

- Call `set_texture_filter` after `gen_texture_mipmaps`. A filter set earlier
  goes on using the full-size picture only.
- With smaller levels, `.POINT` and `.BILINEAR` take the one that fits best.
- Without smaller levels, `.TRILINEAR` looks like `.BILINEAR` and prints a
  warning.
- An image that brings its own smaller levels starts with `.TRILINEAR`.
- [Meshes](3d.md#the-texture-on-a-mesh) follow the filter and the wrap mode too.
  [Lit meshes](lighting.md#one-light-on-both-renderers) have a filter argument of their own. Text always stays
  sharp.

No filter reads pixels outside of `source`, so you can enlarge one picture of an
atlas without a trace of its neighbors. This differs from raylib,
where `.BILINEAR` blends them in at the edges, or the opposite edge of the
texture. To blend repeated edges, use a `source` that reaches beyond the texture.
In the smaller levels neighbors can still show, because each pixel there is an
average of several.

## Wrap

The wrap mode decides what a `source` shows beyond the edges of the texture. It
belongs to the texture like the filter.

```jai
set_texture_wrap(grass, .REPEAT);
draw_texture(grass, .{scroll, 0, 800, 450}, .{0, 0});
```

This fills a window of 800 by 450 with grass that moves when `scroll` grows. A
picture of 100 by 100 pixels appears eight times side by side.

| Wrap mode | Beyond the edge |
| --- | --- |
| `.REPEAT` | The texture starts again. The start value |
| `.CLAMP` | The outer pixels go on. |
| `.MIRROR_REPEAT` | The texture appears mirrored, then normal again, and so on. |
| `.MIRROR_CLAMP` | The texture appears mirrored once, then its outer pixels go on. |

`set_texture_filter` and `set_texture_wrap` return `ok, error`. They need a live
texture. For a render texture use `target.texture`. `resize_render_texture` keeps
both settings.

On Direct3D 12 the two settings change [meshes](3d.md#the-texture-on-a-mesh) only, and
2D pictures stay sharp. The anisotropic filters and the mirrored wrap modes return an
error there.

## Render textures

You can draw into a render texture and then use it like any other texture.

```jai
small := load_render_texture(160, 90);
defer unload_render_texture(small);

while !window_should_close() {
    begin_texture_mode(small);
    clear_background(SKYBLUE);
    draw_circle(80, 45, 20, GOLD);
    end_texture_mode();

    begin_drawing();
    clear_background(BLACK);
    draw_texture(small.texture, .{0, 0, 160, 90}, .{0, 0, 800, 450}, .{}, 0);
    end_drawing();
    reset_temporary_storage();
}
```

| Call | What it does |
| --- | --- |
| `load_render_texture(width, height)` | Creates a `RenderTexture2D`. |
| `load_render_texture(width, height, .UNCOMPRESSED_R16G16B16A16)` | The same for [colors above white](#colors-above-white). |
| `begin_texture_mode(target)` | Sends all drawing to the texture. |
| `end_texture_mode()` | Goes back to the window. |
| `resize_render_texture(target, width, height)` | Returns a new, empty target of the same format and unloads the old one. If it fails, the old one stays. |
| `is_render_texture_valid(target)` | True while the target can be used. |
| `unload_render_texture(target)` | Frees it. End the texture mode first. |

- Call `begin_texture_mode` before or after `begin_drawing`, but not inside
  another texture mode or a 3D view.
- The picture stays from frame to frame, and new drawings go on top of it. Call
  `clear_background` when you want to start over. A new target is transparent.
  Direct3D 12 cannot keep the picture yet. There every `begin_texture_mode` needs
  a `clear_background` before the first drawing.
- Positions are pixels of the texture, from its top left corner.
  `get_render_width()` returns its width meanwhile.
- `target.texture` is the picture. It is not upside down. raylib programs draw
  it with a negative height, so leave the minus out when you port one.
- You cannot draw a target into itself, or before its first `begin_texture_mode`.
- If a frame is discarded, the target keeps the picture from before, unless a
  successful change or reading of a texture has already carried out its drawings.
- While the window is minimized, only drawings for the window are ignored. A
  target still gets its drawings. Direct3D 12 ignores both, also while the window is
  hidden.
- A target starts without a camera, clip, blend mode or effect. After
  `end_texture_mode` the ones from before are active again.

This paints with the mouse. The target keeps every stroke:

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(800, 450, "Paint");
    defer close_window();
    set_target_fps(120);
    canvas := load_render_texture(800, 450);
    defer unload_render_texture(canvas);
    begin_texture_mode(canvas);
    clear_background(RAYWHITE);
    end_texture_mode();

    while !window_should_close() {
        begin_drawing();
        begin_texture_mode(canvas);
        if is_mouse_button_down(.LEFT) draw_circle(get_mouse_position(), 8, MAROON);
        if is_key_pressed(.C) clear_background(RAYWHITE);
        end_texture_mode();
        draw_texture(canvas.texture, 0, 0);
        end_drawing();
        reset_temporary_storage();
    }
}
```

The library stores the colors multiplied by alpha, so that transparent pictures
blend correctly later.

### The depth of a render texture

`target.depth` is a texture of its own, as in raylib. It shows how far away the
things in the [3D view](3d.md#draw-into-a-render-texture) of this target are:

```jai
draw_texture(target.depth, 0, 0);
```

Only red is used. It is 0 on the near plane and 255 on the far plane and where
nothing was drawn. An orthographic camera shows distances evenly. With a perspective
camera most of the picture is nearly 255, so bring the planes closer with
[`set_clip_planes`](cameras.md#near-and-far).

- The depth has the size of the target and the format `UNCOMPRESSED_R32`. It takes
  memory only from the first call that needs it. That is a 3D view in the target, a
  drawing of the depth or a change of its filter or wrap. It takes 4 bytes per pixel,
  or 2 if the graphics card has no finer depth to offer. A new depth is 255 everywhere.
- It stays from frame to frame. `clear_background` in the target clears it.
- You can also draw it on a mesh, there with the filter `.POINT` only, and set its
  filter and wrap. It cannot be changed or loaded as an image.
- While you draw into the target, neither of its two textures can be drawn.
- `is_texture_valid(target.depth)` is true while the target lives.
- `unload_render_texture(target)` frees both textures, and `unload_texture(target.depth)`
  returns `false`. `resize_render_texture` returns a target with a new depth.
- This needs the Vulkan renderer. On Direct3D 12 a call that needs the depth returns
  `false`.

### Colors above white

A normal render texture stops at 255. If three lights add up to more, the excess
is lost. A target with `UNCOMPRESSED_R16G16B16A16` keeps it, up to 65504 times
as bright as 255. Draw it darker with `tint` to see the difference:

```jai
lights := load_render_texture(800, 450, .UNCOMPRESSED_R16G16B16A16);

begin_texture_mode(lights);
clear_background(BLACK);
begin_blend_mode(.ADDITIVE);
for 0..4 draw_circle(xx (300 + it * 50), 225, 120, ORANGE);
end_blend_mode();
end_texture_mode();

draw_texture(lights.texture, 0, 0, .{70, 70, 70, 255});
```

- It also keeps faint and nearly transparent colors more exactly.
- Each pixel takes 8 bytes instead of 4, four `float16` in the order red, green,
  blue, alpha. 1 stands for 255. `update_texture` expects such pixels, and
  `load_image_from_texture` returns them.
- Alpha never counts as more than 1.
- The window still shows everything above 255 as 255.
- Other formats return an error. This needs the Vulkan renderer.

The [render texture example](../../examples/targets.jai) draws one picture
twice.

## Draw calls and order

Later drawings cover earlier ones. Neighboring rectangles, lines and circles
share one draw command, and so do neighboring uses of the same texture. Text of
one font counts as one texture. Changing the texture or the render texture
starts a new command. For many sprites, put them into one image and draw
parts of it.

`frame_stats()` returns `native_draws`, the number of draw commands of the last
frame, and `rectangle_calls`, the number of rectangles you asked for.

The [texture](../../verification/scenarios/textures.md),
[sprite](../../verification/scenarios/sprites.md) and
[render texture](../../verification/scenarios/targets.md) scenarios check the
pixels on both renderers.
