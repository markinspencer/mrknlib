# Textures, render textures and effects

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
| `load_texture(file_name)` | Loads a PNG, JPEG or BMP file. [Supported files](images.md) |
| `create_texture(width, height, pixels, stride)` | Takes RGBA bytes from memory. |
| `create_texture_with_mipmaps(width, height, pixels, stride)` | The same with smaller copies for `.TRILINEAR` [meshes](3d.md#choose-a-texture-filter). |
| `is_texture_valid(texture)` | True while the texture can be used. |
| `unload_texture(texture)` | Frees the texture. Returns `false` and a reason if it is empty or already unloaded. |

`Texture2D` has the fields `id`, `width`, `height`, `mipmaps` and `format`.
Copies mean the same texture. After `unload_texture` all of them are invalid.
What you drew in the current frame still appears.

Textures survive a resize of the window. They are gone after `close_window` and
after an error that shuts the renderer down, such as a lost graphics card. A
drawing call then says that the texture is empty or already unloaded. Load
them again and go on.

### Pixels from memory

Supply four bytes per pixel in the order red, green, blue, alpha, with the top
row first. You can free them as soon as the call returns.

`stride` is the number of bytes from one row to the next. Leave it out for rows
without gaps. Otherwise it must be at least `4 * width`. The last row needs only
its own pixels.

Alpha is straight. Do not multiply the colors by it. The library stores the
bytes as they are, without gamma conversion.

### Generate mipmaps

Each level has half the width and height of the one before, rounded down, until
both are 1. Each pixel is the average of the box it covers, rounded to the
nearest byte with halves up. For an odd size the last box takes the extra pixel.
Colors are averaged as stored, without regard to alpha.

A 64 by 64 texture grows from 16,384 to 21,844 bytes. `draw_texture` always
uses the full-size level.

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
`dest` does not matter. Enlarged pixels keep sharp edges, and neighbors of
`source` never bleed in.

`source` must lie inside the texture. Repeating a texture is not supported yet
and returns an error. So do numbers that are not finite. After an error you can
go on drawing in the same frame.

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
| `begin_texture_mode(target)` | Sends all drawing to the texture. |
| `end_texture_mode()` | Goes back to the window. |
| `resize_render_texture(target, width, height)` | Returns a new, empty target and unloads the old one. If it fails, the old one stays. |
| `is_render_texture_valid(target)` | True while the target can be used. |
| `unload_render_texture(target)` | Frees it. End the texture mode first. |

- Call `begin_texture_mode` before or after `begin_drawing`, but not inside
  another texture mode or a 3D view.
- Call `clear_background` first each time. Drawing on top of the old picture is
  not supported yet.
- Positions are pixels of the texture, from its top left corner.
  `get_render_width()` returns its width meanwhile.
- `target.texture` is the picture. It is not upside down. raylib programs draw
  it with a negative height, so leave the minus out when you port one.
- You cannot draw a target into itself, or before anything was drawn into it.
- The picture stays from frame to frame. If a frame is discarded, the target
  keeps the picture from before.

The library stores the colors multiplied by alpha, so that transparent pictures
blend correctly later. Reading them back can change dark or nearly transparent
colors by a step.

The [render texture example](../../examples/targets.jai) draws one picture
twice.

## Color effects

An effect runs a small shader for everything between `begin_effect` and
`end_effect`. You pass it four numbers.

```jai
begin_effect(.[1, 0.5, 0.25, 1]);
draw_circle(240, 100, 60, GOLD);
end_effect();
```

Without a shader of your own, the four numbers multiply red, green, blue and
alpha. An effect covers shapes, textures and text. End it before you start
another one, before `end_texture_mode` and before `end_drawing`. A 3D view
cannot start inside an effect. If an effect is still open at the end of the
frame, the frame is discarded and `end_drawing` says why.

### Build a custom effect

Write one HLSL function that returns a color. Save it as `swap.hlsl` beside
your program.

```hlsl
float4 effect(float4 color, float4 parameters) {
    return color.bgra * parameters;
}
```

`color` is the color of the pixel from 0 to 1 with straight alpha. For a
texture it already contains the tint. The file cannot use `#include`, `#define`
or other lines with `#`, and no global variables or textures of its own.

```powershell
& "$library\tools\build-project.ps1" -Source .\main.jai -Effect .\swap.hlsl
```

One program has one effect function. The [effects example](../../examples/effects.jai)
applies the built-in tint to one of three circles. The
[shader guide](../../shaders/README.md) lists the files.

## Draw calls and order

Later drawings cover earlier ones. Neighboring rectangles, lines and circles
share one draw command, and so do neighboring uses of the same texture. Text of
one font counts as one texture. Changing the texture, the render texture or the
effect starts a new command. For many sprites, put them into one image and draw
parts of it.

`frame_stats()` returns `native_draws`, the number of draw commands of the last
frame, and `rectangle_calls`, the number of rectangles you asked for.

The [texture](../../verification/scenarios/textures.md),
[sprite](../../verification/scenarios/sprites.md),
[render texture](../../verification/scenarios/targets.md) and
[effect](../../verification/scenarios/effects.md) scenarios check the pixels on
both renderers.
