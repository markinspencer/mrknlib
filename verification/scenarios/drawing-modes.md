# Verify 2D drawing modes on Windows

Use a Windows x64 desktop at 100% scale. Follow the
[Jacket and graphics setup](../../README.md#set-up-window-and-graphics-tools)
and run the commands from the repository root. The fixtures compare every pixel
of the window with colors calculated from the documented rules.

```powershell
$ErrorActionPreference = 'Stop'
$run = New-Item -ItemType Directory -Force "verification/runs/drawing-modes/$(Get-Date -Format yyyyMMdd-HHmmss)"
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:MRKN_D3D12_DEBUG = '1'
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend vulkan
if ($LASTEXITCODE) { throw 'Shader build failed' }

powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend d3d12
if ($LASTEXITCODE) { throw 'Shader build failed' }

function Test-DrawingMode([string]$name, [string[]]$backends = ('vulkan', 'd3d12')) {
    foreach ($backend in $backends) { Test-Renderer $name $backend }
}

function Test-Renderer([string]$name, [string]$backend) {
    jaic "verification/fixtures/$name.jai" -import_dir modules -exe "build/$name.exe" - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "Build failed for $name" }
    $output = New-Item -ItemType Directory -Force (Join-Path $run.FullName $backend)
    $log = Join-Path $output.FullName "$name.log"
    & ".\build\$name.exe" $output.FullName > $log 2>&1
    if ($LASTEXITCODE) { throw "Check $log" }
    Select-String -LiteralPath $log -Pattern '^PASS|pixels matched|Validation Enabled|VUID|SYNC-HAZARD|Direct3D 12 (CORRUPTION|ERROR|WARNING)'
}
```

Every check runs with Vulkan and with Direct3D 12 and expects the same pixels from
both. Every run must print its `PASS` line and no validation message. The debug
layer of Direct3D 12 may print warning 820 about clear values.

## Clip

```powershell
Test-DrawingMode clipping
```

Expect all 64,000 pixels of `clipping.bmp` to match and `PASS clipping`.
[The fixture](../fixtures/clipping.jai) covers these cases:

- A rectangle, a circle, a texture, a letter and a line are cut at the same edges.
- A camera that is active when the clip starts does not move it. The clip stays
  after the camera ends.
- A clear changes only the inside, in the window and in a render texture. In the
  texture the color has an alpha of one third and shows the window through it.
- Empty clips and clips outside the window draw nothing. A clip past the edges
  ends at the edges.
- A render texture that is drawn while a clip is active ignores it. The clip is
  active again afterwards.
- A second clip, a negative size and `end_texture_mode` inside a clip
  fail without changing the picture. A frame with an open clip is discarded.

## Blend modes

```powershell
Test-DrawingMode blending
```

Expect all 64,000 pixels of `blending.bmp` to match. The fixture then closes the
window, which forgets the factors, and draws the same picture in a new one as
`blending-reopened.bmp`. Expect `PASS blending`.
[The fixture](../fixtures/blending.jai) draws (180, 90, 45) with alpha 102 in 44
cells: the six named modes, each factor for the drawn color and for the color
below, the five equations, `.MIN` with zero factors and two separate sets. The
expected colors come from the equations in the
[guide](../../modules/mrknlib/drawing-modes.md#mix-colors-with-what-is-already-there).

| Cells | Color below |
| --- | --- |
| Top left | The opaque window color (60, 100, 200) |
| Middle left | A render texture that stores (120, 48, 24, 153), drawn over black. It shows the stored color. |
| Bottom left | The same render texture in black over white. It shows 255 minus the stored alpha. |

On the right three circles and a rectangle add up inside a clip. Below are a
render texture that is drawn during the mode, a texture, a rectangle through a
camera and one with an effect, all additive. A clear during `.MULTIPLIED`
keeps its own color. New factors must wait for the next `begin_blend_mode`.

The fixture also checks the errors, that an open mode discards the frame, and
that `.ALPHA` shares the draw command of the drawings around it.

## Clear and keep contents

```powershell
Test-DrawingMode kept_targets
```

Expect all 64,000 pixels of `kept-targets.bmp`, of `kept-targets-reopened.bmp`
and of `after-lost-renderer.bmp` to match, and `PASS kept targets`.
[The fixture](../fixtures/kept_targets.jai) shows from left to right:

- A trail of eight boxes. Each frame drew one box into the same render texture.
- A box that grew brighter by an additive drawing in each of the eight frames.
- One render texture drawn at two moments of the same frame. The second picture
  has a clear in the middle and a last white box after another
  `begin_texture_mode`.
- A new render texture with a clear inside a clip as its first use. Outside the
  clip it is transparent.
- A new render texture without any drawing. It is transparent, so nothing shows.
- A clear of the window with alpha 51 and a custom blend that uses this alpha.

Every frame starts with a magenta rectangle that a full clear must cover. Between
the frames a discarded frame clears and fills the trail and a second target. The
trail must keep its picture, and the second target must still count as empty.
Render textures are drawn both before and after `begin_drawing`.

At the end the fixture shuts the renderer down while a drawing for a kept render
texture waits. `end_drawing` must return a reason, and the next frames must show
their color.

```powershell
Test-DrawingMode minimized_targets
```

[This fixture](../fixtures/minimized_targets.jai) minimizes its window before the
first frame. It then draws a badge without a frame and half of a trail, restores
the window, hides it for one box and minimizes it again for the last one. `frame_stats` must count the one
rectangle of a minimized frame, with `end_drawing` and with `begin_frame`. Expect all
64,000 pixels of
`minimized-targets.bmp` to match, with the badge and six boxes of the trail, and
`PASS minimized targets`.

## Shapes texture

```powershell
Test-DrawingMode shapes_texture
```

Expect all 64,000 pixels of `shapes_texture.bmp` to match and `PASS shapes texture`.
[The fixture](../fixtures/shapes_texture.jai) uses a texture with a picture of
four colors and a gray cell:

- The first row shows the picture in a rectangle, a triangle, a turned rectangle,
  a circle sector of four pieces and one pixel under a zoomed camera.
- The second row shows it mirrored, a ring with red inside and blue outside, and
  a circle, two outlines and a gradient with the gray cell.
- Lines, a filled ellipse, a triangle strip, a radial gradient, a spline, text and
  a drawn texture must not use it.
- The last row shows a texture before and after it is released, a render texture
  and a plain rectangle.

A sprite, a rectangle, a circle and another sprite from the same texture must
share one draw command. The fixture also checks the errors, the two queries and
that a closed window forgets the texture. A render texture whose only picture was
in a discarded frame must be forgotten too, and a loaded texture must stay.

At the end of each frame it calls every form of `draw_pixel`, `draw_rectangle`, `draw_line`, `draw_circle` and
`draw_circle_lines` with one number after the other replaced by NaN, infinity and minus infinity. It does so with and
without a shapes texture, each time also under a zoomed camera. All calls must succeed and leave no pixel. Outside a
frame the circles must name the missing `begin_drawing` instead.

### Compare textured shapes with raylib

The [raylib comparison](../fixtures/shapes_raylib.jai) runs from the library
root. raylib draws into a texture in a hidden window first. Its pixels are the
expected picture. The build needs the raylib library bundled with Jacket.

```powershell
$output = New-Item -ItemType Directory -Force build/shapes-raylib
powershell.exe -NoProfile -File tools\build-shaders.ps1 -Backend $backend
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/shapes_raylib.jai -import_dir modules -exe build/shapes-raylib.exe - "mrkn_backend=$backend"
if ($LASTEXITCODE) { throw 'Comparison build failed' }
.\build\shapes-raylib.exe $output.FullName
if ($LASTEXITCODE) { throw 'Shapes differ from raylib' }
```

Run it with `$backend` set to `vulkan` and to `d3d12`. Expect all 450,000 pixels
to match and `PASS shapes like raylib`. The texture has a red, a green, a blue and
a yellow corner, so a mirrored or turned piece shows.

- The rows show filled shapes, outlines of 6 pixels inward and outward, and
  outlines of 40 pixels.
- The last row shows two outlines that stay plain, a rounded outline thicker than
  its corners, the round ends of two splines, a linear spline that turns back, a
  closed sector outline, a ring across 0 degrees and a full circle.

## Calls that need Vulkan

```powershell
Test-DrawingMode vulkan_only d3d12
```

[The fixture](../fixtures/vulkan_only.jai) makes the 2D calls that Direct3D 12 does
not support yet. `begin_shader_mode` and `end_shader_mode` must return `NAME() needs the
Vulkan renderer. Direct3D 12 does not support it yet.` Drawing the depth of a render
texture must return `The depth of a render texture needs the Vulkan renderer. Direct3D 12
does not support it yet.` The rectangles drawn before and after the calls must appear
unchanged. In three frames the callback of `set_trace_log_callback` must get two
warnings, one for `begin_shader_mode` and then one for the depth. `end_shader_mode` returns
its error without a warning. A new window warns again. With the level `.ERROR` no warning
comes.
Expect `PASS Vulkan only`.
