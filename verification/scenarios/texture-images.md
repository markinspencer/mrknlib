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
and again 2. On Direct3D 12 the call returns an error instead.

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

On Direct3D 12 `update_texture` and `gen_texture_mipmaps` return the common error,
which [the drawing mode checks](drawing-modes.md#direct3d-12) cover.
