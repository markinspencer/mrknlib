# Drawing modes

A drawing mode changes everything you draw until its end call. The
[2D camera](cameras.md#2d-camera) is one of them. The clip and the blend modes
need the [Vulkan renderer](renderers.md). The
[texture for shapes](#fill-shapes-with-a-texture) works on both renderers.

## Draw inside a rectangle

`begin_scissor_mode` cuts off everything outside a rectangle, for example the
text of a list that scrolls.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    init_window(400, 240, "A list that scrolls");
    defer close_window();
    set_target_fps(60);

    scroll: float32;
    while !window_should_close() {
        scroll = clamp(scroll - get_mouse_wheel_move() * 20, 0, 400);

        begin_drawing();
        clear_background(RAYWHITE);
        begin_scissor_mode(40, 40, 200, 160);
        clear_background(LIGHTGRAY);
        for 0..19 draw_text(tprint("Item %", it + 1), 50, xx (45 + it * 28 - scroll), 20, DARKBLUE);
        end_scissor_mode();
        draw_text("Turn the mouse wheel", 40, 12, 20, DARKGRAY);
        end_drawing();
        reset_temporary_storage();
    }
}
```

| Call | What it does |
| --- | --- |
| `begin_scissor_mode(x, y, width, height)` | Draws only inside this rectangle from now on. |
| `end_scissor_mode()` | Draws everywhere again. |

- The rectangle is in pixels of the window, or of the render texture you draw
  into. A camera does not move it.
- `clear_background` clears only the inside, also the depth of 3D there.
- It cuts off a [3D view](3d.md#what-covers-what) too. You can call it before the
  view or inside it.
- The rectangle may reach past the edges. If it is empty, nothing is drawn.
- A render texture starts without a rectangle. After `end_texture_mode` the one
  from before is active again.

## Mix colors with what is already there

`begin_blend_mode` decides how a new color and the color below it become one.
For example, `.ADDITIVE` makes overlapping lights brighter.

```jai
begin_drawing();
clear_background(BLACK);
begin_blend_mode(.ADDITIVE);
draw_circle(150, 100, 60, RED);
draw_circle(210, 100, 60, GREEN);
draw_circle(180, 150, 60, BLUE);
end_blend_mode();
end_drawing();
```

| Mode | Result | Use |
| --- | --- | --- |
| `.ALPHA` | color * alpha + below * (1 - alpha) | Normal drawing, also without a mode |
| `.ADDITIVE` | color * alpha + below | Lights, fire, sparks |
| `.MULTIPLIED` | color * below + below * (1 - alpha) | Shadows, tinted glass |
| `.ADD_COLORS` | color + below | Like `.ADDITIVE`, but ignores alpha |
| `.SUBTRACT_COLORS` | color - below | Draw white to invert the colors below |
| `.ALPHA_PREMULTIPLY` | color + below * (1 - alpha) | Images whose colors are already multiplied by alpha |
| `.CUSTOM` | Your factors for color and alpha | |
| `.CUSTOM_SEPARATE` | Your factors, separate for color and alpha | |

| Call | What it does |
| --- | --- |
| `begin_blend_mode(mode)` | Mixes everything drawn from now on in this way. |
| `end_blend_mode()` | Draws normally again. |
| `set_blend_factors(source, destination, equation)` | Chooses the factors for `.CUSTOM`. |
| `set_blend_factors_separate(source_rgb, destination_rgb, source_alpha, destination_alpha, equation_rgb, equation_alpha)` | Chooses the factors for `.CUSTOM_SEPARATE`. |

- `clear_background` ignores the mode.
- It also applies to a [3D view](3d.md#transparent-colors). You can call it before
  the view or inside it.
- A render texture starts without a mode. After `end_texture_mode` the one from
  before is active again.
- In a render texture, `.ALPHA` and `.ALPHA_PREMULTIPLY` put the alpha of a
  drawing over the stored alpha. `.ADDITIVE` and `.ADD_COLORS` add it.
  `.MULTIPLIED` and `.SUBTRACT_COLORS` keep the stored alpha.
- To draw a render texture, use no mode. `.ALPHA_PREMULTIPLY` is not needed as in
  raylib and would make transparent parts too bright.

### Your own factors

The equation combines the drawn color times `source` with the color below times
`destination`. This keeps the lighter of both colors:

```jai
set_blend_factors(.ONE, .ONE, .MAX);
begin_blend_mode(.CUSTOM);
draw_texture(glow, 100, 100);
end_blend_mode();
```

- Set the factors first. They stay until you set others or close the window. New
  factors count from the next `begin_blend_mode`.
- The equations are `.ADD`, `.SUBTRACT` (drawn minus below), `.REVERSE_SUBTRACT`
  (below minus drawn), `.MIN` and `.MAX`. The last two ignore the factors.
- `BlendFactor` has the names of OpenGL without `GL_`, for example `.SRC_ALPHA`
  and `.ONE_MINUS_DST_COLOR`. The constant color is transparent black.
- The factors apply to alpha as given. A render texture stores colors multiplied
  by alpha, so keep that in mind there.

## Fill shapes with a texture

`set_shapes_texture` fills shapes with a part of a texture. The color of a shape
tints it.

```jai
bricks, error := load_texture("bricks.png");
set_shapes_texture(bricks, .{0, 0, 64, 32});
draw_rectangle(20, 20, 128, 64, WHITE);
draw_circle(260, 60, 40, WHITE);
set_shapes_texture(.{}, .{});
draw_rectangle(20, 120, 128, 64, MAROON);
```

| Call | What it does |
| --- | --- |
| `set_shapes_texture(texture, source)` | Fills shapes with this part of the texture from now on, also in later frames. An empty texture or an empty source makes shapes plain again. |
| `get_shapes_texture()` | The texture in use. It is empty while shapes are plain. |
| `get_shapes_texture_rectangle()` | The part in use. It is `{0, 0, 1, 1}` while shapes are plain. |

- Rectangles, pixels and triangles show the part once. Circles, sectors, rings,
  polygons, rounded corners and thick outlines are made of pieces, and each piece
  shows it. A circle then has 36 straight sides. All this is as in raylib.
- The round ends of `draw_spline_basis` and `draw_spline_catmull_rom` show the
  part too. The curves themselves stay plain.
- Lines, filled ellipses, triangle strips, `draw_circle_gradient` and all outlines
  without `thick` stay plain.
- A negative width or height mirrors the part.
- If your texture has a white spot, use it as `source`. Shapes look plain then and
  share one draw command with sprites from the same texture.
- You keep the texture. After `unload_texture` or `close_window` shapes are plain
  again.
- A render texture works too. Choose another texture before you draw into it.
  If a discarded frame held its only picture, shapes are plain again.

## Errors

The begin and end calls return `ok, error`. After an error everything stays as
it was.

| Error | What to do |
| --- | --- |
| `Call begin_drawing() before begin_scissor_mode().` | Start a frame first. |
| `Call end_scissor_mode() before starting another clip.` | Only one rectangle is active at a time. |
| `The width and height of a clip cannot be negative.` | Swap the edges. |
| `Call begin_scissor_mode() before end_scissor_mode().` | There is no active rectangle. |
| `Call end_scissor_mode() before end_texture_mode().` | End the clip first. |
| `Call begin_drawing() before begin_blend_mode().` | Start a frame first. |
| `Call end_blend_mode() before starting another blend mode.` | Only one mode is active at a time. |
| `Call set_blend_factors() before begin_blend_mode(.CUSTOM).`, `Call set_blend_factors_separate() before begin_blend_mode(.CUSTOM_SEPARATE).` | Choose the factors first. |
| `Call begin_blend_mode() before end_blend_mode().` | There is no active mode. |
| `Call end_blend_mode() before end_texture_mode().` | End the mode first. |
| `Frame discarded. Call end_scissor_mode() before the frame ends.`, `Frame discarded. Call end_blend_mode() before the frame ends.` | `end_drawing` shows nothing, because the end call is missing. This error is also printed once. |
| `begin_scissor_mode() needs the Vulkan renderer. Direct3D 12 does not support it yet.` | Build with Vulkan, the default. The calls for clips and blending return this on Direct3D 12. |
| `Load a texture before drawing it. This one is empty or already unloaded.` | `set_shapes_texture` got an unloaded texture. |
| `The source rectangle must lie inside the texture. Repeating a texture needs the Vulkan renderer.` | Only on Direct3D 12. Make the part smaller. |
| `Call end_texture_mode() before using this render texture for shapes.`, `Choose another texture with set_shapes_texture() before drawing into this one.` | A render texture cannot fill shapes while you draw into it. |
