# Verify textures and images on Windows

The [fixture](../fixtures/texture_images.jai) moves pictures between images in
memory and textures. Build and run it with the setup from
[textures](textures.md), once per renderer. It opens its own window and compares
every pixel of it.

```powershell
$output = (New-Item -ItemType Directory "verification/runs/texture-images-$(Get-Date -Format yyyyMMdd-HHmmss)").FullName
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/texture_images.jai -import_dir modules -exe "build/texture_images-$backend.exe" - "mrkn_backend=$backend"
    & "build/texture_images-$backend.exe" $output
    if ($LASTEXITCODE) { throw "Texture images failed on $backend" }
}
```

Expect `PASS texture images`, exit code 0 and no message from the validation
layers with synchronization checks on.

## An image becomes a texture

The top row of `images.bmp` shows two pixels each of eight formats. The byte
values and the expected colors in `FORMATS` follow from the definition of the
formats. A 4 bit channel with the value 3, for example, is 3 / 15 of 255.

The squares below come from an image with three mip levels in different colors.
They show 16, 8, 4 and 2 pixels, so they must have the colors of level 0, 1, 2
and again 2.

An empty image, pixels that do not fit the size, a compressed image and a call
without a window return an error.

## A texture becomes an image

An uploaded texture must come back byte for byte, also with colors under alpha
zero and with small alpha values.

A render texture of 3 by 2 pixels gets an opaque pixel in the top left corner and
one with alpha 51 in the bottom right corner. The image must have exactly these
two colors at the same places and black with alpha zero elsewhere.

- On Vulkan the fixture reads it before the first `begin_drawing` and in the
  middle of a frame. `read-inside-a-frame.bmp` must show the window drawings from
  before and after the reading, the picture and four draw commands in the
  statistics.
- On both renderers it reads the texture after a finished frame, changes it in the
  next frame and reads it again.
- Reading a new render texture, the active one, an unloaded texture and one that
  the window already shows with an earlier picture returns an error. Direct3D 12
  returns one while drawings for the texture wait.

## A texture gets new pixels

Build and run [the second fixture](../fixtures/texture_updates.jai) in the same way
with `texture_updates`, on Vulkan. Expect `PASS texture updates`.

`updates.bmp` shows a blue tile four times. Within the same frame, part of it
turned red after the first drawing and back to blue after the third. So a red bar
of 2 by 5 texels must appear in the second and third tile only, and nothing else
may differ. The third and fourth tile are rectangles filled through
`set_shapes_texture`.

Below, a texture with two mip levels changes its full-size level between two
drawings. The first square has the old color, the second the new one. The third
is half as large and must still show the color of the smaller level.

After the last frame the fixture turns the tile green. The window must keep the
picture from before.

The fixture also reads textures and render textures back after an update, an
update that was rejected and an update after waiting drawings.

## Smaller levels of an existing texture

`mipmaps.bmp` shows meshes with `.TRILINEAR` at 8, 4, 2 and 1 pixels from a
texture of 8 by 8 texels.

| Row | Texture | Expected |
| --- | --- | --- |
| 1 | Checkers of two colors, `gen_texture_mipmaps` | The checkers, then their average |
| 2 | The same, then four quarters through `update_texture` | The quarters, then still the average of the checkers |
| 3 | The second one after another `gen_texture_mipmaps` in the same frame | The quarters at 8, 4 and 2 pixels, then the average of the quarters |
| 4 | A render texture with the checkers | As row 1 |

The large picture above is the texture of row 3 at that moment of the frame.
Later in the frame the fixture turns it back into checkers, which must not show.
Afterwards it draws one more pixel into the render texture and reads it back.

## Drawings that wait

Build and run [this fixture](../fixtures/waiting_drawings.jai) in the same way with
`waiting_drawings`, on Vulkan. Expect `PASS waiting drawings`.

A drawing into a render texture waits until the frame ends or until a call needs
its result. The fixture checks what must not depend on that moment.

- It draws a red picture, turns it blue and draws it again. The first drawing must
  stay red. The change is an update, new smaller levels or a drawing followed by
  reading. The picture is a render texture or a loaded one, inside a frame and
  before `begin_drawing`.
- A refused update and refused smaller levels, then `cancel_frame`: the render
  texture must have its picture from before the frame. After a successful reading
  it keeps the new picture.
- In `settings.bmp` the wrap mode changes while another render texture is active,
  which is then read. The three columns must be red, blue and red.
- Before the first frame it draws, reads and unloads 64 pictures of 4 MB. The
  video memory of the program, read through DXGI, must not grow by 64 MB or more.
  Without the release it grew by 256 MB.

## Render textures with colors above white

Build and run [the third fixture](../fixtures/float_targets.jai) in the same way
with `float_targets`, on Vulkan. Expect `PASS float render textures`.

Three lights with the color 153, 102, 51 add up in a normal render texture and in
one with `UNCOMPRESSED_R16G16B16A16`. In `float_targets.bmp` the top row shows
each one untinted and at a third of its brightness.

| Picture | Expected top half |
| --- | --- |
| Normal | 255, 255, 153 |
| Normal at a third | 85, 85, 51, because the excess is lost |
| Float | 255, 255, 153 |
| Float at a third | 153, 102, 51, the color of one light |

The left half has an opaque background and the right half none. The light must
look the same on both. In the row below, a fourth light in the same frame makes
204, 136, 68 at a third, also after a copy into another float target. The small
square is level 2 of checkers of 1.2 and 0, so it must have the value 0.6 or 153.

The fixture also reads the values back, changes them as a whole and in part,
resizes the target and checks that other formats return an error.

## Filter and wrap

Build and run [the fourth fixture](../fixtures/texture_sampling.jai) in the same
way with `texture_sampling`, on Vulkan. Expect `PASS texture sampling`.

The texture of the first two rows has 4 by 4 pixels. Red grows from left to right
and green from top to bottom, each in equal steps, so a smooth mix must be an even
ramp. `COLUMNS` and `ROWS` in the fixture list by hand which pixel each wrap mode
must show from 6 pixels left of and 1 pixel above the texture.

| Row | Pictures |
| --- | --- |
| 1 | 2.5 textures with `.POINT`, once per wrap mode, then a rectangle filled through `set_shapes_texture` |
| 2, large | The same source with `.BILINEAR` and `.REPEAT`, then `.MIRROR_REPEAT` |
| 2, small | With `.BILINEAR`: the whole texture, mirrored on both axes, a source from 0.5 to 3.5, half a pixel, the inner 2 by 2 pixels. Last the whole texture with `.TRILINEAR` and no smaller levels |

The outer pixels of the small pictures must stay flat at the edges. The source of
half a pixel must have one color.

Below, a texture with three levels in different colors appears at 8, 4, 2 and
3 pixels and squeezed to 2 by 8. The first five lines show the state before any
`set_texture_filter`, then `.POINT`, `.BILINEAR`, `.TRILINEAR` and
`.ANISOTROPIC_4X`. The last line shows a texture whose levels come from
`gen_texture_mipmaps`, also before any `set_texture_filter`.

- An image with levels must start as with `.TRILINEAR`. The generated levels must
  not appear in the last line.
- At 3 pixels `.POINT` and `.BILINEAR` show the second level, the others a mix of
  the second and third.
- Squeezed, only `.ANISOTROPIC_4X` shows the full-size level.

To the right, a red pixel fades into a transparent one without a dark edge. It is
a render texture that got its filter before `resize_render_texture`. The two dark
red dots average four stripes with `.ANISOTROPIC_4X` and two with `.BILINEAR`.

`around_sheet.bmp` checks a texture of 32 by 24 pixels, so one side is not a power of
two. Red counts its columns and green its rows. Each large picture shows the source from
(-70, -55) to (110, 55) at its own size, more than two textures past the top left corner and
past the bottom right one. The fixture calculates each pixel from the number of the copy.

| Picture | Expected |
| --- | --- |
| Top left | `.REPEAT`, every copy alike |
| Top right | `.CLAMP`, the edge pixels go on |
| Bottom left | `.MIRROR_REPEAT`, every second copy mirrored |
| Bottom right | `.MIRROR_CLAMP`, one mirrored copy on the left and on top, then the edge pixels |
| Three small squares | With `.CLAMP`, from top to bottom: a source at 1e12 shows the last pixel, one at -1e12 the first. A source 1e30 wide with `.ANISOTROPIC_4X` shows the last pixel |

## Stretched patches

Build and run [the fifth fixture](../fixtures/npatch.jai) in the same way with
`npatch`, on both renderers. Expect `PASS stretched patches`.

The patch has 16 by 16 pixels, each with its own color, and a red margin around it
in the texture. The borders are 3, 4, 5 and 2 pixels wide. Red must not appear
anywhere in `npatch.bmp`. From left to right it shows

- the patch at 16 by 16, 32 by 36 and 88 by 26 pixels, with equal corners
- 4 by 4 pixels with borders of 8 by 8, which show the outer half of each corner
- the second one mirrored from left to right
- a horizontal and a vertical three-patch, which ignore the other size of `dest`
- on Vulkan one with `.BILINEAR`, which must blend across the inner borders
- below, the second one turned by 90 degrees around the point 8, 4

A patch half a pixel wide must not appear. A released texture, a negative border,
an unknown layout, a size that is not a number and a call outside a frame return
an error.

## Direct3D 12

`update_texture`, `gen_texture_mipmaps`, `set_texture_filter`, `set_texture_wrap`,
a source outside the texture and a render texture with colors above
white return an error, which [the drawing mode checks](drawing-modes.md#direct3d-12)
cover.
