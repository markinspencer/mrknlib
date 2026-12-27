# The interface for 2D programs

[Release 3 and Release 4](Release-3-4.md) · [Module guide](../../modules/mrknlib/README.md) · [Every call on one page](../../modules/mrknlib/calls.md) · [Feature tracker](Parity.md)

This note lists the calls for 2D drawing, the window and the monitors, and the rules they follow. [#104](https://github.com/markinspencer/mrknlib/issues/104) locked them.
The [guides](../../modules/mrknlib/README.md) explain the calls with examples. The [feature tracker](Parity.md) names the
call for every raylib function, also for input, files, images, math and sound.

**The calls have raylib's names and its order of parameters.** Names are in lower case with underscores. Types and enums keep
raylib's spelling, their values lose the prefix. The calls are built. Their
[scenarios](../../verification/README.md) check them on Vulkan. The [last section](#not-covered-yet) lists what is missing,
also on Direct3D 12.

## Name changes before the lock

None are open. `Matrix` is Jai's `Matrix4` now, the matrix and rotation calls have raymath's names, and `RenderTexture2D`
has raylib's field `depth`. The [guide to old and new names](../../modules/mrknlib/names.md#matrices-and-rotations) shows each change.

### Several forms under one name

raylib's endings `V`, `Rec`, `Ex` and `Pro` disappear. One name then has several forms, and Jai chooses by the parameters.
Only code that stores such a call in a variable has to name the type of the form it wants:

```jai
draw: (int, int, int, int, Color) -> bool, string = draw_rectangle;
```

After #104 every new operation gets a name of its own.

### Whole numbers

Parameters that take a position, a size, a count, an index or a limit are `int`, so a calculated value fits without a cast.
Results and struct fields stay `s32`. Positions and sizes up to 16,777,216 are exact. Drawing rounds larger ones to `float32`,
as raylib does, so an edge can be off. In images lines and rectangles take exact numbers up to 32 bits, though a
pixel of a very long line can be rounded to its neighbor. A value beyond that never wraps around, but the shape can be off. A position with a fraction needs the `Vector2` form or `xx`. New calls follow the same rule.

## Rules

1. **Promise.** Locked calls keep their name, parameters, defaults, results and struct fields. Later work adds new calls.
   Structs of the library may gain fields at the end, for example `Font` its texture in R5. Name the fields when you write one
   yourself. `Vector2`, `Rectangle`, `Color` and the cameras never gain a field.
   Enums may gain values at the end. An `if #complete` over such an enum then needs the new case.
2. **Errors.** A call that can fail returns whether it worked, or its value, and then a reason. A refused draw queues nothing.
   Copy a reason before you reset temporary storage. A clipped or invisible draw succeeds. A failed presentation can already
   have stored draws in render textures.
   - With infinite numbers and numbers that are not a number, `draw_pixel`, `draw_rectangle`, `draw_line`, `draw_circle` and
     `draw_circle_lines` draw nothing and succeed. For the camera, textures, text and the other shapes they are an error.
   - On Direct3D 12 a call without support returns one common error before it changes anything.
3. **Modes.** Only one mode of each kind is open at a time. Opening a second one is an error. Its end call restores the
   default. A mode that is still open when the frame ends discards the frame. A 3D view cannot start inside one of these modes.
   If nested modes ever come, they get push and pop calls of their own.
4. **Camera.** `begin_mode_2d` moves, turns and scales every 2D draw, including text. `rotation` is in degrees and turns the
   world clockwise. Widths and radii scale with the zoom. Lines without `thick` stay one pixel wide.
5. **Clip.** `begin_scissor_mode` takes pixels of the window or of the active render texture and ignores the camera.
   `clear_background` respects the clip and ignores camera, blend mode and effect.
6. **Render textures.** `get_render_width` and `get_render_height` give the pixels of the window or of the active render
   texture.
   - `begin_texture_mode` starts without camera, blend mode, clip or effect. `end_texture_mode` restores the outer ones.
     If one of them is still open inside the render texture, `end_texture_mode` fails and changes nothing.
   - A new or resized render texture cannot be drawn or read. The first `begin_texture_mode` on it clears it to transparent.
     Every later one keeps the contents, including earlier draws of the same frame. Direct3D 12 cannot keep them yet.
     There every `begin_texture_mode` needs a `clear_background` before the first draw.
   - The active render texture cannot be drawn, also not as the shapes texture.
   - A canceled frame leaves the contents of earlier frames alone. One exception on Vulkan: a successful
     `load_image_from_texture`, `update_texture` or `gen_texture_mipmaps` for a render texture that this frame has used sends
     the drawings into render textures so far to the graphics card. `cancel_frame` does not take those back.
   - Resizing keeps the format, the filter and the wrap mode.
   - Clears and ordinary `ALPHA` draws into a transparent render texture store colors multiplied by alpha.
     Other modes write their equation directly and can leave color values above alpha.
   - Filtering works on the stored values. Drawing and `load_image_from_texture` then divide the color by alpha and give
     black where alpha is zero. Normalized formats such as `UNCOMPRESSED_R8G8B8A8` are clamped. Uploaded textures stay straight.
7. **Blending.** Colors passed to draws stay straight. The table is the behavior of mrknlib.

   | Mode | Color | Alpha |
   | --- | --- | --- |
   | `ALPHA` | Source times its alpha, over | Over |
   | `ADDITIVE` | Source times its alpha, plus destination | Sum |
   | `MULTIPLIED` | Source times destination, plus destination times one minus source alpha | Unchanged |
   | `ADD_COLORS` | Source plus destination | Sum |
   | `SUBTRACT_COLORS` | Source minus destination | Unchanged |
   | `ALPHA_PREMULTIPLY` | Source as given, over | Over |
   | `CUSTOM` | The factors of `set_blend_factors` | The same factors |
   | `CUSTOM_SEPARATE` | The color factors of `set_blend_factors_separate` | Its alpha factors |

   - The alpha of three modes differs from raylib. raylib multiplies the source alpha by itself in `ALPHA` and `ADDITIVE`
     and subtracts the destination alpha in `SUBTRACT_COLORS`. The custom modes give raylib's exact equations.
   - `ALPHA_PREMULTIPLY` expects colors that are already multiplied by alpha.
   - `MIN` and `MAX` ignore the factors. A custom mode without factors is an error and does not open. Factors stay until
     others follow or the window closes. New ones count from the next `begin_blend_mode`.
8. **Shapes.** Angles are in degrees. 0 points to the right, and larger angles turn clockwise. `segments = 0` chooses the
   number. Triangles accept both windings.
   - An outline without `thick` is one pixel wide. With a positive `thick` it grows inward from the edge, with a negative one
     outward. Curves have half of `thick` on each side of their path, as `draw_line` has.
   - Neighboring strokes cover each pixel of their join once. Strokes that cross elsewhere can overlap.
     `draw_spline_linear` joins its pieces with pointed corners. A turn back with less than about 11 degrees ends square.
   - Repeated points count. Fewer points than a shape needs is an error. A shape without a size draws nothing and succeeds.
   - A radial gradient differs by at most 2 of 255 steps from the exact value.
   - `draw_pixel` fills a square of one unit and grows with the camera.
   - `set_shapes_texture` borrows the texture until another one is set. Shapes are plain again after `set_shapes_texture(.{}, .{})`,
     after the texture is unloaded and after the window closes.
9. **Splines.** Linear splines take at least 2 points, `basis` and `catmull_rom` at least 4. A quadratic Bezier spline takes
   3, 5, 7 and so on, a cubic one 4, 7, 10 and so on. Points that do not complete a piece are ignored, as in raylib.
   `draw_spline_segment_*` draws one piece and `get_spline_point_*` gives a point on it. `p` is a point on or beside the curve,
   `c` a control point.
10. **Parts of a texture.** `source` is in pixels of the texture, `dest` in drawing units and `origin` in units of `dest`.
    The size of `dest` counts without its sign, and `origin` lands on its `x` and `y`. A negative source width or
    height mirrors that axis in place. `rotation` is in degrees, clockwise. `tint` is `WHITE` when it is left out.
    - `draw_texture_npatch` keeps the borders of `source` at their size. If `dest` is smaller than two borders together, both
      shrink in proportion. A negative source size mirrors the borders too.
11. **Filter and wrap.** Both belong to the texture and count from the next draw. A texture starts with `POINT` and `REPEAT`,
    with `TRILINEAR` if its image brings smaller levels.
    - No filter reads pixels outside of `source`, so neighbors in an atlas do not show. In smaller levels they can.
    - The wrap mode applies only where `source` reaches outside the texture.
    - Without smaller levels only `TRILINEAR` looks like `BILINEAR`, and the call prints a warning. The anisotropic filters
      then take up to 4, 8 or 16 smooth samples of the full-size picture along the axis that shrinks more. They print none.
    - `gen_texture_mipmaps` leaves the filter as it is. Set the filter after it.
    - On Direct3D 12 `POINT`, `BILINEAR`, `TRILINEAR`, `REPEAT` and `CLAMP` succeed but count only for meshes. 2D pictures
      stay sharp, and the first smooth filter prints a warning. The anisotropic filters and the mirrored wrap modes are errors.
12. **Textures.** `load_texture_from_image` copies any uncompressed image and converts it to `UNCOMPRESSED_R8G8B8A8`.
    `update_texture` keeps the handle and changes the full-size level only. Render textures come in `UNCOMPRESSED_R8G8B8A8`
    and `UNCOMPRESSED_R16G16B16A16`. Other formats stay out.
    - `load_image_from_texture` returns straight colors from the top row down. Free that image with `unload_image`.
    - `load_image_from_screen` and `take_screenshot` use the last presented frame and fail before the first one. That frame is
      gone when the window opens again or the renderer restarts after an error.
    - A shown frame cannot be read later. A program that contains `take_screenshot`, `load_image_from_screen` or
      `play_automation_event` therefore copies every shown frame, also while it calls none of them. Other programs copy nothing.
    - `take_screenshot` chooses the format by the file extension, as `export_image` does.
13. **Text.** `draw_text` without a font uses raylib's built-in font. Its `x` and `y` are the top left corner, the space between
    two characters is a tenth of `font_size`, and a size below 10 counts as 10. With a font, `spacing` is in pixels and `tint` is
    `WHITE` when it is left out.
    - `font_size` is the height of a line. Each line starts `font_size` plus 2 pixels below the one before.
    - `measure_text` gives raylib's numbers. `measure_text_lines` gives exact measures, the number of lines and the reason.
14. **Colors.** The calls start with `color_`, except `get_color`. Results round to the nearest byte, raylib drops the fraction.
    Values outside their range use the nearest end.
15. **Window.** `init_window` opens the window with the flags of `set_config_flags`. It leaves out a flag that the backend or
    the graphics card does not offer and names it in the log.
    - `MSAA_4X_HINT`, `WINDOW_TRANSPARENT` and `INTERLACED_HINT` count for the next window. On an open window
      `set_window_state` returns an error for them and changes nothing. `clear_window_state` works without a window and takes
      flags back for the next one.
    - `VSYNC_HINT` is on until a program turns it off. `WINDOW_HIGHDPI` is always on. `WINDOW_ALWAYS_RUN` concerns minimized
      windows. Without it `end_drawing` waits there until something happens.
    - `init_window_for_host_events` is for programs that read SDL events themselves.
    - `get_window_handle` lends the `HWND` until the window closes, or returns null.
    - `is_window_resized` holds for one pass of the loop. Monitor numbers start at zero. An unknown number gives 0 or an empty
      text. The name of a monitor is in temporary storage.
16. **Event waiting.** It is off by default and fails when the program reads the events itself. The first `end_drawing` after
    `enable_event_waiting` returns at once. Later ones sleep until an event comes. The program never sleeps while a close is
    pending. `disable_event_waiting` or a new window resets it.
17. **Limits.** The [last section](#not-covered-yet) names what these calls leave out.

## Camera, blending, clipping and render textures

These calls belong to [#105](https://github.com/markinspencer/mrknlib/issues/105). `load_render_texture` belongs to [#106](https://github.com/markinspencer/mrknlib/issues/106). [Camera guide](../../modules/mrknlib/cameras.md#2d-camera) · [Drawing modes](../../modules/mrknlib/drawing-modes.md)

```jai
Camera2D :: struct { offset: Vector2; target: Vector2; rotation: float32; zoom: float32 = 1; }
BlendMode :: enum s32 { ALPHA; ADDITIVE; MULTIPLIED; ADD_COLORS; SUBTRACT_COLORS; ALPHA_PREMULTIPLY; CUSTOM; CUSTOM_SEPARATE; }
BlendFactor :: enum s32 {
    ZERO; ONE;
    SRC_COLOR; ONE_MINUS_SRC_COLOR; SRC_ALPHA; ONE_MINUS_SRC_ALPHA;
    DST_ALPHA; ONE_MINUS_DST_ALPHA; DST_COLOR; ONE_MINUS_DST_COLOR; SRC_ALPHA_SATURATE;
    CONSTANT_COLOR; ONE_MINUS_CONSTANT_COLOR; CONSTANT_ALPHA; ONE_MINUS_CONSTANT_ALPHA;
}
BlendEquation :: enum s32 { ADD; MIN; MAX; SUBTRACT; REVERSE_SUBTRACT; }

begin_mode_2d :: (camera: Camera2D) -> bool, string;
end_mode_2d :: () -> bool, string;
get_world_to_screen_2d :: (position: Vector2, camera: Camera2D) -> Vector2;
get_screen_to_world_2d :: (position: Vector2, camera: Camera2D) -> Vector2;
get_camera_matrix_2d :: (camera: Camera2D) -> Matrix, bool;
begin_blend_mode :: (mode: BlendMode) -> bool, string;
end_blend_mode :: () -> bool, string;
set_blend_factors :: (source: BlendFactor, destination: BlendFactor, equation: BlendEquation) -> bool, string;
set_blend_factors_separate :: (source_rgb: BlendFactor, destination_rgb: BlendFactor, source_alpha: BlendFactor, destination_alpha: BlendFactor, equation_rgb: BlendEquation, equation_alpha: BlendEquation) -> bool, string;
begin_scissor_mode :: (x: int, y: int, width: int, height: int) -> bool, string;
end_scissor_mode :: () -> bool, string;
clear_background :: (color: Color) -> bool, string;
begin_texture_mode :: (target: RenderTexture2D) -> bool, string;
end_texture_mode :: () -> bool, string;
get_render_width :: () -> s32;
get_render_height :: () -> s32;
```

`set_blend_factors` and `set_blend_factors_separate` stand for `rlSetBlendFactors` and `rlSetBlendFactorsSeparate`.

## Shapes

These calls belong to [#105](https://github.com/markinspencer/mrknlib/issues/105). [Shapes guide](../../modules/mrknlib/shapes.md) · [Spline guide](../../modules/mrknlib/splines.md)

```jai
draw_pixel :: (x: int, y: int, color: Color) -> bool, string;
draw_pixel :: (position: Vector2, color: Color) -> bool, string;
draw_line :: (start_x: int, start_y: int, end_x: int, end_y: int, color: Color) -> bool, string;
draw_line :: (start: Vector2, end: Vector2, color: Color) -> bool, string;
draw_line :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string;
draw_line_strip :: (points: [] Vector2, color: Color) -> bool, string;
draw_line_bezier :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string;
draw_line_dashed :: (start: Vector2, end: Vector2, dash_size: int, space_size: int, color: Color) -> bool, string;
draw_circle :: (center_x: int, center_y: int, radius: float32, color: Color) -> bool, string;
draw_circle :: (center: Vector2, radius: float32, color: Color) -> bool, string;
draw_circle_lines :: (center_x: int, center_y: int, radius: float32, color: Color) -> bool, string;
draw_circle_lines :: (center: Vector2, radius: float32, color: Color) -> bool, string;
draw_circle_lines :: (center: Vector2, radius: float32, thick: float32, color: Color) -> bool, string;
draw_circle_gradient :: (center: Vector2, radius: float32, inner: Color, outer: Color) -> bool, string;
draw_circle_sector :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string;
draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string;
draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64, thick: float32, color: Color) -> bool, string;
draw_ellipse :: (center_x: int, center_y: int, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse_lines :: (center_x: int, center_y: int, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, thick: float32, color: Color) -> bool, string;
draw_ring :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string;
draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s64, color: Color) -> bool, string;
draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s64, thick: float32, color: Color) -> bool, string;
draw_rectangle :: (x: int, y: int, width: int, height: int, color: Color) -> bool, string;
draw_rectangle :: (position: Vector2, size: Vector2, color: Color) -> bool, string;
draw_rectangle :: (rec: Rectangle, color: Color) -> bool, string;
draw_rectangle :: (rec: Rectangle, origin: Vector2, rotation: float32, color: Color) -> bool, string;
draw_rectangle_gradient_v :: (x: int, y: int, width: int, height: int, top: Color, bottom: Color) -> bool, string;
draw_rectangle_gradient_h :: (x: int, y: int, width: int, height: int, left: Color, right: Color) -> bool, string;
draw_rectangle_gradient :: (rec: Rectangle, top_left: Color, bottom_left: Color, bottom_right: Color, top_right: Color) -> bool, string;
draw_rectangle_lines :: (x: int, y: int, width: int, height: int, color: Color) -> bool, string;
draw_rectangle_lines :: (rec: Rectangle, thick: float32, color: Color) -> bool, string;
draw_rectangle_rounded :: (rec: Rectangle, roundness: float32, segments: s64, color: Color) -> bool, string;
draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s64, color: Color) -> bool, string;
draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s64, thick: float32, color: Color) -> bool, string;
draw_triangle :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string;
draw_triangle_gradient :: (v1: Vector2, v2: Vector2, v3: Vector2, c1: Color, c2: Color, c3: Color) -> bool, string;
draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string;
draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, thick: float32, color: Color) -> bool, string;
draw_triangle_fan :: (points: [] Vector2, color: Color) -> bool, string;
draw_triangle_strip :: (points: [] Vector2, color: Color) -> bool, string;
draw_poly :: (center: Vector2, sides: s64, radius: float32, rotation: float32, color: Color) -> bool, string;
draw_poly_lines :: (center: Vector2, sides: s64, radius: float32, rotation: float32, color: Color) -> bool, string;
draw_poly_lines :: (center: Vector2, sides: s64, radius: float32, rotation: float32, thick: float32, color: Color) -> bool, string;
draw_spline_linear :: (points: [] Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_basis :: (points: [] Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_catmull_rom :: (points: [] Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_bezier_quadratic :: (points: [] Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_bezier_cubic :: (points: [] Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_segment_linear :: (p1: Vector2, p2: Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_segment_basis :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_segment_catmull_rom :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_segment_bezier_quadratic :: (p1: Vector2, c2: Vector2, p3: Vector2, thick: float32, color: Color) -> bool, string;
draw_spline_segment_bezier_cubic :: (p1: Vector2, c2: Vector2, c3: Vector2, p4: Vector2, thick: float32, color: Color) -> bool, string;
get_spline_point_linear :: (start: Vector2, end: Vector2, t: float32) -> Vector2;
get_spline_point_basis :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, t: float32) -> Vector2;
get_spline_point_catmull_rom :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, t: float32) -> Vector2;
get_spline_point_bezier_quadratic :: (p1: Vector2, c2: Vector2, p3: Vector2, t: float32) -> Vector2;
get_spline_point_bezier_cubic :: (p1: Vector2, c2: Vector2, c3: Vector2, p4: Vector2, t: float32) -> Vector2;
set_shapes_texture :: (texture: Texture2D, source: Rectangle) -> bool, string;
get_shapes_texture :: () -> Texture2D;
get_shapes_texture_rectangle :: () -> Rectangle;
```

The [shapes page](Parity/Shapes.md) of the tracker has the form for each raylib function.

## Textures and reading back

These calls belong to [#106](https://github.com/markinspencer/mrknlib/issues/106), `load_image_from_screen` and `take_screenshot` to [#108](https://github.com/markinspencer/mrknlib/issues/108). [Texture guide](../../modules/mrknlib/textures.md)

```jai
Texture2D :: struct { id: u64; width, height: s32; mipmaps: s32 = 1; format: PixelFormat = .UNCOMPRESSED_R8G8B8A8; }
RenderTexture2D :: struct { id: u64; texture: Texture2D; depth: Texture2D; }
TextureFilter :: enum u8 { POINT; BILINEAR; TRILINEAR; ANISOTROPIC_4X; ANISOTROPIC_8X; ANISOTROPIC_16X; }
TextureWrap :: enum u8 { REPEAT; CLAMP; MIRROR_REPEAT; MIRROR_CLAMP; }
NPatchLayout :: enum s32 { NINE_PATCH; THREE_PATCH_VERTICAL; THREE_PATCH_HORIZONTAL; }
NPatchInfo :: struct { source: Rectangle; left, top, right, bottom: s32; layout: NPatchLayout; }

load_texture :: (file_name: string) -> Texture2D, string;
load_texture_from_image :: (image: Image) -> Texture2D, string;
is_texture_valid :: (texture: Texture2D) -> bool;
unload_texture :: (texture: Texture2D) -> bool, string;
update_texture :: (texture: Texture2D, pixels: [] u8) -> bool, string;
update_texture :: (texture: Texture2D, rec: Rectangle, pixels: [] u8) -> bool, string;
gen_texture_mipmaps :: (texture: *Texture2D) -> bool, string;
set_texture_filter :: (texture: Texture2D, filter: TextureFilter) -> bool, string;
set_texture_wrap :: (texture: Texture2D, wrap: TextureWrap) -> bool, string;
draw_texture :: (texture: Texture2D, x: int, y: int) -> bool, string;
draw_texture :: (texture: Texture2D, x: int, y: int, tint: Color) -> bool, string;
draw_texture :: (texture: Texture2D, position: Vector2, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, position: Vector2, rotation: float32, scale: float32, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, source: Rectangle, position: Vector2, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, source: Rectangle, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string;
draw_texture_npatch :: (texture: Texture2D, info: NPatchInfo, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string;
load_render_texture :: (width: int, height: int) -> RenderTexture2D, string;
load_render_texture :: (width: int, height: int, format: PixelFormat) -> RenderTexture2D, string;
resize_render_texture :: (target: RenderTexture2D, width: int, height: int) -> RenderTexture2D, string;
is_render_texture_valid :: (target: RenderTexture2D) -> bool;
unload_render_texture :: (target: RenderTexture2D) -> bool, string;
load_image_from_texture :: (texture: Texture2D) -> Image, string;
load_image_from_screen :: () -> Image, string;
take_screenshot :: (file_name: string) -> bool, string;
```

`load_render_texture` with a format stands for `LoadRenderTextureEx`. `resize_render_texture` has no counterpart in raylib.

## Text

Fonts from memory, glyphs and text utilities follow in R5. [Font guide](../../modules/mrknlib/fonts.md)

```jai
Font :: struct { id: u64; base_size: s32; }

draw_text :: (text: string, x: int, y: int, font_size: int, color: Color) -> bool, string;
draw_text :: (font: Font, text: string, position: Vector2, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string;
draw_text :: (font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32, font_size: float32, spacing: float32, tint: Color = WHITE) -> bool, string;
draw_fps :: (x: int, y: int) -> bool, string;
measure_text :: (text: string, font_size: int) -> s32;
measure_text :: (font: Font, text: string, font_size: float32, spacing: float32) -> Vector2;
measure_text_lines :: (font: Font, text: string, font_size: float32, spacing: float32) -> TextMetrics, string;
get_font_default :: () -> Font;
load_font :: (file_name: string) -> Font, string;
load_font :: (file_name: string, font_size: int) -> Font, string;
is_font_valid :: (font: Font) -> bool;
unload_font :: (font: Font) -> bool, string;
```

`measure_text_lines` has no counterpart in raylib.

## Colors

[Color guide](../../modules/mrknlib/colors.md)

```jai
get_color :: (rgba: u32) -> Color;
color_to_int :: (color: Color) -> u32;
color_from_normalized :: (channels: Vector4) -> Color;
color_normalize :: (color: Color) -> Vector4;
color_from_hsv :: (hue: float32, saturation: float32, value: float32) -> Color;
color_to_hsv :: (color: Color) -> Vector3;
color_is_equal :: (a: Color, b: Color) -> bool;
color_alpha :: (color: Color, alpha: float32) -> Color;
color_tint :: (color: Color, tint: Color) -> Color;
color_brightness :: (color: Color, amount: float32) -> Color;
color_contrast :: (color: Color, amount: float32) -> Color;
color_alpha_blend :: (dst: Color, src: Color, tint := WHITE) -> Color;
color_lerp :: (start: Color, end: Color, amount: float32) -> Color;
```

## Window and monitors

These calls belong to [#107](https://github.com/markinspencer/mrknlib/issues/107). [Window guide](../../modules/mrknlib/windows.md)

```jai
ConfigFlags :: enum_flags u32 {
    FULLSCREEN_MODE; WINDOW_RESIZABLE; WINDOW_UNDECORATED; WINDOW_TRANSPARENT; MSAA_4X_HINT; VSYNC_HINT; WINDOW_HIDDEN;
    WINDOW_ALWAYS_RUN; WINDOW_MINIMIZED; WINDOW_MAXIMIZED; WINDOW_UNFOCUSED; WINDOW_TOPMOST; WINDOW_HIGHDPI;
    WINDOW_MOUSE_PASSTHROUGH; BORDERLESS_WINDOWED_MODE; INTERLACED_HINT;
}

set_config_flags :: (flags: ConfigFlags);
init_window :: (width: int, height: int, title: string) -> bool, string;
init_window_for_host_events :: (width: int, height: int, title: string) -> bool, string;
window_should_close :: () -> bool;
close_window :: ();
is_window_ready :: () -> bool;
is_window_fullscreen :: () -> bool;
is_window_hidden :: () -> bool;
is_window_minimized :: () -> bool;
is_window_maximized :: () -> bool;
is_window_focused :: () -> bool;
is_window_resized :: () -> bool;
is_window_state :: (flag: ConfigFlags) -> bool;
set_window_state :: (flags: ConfigFlags) -> bool, string;
clear_window_state :: (flags: ConfigFlags) -> bool, string;
toggle_fullscreen :: () -> bool, string;
toggle_borderless_windowed :: () -> bool, string;
maximize_window :: () -> bool, string;
minimize_window :: () -> bool, string;
restore_window :: () -> bool, string;
set_window_title :: (title: string) -> bool, string;
set_window_icon :: (image: Image) -> bool, string;
set_window_icons :: (images: [] Image) -> bool, string;
set_window_opacity :: (opacity: float32) -> bool, string;
set_window_focused :: () -> bool, string;
set_window_position :: (x: int, y: int) -> bool, string;
set_window_monitor :: (monitor: int) -> bool, string;
set_window_size :: (width: int, height: int) -> bool, string;
set_window_min_size :: (width: int, height: int) -> bool, string;
set_window_max_size :: (width: int, height: int) -> bool, string;
get_screen_width :: () -> s32;
get_screen_height :: () -> s32;
get_window_position :: () -> Vector2;
get_window_scale_dpi :: () -> Vector2;
get_window_handle :: () -> *void;
get_monitor_count :: () -> s32;
get_current_monitor :: () -> s32;
get_monitor_position :: (monitor: int) -> Vector2;
get_monitor_width :: (monitor: int) -> s32;
get_monitor_height :: (monitor: int) -> s32;
get_monitor_physical_width :: (monitor: int) -> s32;
get_monitor_physical_height :: (monitor: int) -> s32;
get_monitor_refresh_rate :: (monitor: int) -> s32;
get_monitor_name :: (monitor: int) -> string;
```

## Event waiting

These calls belong to [#108](https://github.com/markinspencer/mrknlib/issues/108). [How to use them](../../modules/mrknlib/windows.md#wait-for-the-player)

```jai
enable_event_waiting :: () -> bool, string;
disable_event_waiting :: ();
```

## Not covered yet

| Missing | Where it goes |
| --- | --- |
| Vertical sync off, multisampling and transparent windows on Direct3D 12 | #110. The window opens without them and the log names the flag. |
| Textures from compressed DDS files | R8, with KTX, ASTC, PKM and PVR. Until then `load_texture` returns an error, and `load_image` reads them. |
| A filter for text | R5, as new calls |
| Pausing, pitch and pan of sounds | R7, as new calls |
| On Direct3D 12: clips, blend modes, contents that stay in a render texture, `UNCOMPRESSED_R16G16B16A16`, `update_texture`, `gen_texture_mipmaps`, filter and wrap for 2D pictures, the anisotropic filters, the mirrored wrap modes, a `source` beyond the texture, `load_image_from_screen` and `take_screenshot` | [#110](https://github.com/markinspencer/mrknlib/issues/110) |
