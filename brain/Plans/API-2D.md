# The interface for 2D programs

[Release 3 and Release 4](Release-3-4.md) · [Module guide](../../modules/mrknlib/README.md) · [Feature tracker](Parity.md)

**The public interface of mrknlib is a Jai version of raylib's.** Someone who knows raylib recognizes the calls and can translate a
program almost line by line. [raylib 6.2](Parity.md#reference-versions) decides names, parameters, their order, units, defaults and behavior.
The maintainer decided this on 2026-12-26. Existing calls change for it before [the lock](Release-3-4.md#how-the-lock-works).

**The calls below are designed and type-checked, not built yet.** Until [#104](https://github.com/markinspencer/mrknlib/issues/104) has changed the module, its
[guides](../../modules/mrknlib/README.md) describe the calls that work. raylib's own Snake, translated line by line, and a texture program with every
kind of drawing call type-check against this list. Nothing here has run or been seen on the screen.

## Naming

1. **Procedures** have raylib's name in snake_case. `InitWindow` is `init_window`, `BeginMode2D` is `begin_mode_2d` and
   `CheckCollisionCircleRec` is `check_collision_circle_rec`.
2. **The endings `V`, `Rec`, `Ex` and `Pro` disappear** where they only mark another set of parameters. All sets share the plain name.
   `draw_texture` covers `DrawTexture`, `DrawTextureV`, `DrawTextureEx`, `DrawTextureRec` and `DrawTexturePro`. Endings with a meaning
   stay, as in `draw_rectangle_gradient_v` (vertical) or `check_collision_point_rec`. `get_mouse_wheel_move_v` stays because only its result differs.
3. **Types** keep raylib's name, such as `Vector2`, `Texture2D` and `NPatchInfo`. Option lists drop the prefix of their members. `KEY_SPACE` is
   `.SPACE`, `TEXTURE_FILTER_BILINEAR` is `.BILINEAR` and `FLAG_WINDOW_RESIZABLE` is `.WINDOW_RESIZABLE`.
4. **Parameters** keep raylib's order. Pixel positions that are `int` in raylib are `s32`. A pointer with a count is a slice and a C string
   is a `string`.

## What differs because it is Jai

- A call that can fail also returns the reason. Ignoring it is allowed, so raylib code carries over. The first result is then what
  raylib returns, or `false`. A rejected draw queues nothing. The text stays valid until the temporary storage is reset.
- `tint` is `WHITE` when it is left out in `draw_texture` and `draw_texture_npatch`.
- `set_config_flags` returns nothing. `init_window` reports a flag that does not work yet.
- `Font`, `Sound`, `Texture2D` and `RenderTexture2D` may get more of raylib's fields later. Never write them as a literal by position.
- `check_collision_lines` returns the point instead of writing through a pointer.
- Resources with an `unload_` call are freed with it. Free other owned memory with Jai's own calls.
- Call `reset_temporary_storage()` once in each pass of the main loop when the program builds texts with `tprint`. The library never resets it,
  because that would free the program's own data.
- An operation that Jai's own modules already offer gets no second name, such as paths, text formatting and most of raymath.
- `Vector2`, `Vector3`, `Vector4` and `Quaternion` are the types of Jai's `Math` module, with its operators and procedures such as
  `length`, `dot` and `lerp`. A program can import `Math` and mrknlib side by side. `get_time` is the clock of Jai's `Basic`, so both modules can be
  open. It counts from `init_window`, or from an earlier call of that clock, and keeps running when another window opens.
- `set_blend_factors` and `set_blend_factors_separate` come from raylib's `rlgl`. Call them before `begin_blend_mode` with `.CUSTOM` or
  `.CUSTOM_SEPARATE`.

## Where mrknlib keeps its own behavior

- Pictures drawn into a target stand upright. raylib programs flip them with a negative height, which is not needed here.
- The alpha stored in a target follows the usual rule for layers. raylib multiplies it twice. On the window both look the same.
- Drawing always uses the full resolution of the screen. `.WINDOW_HIGHDPI` changes nothing.
- `draw_frame`, `begin_frame`, `end_frame`, `cancel_frame` and `init_window_for_host_events` stay for programs that handle errors for each frame or read
  the events themselves. `begin_drawing` and `end_drawing` are the normal way.
- Collisions are stricter than raylib's with invalid numbers and more exact at extreme sizes. Overlapping segments on one line intersect, and a line with
  equal ends acts as a point. raylib reports neither.
- These extras have no counterpart in raylib: `key_state` and `mouse_button_state` count presses exactly, `measure_text_lines` returns baselines, the line
  count and missing glyphs, `set_text_input` turns typed text off, `package_asset_path` finds the files of a program, `renderer_info`,
  `renderer_description` and `frame_stats` describe the renderer.
- A drawing call that Direct3D 12 cannot carry out yet returns one common error there, until [#110](https://github.com/markinspencer/mrknlib/issues/110).

## What changes in existing calls

| Before | From #104 on |
| --- | --- |
| Angles in radians | Degrees in drawing calls, `Camera2D.rotation`, image rotation and gestures. Pure math stays in radians, as in raymath. |
| The window can be resized | Fixed size. Call `set_config_flags(.WINDOW_RESIZABLE)` before `init_window` to allow it. |
| No exit key | Escape closes the window. `set_exit_key(.NULL)` turns that off. |
| `Camera2` with `center` and an offset from the middle | `Camera2D` with `target` and an offset from the top left corner |
| `key_state(key).pressed` | `is_key_pressed(key)`, `is_key_down`, `is_key_released` and `is_key_up` |
| `draw_sprite` with a whole-number source | `draw_texture` with raylib's sets of parameters, fractions and negative sizes that mirror |
| `begin_target(target, color)` clears | `begin_texture_mode(target)` keeps the contents. `clear_background` clears. |
| Text by a whole-number scale | Text by `font_size`, also between whole steps |
| A filter for each draw | `set_texture_filter` and `set_texture_wrap` for each texture |
| `font_size` of a TrueType font counts pixels per em | It is the height from ascent to descent. |
| `play_sound` returns a voice and sounds overlap | `play_sound(sound)` starts that sound again. `load_sound_alias` gives a second one that plays at the same time. |

`begin_drawing` starts a frame. `end_drawing` presents it, waits for the target frame rate and reads the events. Draws return `true` and draw nothing
while the window is minimized, and the pause does not count in the next `get_frame_time`. Closing the window ends an open frame. A program that ignores every result must not crash.

## Types

`Image` and `PixelFormat` keep the content they have today, with the names of raylib.

```jai
Vector2 :: Math.Vector2;
Vector3 :: Math.Vector3;
Vector4 :: Math.Vector4;
Quaternion :: Math.Quaternion;
Rectangle :: struct { x: float32; y: float32; width: float32; height: float32; }
Color :: struct { r: u8; g: u8; b: u8; a: u8 = 255; }
Camera2D :: struct { offset: Vector2; target: Vector2; rotation: float32; zoom: float32 = 1; }
Texture2D :: struct { id: u64; width: s32; height: s32; mipmaps: s32 = 1; format: PixelFormat = .UNCOMPRESSED_R8G8B8A8; }
RenderTexture2D :: struct { id: u64; texture: Texture2D; }
NPatchInfo :: struct { source: Rectangle; left: s32; top: s32; right: s32; bottom: s32; layout: NPatchLayout; }
Font :: struct { id: u64; base_size: s32; }
AudioStream :: struct { id: u64; sample_rate: u32; sample_size: u32; channels: u32; }
Sound :: struct { stream: AudioStream; frame_count: u32; }
```

## Window, monitors, clipboard and cursor

New calls belong to [#107](https://github.com/markinspencer/mrknlib/issues/107), event waiting to [#108](https://github.com/markinspencer/mrknlib/issues/108).

```jai
ConfigFlags :: enum_flags u32 {
    FULLSCREEN_MODE :: 0x2; WINDOW_RESIZABLE :: 0x4; WINDOW_UNDECORATED :: 0x8; WINDOW_TRANSPARENT :: 0x10;
    MSAA_4X_HINT :: 0x20; VSYNC_HINT :: 0x40; WINDOW_HIDDEN :: 0x80; WINDOW_ALWAYS_RUN :: 0x100;
    WINDOW_MINIMIZED :: 0x200; WINDOW_MAXIMIZED :: 0x400; WINDOW_UNFOCUSED :: 0x800; WINDOW_TOPMOST :: 0x1000;
    WINDOW_HIGHDPI :: 0x2000; WINDOW_MOUSE_PASSTHROUGH :: 0x4000; BORDERLESS_WINDOWED_MODE :: 0x8000; INTERLACED_HINT :: 0x1_0000;
}
set_config_flags :: (flags: ConfigFlags);
init_window :: (width: s32, height: s32, title: string) -> bool, string;
init_window_for_host_events :: (width: s32, height: s32, title: string) -> bool, string;
close_window :: ();
window_should_close :: () -> bool;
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
set_window_icon :: (image: Image) -> bool, string;
set_window_icons :: (images: [] Image) -> bool, string;
set_window_title :: (title: string) -> bool, string;
set_window_position :: (x: s32, y: s32) -> bool, string;
set_window_monitor :: (monitor: s32) -> bool, string;
set_window_min_size :: (width: s32, height: s32) -> bool, string;
set_window_max_size :: (width: s32, height: s32) -> bool, string;
set_window_size :: (width: s32, height: s32) -> bool, string;
set_window_opacity :: (opacity: float32) -> bool, string;
set_window_focused :: () -> bool, string;
get_window_handle :: () -> *void;
get_screen_width :: () -> s32;
get_screen_height :: () -> s32;
get_render_width :: () -> s32;
get_render_height :: () -> s32;
get_monitor_count :: () -> s32;
get_current_monitor :: () -> s32;
get_monitor_position :: (monitor: s32) -> Vector2;
get_monitor_width :: (monitor: s32) -> s32;
get_monitor_height :: (monitor: s32) -> s32;
get_monitor_physical_width :: (monitor: s32) -> s32;
get_monitor_physical_height :: (monitor: s32) -> s32;
get_monitor_refresh_rate :: (monitor: s32) -> s32;
get_window_position :: () -> Vector2;
get_window_scale_dpi :: () -> Vector2;
get_monitor_name :: (monitor: s32) -> string;
set_clipboard_text :: (text: string) -> bool, string;
get_clipboard_text :: () -> string, string;
get_clipboard_image :: () -> Image, string;
enable_event_waiting :: () -> bool, string;
disable_event_waiting :: ();
show_cursor :: () -> bool, string;
hide_cursor :: () -> bool, string;
is_cursor_hidden :: () -> bool;
enable_cursor :: () -> bool, string;
disable_cursor :: () -> bool, string;
is_cursor_on_screen :: () -> bool;
```

## Frame, camera, blending, clipping and targets

New calls belong to [#105](https://github.com/markinspencer/mrknlib/issues/105).

```jai
begin_drawing :: () -> bool, string;
end_drawing :: () -> bool, string;
clear_background :: (color: Color) -> bool, string;
begin_mode_2d :: (camera: Camera2D) -> bool, string;
end_mode_2d :: () -> bool, string;
begin_texture_mode :: (target: RenderTexture2D) -> bool, string;
end_texture_mode :: () -> bool, string;
BlendMode :: enum s32 { ALPHA; ADDITIVE; MULTIPLIED; ADD_COLORS; SUBTRACT_COLORS; ALPHA_PREMULTIPLY; CUSTOM; CUSTOM_SEPARATE; }
BlendFactor :: enum s32 {
    ZERO :: 0; ONE :: 1; SRC_COLOR :: 0x0300; ONE_MINUS_SRC_COLOR; SRC_ALPHA; ONE_MINUS_SRC_ALPHA; DST_ALPHA; ONE_MINUS_DST_ALPHA;
    DST_COLOR; ONE_MINUS_DST_COLOR; SRC_ALPHA_SATURATE; CONSTANT_COLOR :: 0x8001; ONE_MINUS_CONSTANT_COLOR; CONSTANT_ALPHA;
    ONE_MINUS_CONSTANT_ALPHA;
}
BlendEquation :: enum s32 { ADD :: 0x8006; MIN; MAX; SUBTRACT :: 0x800A; REVERSE_SUBTRACT; }
begin_blend_mode :: (mode: BlendMode) -> bool, string;
end_blend_mode :: () -> bool, string;
set_blend_factors :: (source: BlendFactor, destination: BlendFactor, equation: BlendEquation) -> bool, string;
set_blend_factors_separate :: (source_rgb: BlendFactor, destination_rgb: BlendFactor, source_alpha: BlendFactor, destination_alpha: BlendFactor, equation_rgb: BlendEquation, equation_alpha: BlendEquation) -> bool, string;
begin_scissor_mode :: (x: s32, y: s32, width: s32, height: s32) -> bool, string;
end_scissor_mode :: () -> bool, string;
get_world_to_screen_2d :: (position: Vector2, camera: Camera2D) -> Vector2;
get_screen_to_world_2d :: (position: Vector2, camera: Camera2D) -> Vector2;
```

## Timing and random values

These calls exist since #101 under other names.

```jai
set_target_fps :: (fps: s32);
get_frame_time :: () -> float32;
get_time :: Basic.seconds_since_init;
get_fps :: () -> s32;
wait_time :: (seconds: float64);
set_random_seed :: (seed: u32);
get_random_value :: (min: s32, max: s32) -> s32;
```

## Keyboard and mouse

These calls exist since #101 under other names. `KeyboardKey` has the members of raylib. `poll_input_events` is for programs that draw
with `draw_frame` or `begin_frame`. Gamepads, touch and gestures follow the same rules.

```jai
poll_input_events :: ();
is_key_pressed :: (key: KeyboardKey) -> bool;
is_key_pressed_repeat :: (key: KeyboardKey) -> bool;
is_key_down :: (key: KeyboardKey) -> bool;
is_key_released :: (key: KeyboardKey) -> bool;
is_key_up :: (key: KeyboardKey) -> bool;
get_key_pressed :: () -> KeyboardKey;
get_char_pressed :: () -> u32;
get_key_name :: (key: KeyboardKey) -> string;
set_exit_key :: (key: KeyboardKey);
MouseButton :: enum u8 { LEFT; RIGHT; MIDDLE; SIDE; EXTRA; FORWARD; BACK; }
MouseCursor :: enum u8 { DEFAULT; ARROW; IBEAM; CROSSHAIR; POINTING_HAND; RESIZE_EW; RESIZE_NS; RESIZE_NWSE; RESIZE_NESW; RESIZE_ALL; NOT_ALLOWED; }
is_mouse_button_pressed :: (button: MouseButton) -> bool;
is_mouse_button_down :: (button: MouseButton) -> bool;
is_mouse_button_released :: (button: MouseButton) -> bool;
is_mouse_button_up :: (button: MouseButton) -> bool;
get_mouse_x :: () -> s32;
get_mouse_y :: () -> s32;
get_mouse_position :: () -> Vector2;
get_mouse_delta :: () -> Vector2;
set_mouse_position :: (x: s32, y: s32);
set_mouse_offset :: (offset_x: s32, offset_y: s32);
set_mouse_scale :: (scale_x: float32, scale_y: float32);
get_mouse_wheel_move :: () -> float32;
get_mouse_wheel_move_v :: () -> Vector2;
set_mouse_cursor :: (cursor: MouseCursor) -> bool, string;
```

## Shapes and splines

New calls belong to [#105](https://github.com/markinspencer/mrknlib/issues/105).

```jai
set_shapes_texture :: (texture: Texture2D, source: Rectangle) -> bool, string;
get_shapes_texture :: () -> Texture2D;
get_shapes_texture_rectangle :: () -> Rectangle;
draw_pixel :: (x: s32, y: s32, color: Color) -> bool, string;
draw_pixel :: (position: Vector2, color: Color) -> bool, string;
draw_line :: (start_x: s32, start_y: s32, end_x: s32, end_y: s32, color: Color) -> bool, string;
draw_line :: (start: Vector2, end: Vector2, color: Color) -> bool, string;
draw_line :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string;
draw_line_strip :: (points: [] Vector2, color: Color) -> bool, string;
draw_line_bezier :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string;
draw_line_dashed :: (start: Vector2, end: Vector2, dash_size: s32, space_size: s32, color: Color) -> bool, string;
draw_triangle :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string;
draw_triangle_gradient :: (v1: Vector2, v2: Vector2, v3: Vector2, c1: Color, c2: Color, c3: Color) -> bool, string;
draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string;
draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, thick: float32, color: Color) -> bool, string;
draw_triangle_fan :: (points: [] Vector2, color: Color) -> bool, string;
draw_triangle_strip :: (points: [] Vector2, color: Color) -> bool, string;
draw_rectangle :: (x: s32, y: s32, width: s32, height: s32, color: Color) -> bool, string;
draw_rectangle :: (position: Vector2, size: Vector2, color: Color) -> bool, string;
draw_rectangle :: (rec: Rectangle, color: Color) -> bool, string;
draw_rectangle :: (rec: Rectangle, origin: Vector2, rotation: float32, color: Color) -> bool, string;
draw_rectangle_gradient_v :: (x: s32, y: s32, width: s32, height: s32, top: Color, bottom: Color) -> bool, string;
draw_rectangle_gradient_h :: (x: s32, y: s32, width: s32, height: s32, left: Color, right: Color) -> bool, string;
draw_rectangle_gradient :: (rec: Rectangle, top_left: Color, bottom_left: Color, bottom_right: Color, top_right: Color) -> bool, string;
draw_rectangle_lines :: (x: s32, y: s32, width: s32, height: s32, color: Color) -> bool, string;
draw_rectangle_lines :: (rec: Rectangle, thick: float32, color: Color) -> bool, string;
draw_rectangle_rounded :: (rec: Rectangle, roundness: float32, segments: s32, color: Color) -> bool, string;
draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s32, color: Color) -> bool, string;
draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s32, thick: float32, color: Color) -> bool, string;
draw_poly :: (center: Vector2, sides: s32, radius: float32, rotation: float32, color: Color) -> bool, string;
draw_poly_lines :: (center: Vector2, sides: s32, radius: float32, rotation: float32, color: Color) -> bool, string;
draw_poly_lines :: (center: Vector2, sides: s32, radius: float32, rotation: float32, thick: float32, color: Color) -> bool, string;
draw_circle :: (center_x: s32, center_y: s32, radius: float32, color: Color) -> bool, string;
draw_circle :: (center: Vector2, radius: float32, color: Color) -> bool, string;
draw_circle_gradient :: (center: Vector2, radius: float32, inner: Color, outer: Color) -> bool, string;
draw_circle_sector :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s32, color: Color) -> bool, string;
draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s32, color: Color) -> bool, string;
draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s32, thick: float32, color: Color) -> bool, string;
draw_circle_lines :: (center_x: s32, center_y: s32, radius: float32, color: Color) -> bool, string;
draw_circle_lines :: (center: Vector2, radius: float32, color: Color) -> bool, string;
draw_circle_lines :: (center: Vector2, radius: float32, thick: float32, color: Color) -> bool, string;
draw_ellipse :: (center_x: s32, center_y: s32, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse_lines :: (center_x: s32, center_y: s32, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string;
draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, thick: float32, color: Color) -> bool, string;
draw_ring :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s32, color: Color) -> bool, string;
draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s32, color: Color) -> bool, string;
draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, segments: s32, thick: float32, color: Color) -> bool, string;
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
```

## Collisions

These calls exist since #101 under other names.

```jai
check_collision_recs :: (rec1: Rectangle, rec2: Rectangle) -> bool;
check_collision_circles :: (center1: Vector2, radius1: float32, center2: Vector2, radius2: float32) -> bool;
check_collision_circle_rec :: (center: Vector2, radius: float32, rec: Rectangle) -> bool;
check_collision_circle_line :: (center: Vector2, radius: float32, p1: Vector2, p2: Vector2) -> bool;
check_collision_point_rec :: (point: Vector2, rec: Rectangle) -> bool;
check_collision_point_circle :: (point: Vector2, center: Vector2, radius: float32) -> bool;
check_collision_point_triangle :: (point: Vector2, p1: Vector2, p2: Vector2, p3: Vector2) -> bool;
check_collision_point_line :: (point: Vector2, p1: Vector2, p2: Vector2, threshold: s32) -> bool;
check_collision_point_line :: (point: Vector2, p1: Vector2, p2: Vector2, threshold: float32) -> bool;
check_collision_point_poly :: (point: Vector2, points: [] Vector2) -> bool;
check_collision_lines :: (start1: Vector2, end1: Vector2, start2: Vector2, end2: Vector2) -> hit: bool, point: Vector2;
get_collision_rec :: (rec1: Rectangle, rec2: Rectangle) -> Rectangle;
```

## Textures and reading back

New calls belong to [#106](https://github.com/markinspencer/mrknlib/issues/106). `load_image_from_screen` and `take_screenshot` belong to [#108](https://github.com/markinspencer/mrknlib/issues/108).

```jai
TextureFilter :: enum u8 { POINT; BILINEAR; TRILINEAR; ANISOTROPIC_4X; ANISOTROPIC_8X; ANISOTROPIC_16X; }
TextureWrap :: enum u8 { REPEAT; CLAMP; MIRROR_REPEAT; MIRROR_CLAMP; }
NPatchLayout :: enum s32 { NINE_PATCH; THREE_PATCH_VERTICAL; THREE_PATCH_HORIZONTAL; }
load_texture :: (file_name: string) -> Texture2D, string;
load_texture_from_image :: (image: Image) -> Texture2D, string;
load_render_texture :: (width: s32, height: s32) -> RenderTexture2D, string;
load_render_texture :: (width: s32, height: s32, format: PixelFormat) -> RenderTexture2D, string;
is_texture_valid :: (texture: Texture2D) -> bool;
is_render_texture_valid :: (target: RenderTexture2D) -> bool;
unload_texture :: (texture: Texture2D) -> bool, string;
unload_render_texture :: (target: RenderTexture2D) -> bool, string;
update_texture :: (texture: Texture2D, pixels: [] u8) -> bool, string;
update_texture :: (texture: Texture2D, rec: Rectangle, pixels: [] u8) -> bool, string;
gen_texture_mipmaps :: (texture: *Texture2D) -> bool, string;
set_texture_filter :: (texture: Texture2D, filter: TextureFilter) -> bool, string;
set_texture_wrap :: (texture: Texture2D, wrap: TextureWrap) -> bool, string;
draw_texture :: (texture: Texture2D, x: s32, y: s32, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, position: Vector2, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, position: Vector2, rotation: float32, scale: float32, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, source: Rectangle, position: Vector2, tint: Color = WHITE) -> bool, string;
draw_texture :: (texture: Texture2D, source: Rectangle, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string;
draw_texture_npatch :: (texture: Texture2D, info: NPatchInfo, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string;
load_image_from_texture :: (texture: Texture2D) -> Image, string;
load_image_from_screen :: () -> Image, string;
take_screenshot :: (file_name: string) -> bool, string;
```

## Text

A game needs these calls now. R5 adds the rest of raylib's text calls.

```jai
get_font_default :: () -> Font;
load_font :: (file_name: string) -> Font, string;
load_font :: (file_name: string, font_size: s32) -> Font, string;
is_font_valid :: (font: Font) -> bool;
unload_font :: (font: Font) -> bool, string;
draw_fps :: (x: s32, y: s32) -> bool, string;
draw_text :: (text: string, x: s32, y: s32, font_size: s32, color: Color) -> bool, string;
draw_text :: (font: Font, text: string, position: Vector2, font_size: float32, spacing: float32, tint: Color) -> bool, string;
draw_text :: (font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32, font_size: float32, spacing: float32, tint: Color) -> bool, string;
measure_text :: (text: string, font_size: s32) -> s32;
measure_text :: (font: Font, text: string, font_size: float32, spacing: float32) -> Vector2;
```

## Sound

A game needs these calls now. R7 adds the rest of raylib's audio calls.

```jai
init_audio_device :: () -> bool, string;
close_audio_device :: ();
is_audio_device_ready :: () -> bool;
set_master_volume :: (volume: float32) -> bool, string;
get_master_volume :: () -> float32;
load_sound :: (file_name: string) -> Sound, string;
load_sound_alias :: (source: Sound) -> Sound, string;
is_sound_valid :: (sound: Sound) -> bool;
unload_sound :: (sound: Sound) -> bool, string;
unload_sound_alias :: (alias: Sound) -> bool, string;
play_sound :: (sound: Sound) -> bool, string;
stop_sound :: (sound: Sound) -> bool, string;
is_sound_playing :: (sound: Sound) -> bool;
set_sound_volume :: (sound: Sound, volume: float32) -> bool, string;
```

## Not covered yet

| Missing | Where it goes |
| --- | --- |
| CPU images, colors, gamepads, touch, gestures, files, recordings, random sequences and the matrix of a 2D camera under raylib's names | #104, right after the calls above. The rules are the same. |
| Opening links, trace messages, compression, Base64 and checksums | #104 with the files |
| Presenting by hand with `SwapScreenBuffer` | R8 |
| `depth` of a target, and `texture`, `recs` and `glyphs` of a font | #106 and R5, as further fields |
| Custom shaders | [#109](https://github.com/markinspencer/mrknlib/issues/109), with raylib's calls |
| Vertical sync off, multisampling, transparent and interlaced windows | #107 after the preview. Their flags return an error until then. |
| Compressed files on the GPU, native formats, supplied mip levels, other target formats and depth | #106 after the preview |
| Alignment and diagonal coverage of thin lines, compared with raylib | #105 after the preview |
| The other text calls | R5 |
| 3D calls | R6. Until then they keep their present names. |
| Pausing, pitch, pan, music and streams | R7 |
| The new drawing calls on Direct3D 12 | [#110](https://github.com/markinspencer/mrknlib/issues/110) |
