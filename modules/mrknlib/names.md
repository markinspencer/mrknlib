# Old and new names

The calls follow raylib now. This page helps you to update a program that was
written for mrknlib before Release 3. The compiler finds every old name. The
first section lists what it cannot find. The last two are the
[new calls](#new-calls) and some help to
[translate a raylib program](#translate-a-raylib-program).

## What changed without a new name

- **Angles.** 2D drawing calls take degrees, as raylib does. `Camera2D.rotation`
  is in degrees too. `rotation(radians)` of a `Transform2`, `fov_y` of a
  `Camera3D` and the matrix and quaternion calls still take radians.
- **Window size.** The title moved to the end. The window keeps its size unless
  you call `set_config_flags(.WINDOW_RESIZABLE)` first.
- **Exit key.** Escape closes the window. `set_exit_key(.NULL)` turns that off.
- **Typed text.** It is on after `init_window`. `set_text_input(false)` turns it
  off.
- **2D camera.** `offset` counts from the top left corner of the window and no
  longer from the middle. The camera no longer follows a resize by itself.
- **Text size.** `font_size` is a height in pixels and no longer a multiple. The
  first `draw_text` argument is the text, or the font if you pass one.
- **Mouse.** `get_mouse_delta()` ignores the scale of `set_mouse_scale`. Mouse
  buttons count from 0.
- **Sound.** A sound plays once at a time. Playing it again starts it over. For
  sounds that overlap, use `load_sound_alias`. Unloading a sound stops it.
- **Texture parts.** `source` is a `Rectangle` and has no "whole texture"
  default. `dest` gives the size in pixels instead of a scale.
- **Results.** `end_frame(owner)` returns `ok, error, presented`. A minimized
  window is no error, so `ok` is true and `presented` is false.
- **Recorded input.** `save_input_events` writes the new key names and raylib's
  key numbers. Record old files again.

## Window, time and frames

| Old | New |
| --- | --- |
| `open_window(title, width, height)` | `init_window(width, height, title)` |
| `open_window_for_host_events` | `init_window_for_host_events`, same new order |
| `window_size()` | `get_screen_width()`, `get_screen_height()` |
| `drawable_size()` | `get_render_width()`, `get_render_height()` |
| `frame_time()`, `elapsed_time()`, `fps()` | `get_frame_time()`, `get_time()`, `get_fps()` |
| `wait_seconds` | `wait_time` |
| `poll_events()` | `poll_input_events()`. `end_drawing()` calls it for you. |
| `present_clear(color)` | `begin_drawing()`, `clear_background(color)`, `end_drawing()` |
| `begin_target(target, color)` | `begin_texture_mode(target)`, then `clear_background(color)` |
| `end_target()` | `end_texture_mode()` |
| `mrknlib.sdl_events` | `#import "mrknlib/sdl_events"` |
| `Frame_Owner`, `Frame_Status`, `Frame_Stats`, `Loop_Frame_Status` | `FrameOwner`, `FrameStatus`, `FrameStats`, `LoopFrameStatus` |
| `Renderer_Info`, `Renderer_Backend`, `Swapchain_Format` | `RendererInfo`, `RendererBackend`, `SwapchainFormat` |

`draw_frame`, `begin_frame`, `end_frame` and `cancel_frame` keep their names.

## Input

| Old | New |
| --- | --- |
| `key_state(key).pressed`, `.held`, `.released` | Still there. Shorter: `is_key_pressed(key)`, `is_key_down(key)`, `is_key_released(key)` |
| `mouse_button_state(button)` | Still there. Shorter: `is_mouse_button_pressed(button)` and the like |
| `key_repeat_count(key)` | `is_key_pressed_repeat(key)`, true or false |
| `next_pressed_key()` | `get_key_pressed()`, `.NULL` when there is none left |
| `next_character()` | `get_char_pressed()`, 0 when there is none left |
| `key_name` | `get_key_name` |
| `pointer_position()`, `pointer_delta()` | `get_mouse_position()`, `get_mouse_delta()`, each a `Vector2` |
| `set_pointer_position(x, y)` | `set_mouse_position(x, y)` with whole numbers |
| `set_pointer_transform(offset, scale)` | `set_mouse_offset(x, y)`, `set_mouse_scale(x, y)` |
| `pointer_in_window()` | `is_cursor_on_screen()` |
| `wheel_movement()` | `get_mouse_wheel_move_v()` |
| `dominant_wheel_movement()` | `get_mouse_wheel_move()` |
| `set_cursor_visible(true)`, `set_cursor_visible(false)` | `show_cursor()`, `hide_cursor()` |
| `set_cursor_locked(true)`, `set_cursor_locked(false)` | `disable_cursor()`, `enable_cursor()`, which also shows the cursor |
| `cursor_hidden()` | `is_cursor_hidden()` |
| `set_cursor_shape` | `set_mouse_cursor` |
| `clipboard_text()`, `clipboard_image()` | `get_clipboard_text()`, `get_clipboard_image()` |
| `Key`, `Mouse_Button`, `Cursor_Shape`, `Button_State` | `KeyboardKey`, `MouseButton`, `MouseCursor`, `KeyState` |

### Keys

| Old | New |
| --- | --- |
| `.NONE` | `.NULL` |
| `._0` to `._9` | `.ZERO` to `.NINE` |
| `.LEFT_CTRL`, `.RIGHT_CTRL` | `.LEFT_CONTROL`, `.RIGHT_CONTROL` |
| `.LEFT_GUI`, `.RIGHT_GUI` | `.LEFT_SUPER`, `.RIGHT_SUPER` |
| Mouse `.X1`, `.X2` | `.SIDE`, `.EXTRA` |

All other keys keep their names. The numbers behind them are raylib's now and
no longer SDL's scancodes. A key without a name is not reported. An
`if #complete` switch over the keys needs a case for every member of
[KeyboardKey](platform/keys.jai), including the new ones such as `.NULL`,
`.MINUS`, `.CAPS_LOCK` and `.KP_1`. Leave out `#complete` to handle only the keys
your program uses.

## Drawing

| Old | New |
| --- | --- |
| `draw_rectangle(x, y, width, height, color)` with fractions | `draw_rectangle(.{x, y, width, height}, color)`. The old form takes whole numbers. |
| `draw_circle_outline(center, radius, thickness, color)` | `draw_circle_lines(center, radius, thick, color)` |
| `draw_sprite(texture, position)` | `draw_texture(texture, position)` |
| `draw_sprite(texture, position, source, origin, scale, rotation, tint)` | `draw_texture(texture, source, dest, origin, rotation, tint)` |
| `create_render_target`, `resize_render_target` | `load_render_texture`, `resize_render_texture` |
| `release_texture(target)` | `unload_render_texture(target)` |
| `release_texture(texture)` | `unload_texture(texture)` |
| `Texture`, `Texture_Filter` | `Texture2D`, `TextureFilter` |
| Filter `.NEAREST`, `.LINEAR` | `.POINT`, `.BILINEAR` |
| `Sprite_Source` | `Rectangle` |
| `begin_effect`, `end_effect` | `effects.begin_effect`, `effects.end_effect` with `effects :: #import "mrknlib/effects";` |

A render texture is a `RenderTexture2D` and draws as `target.texture`.

To translate a full `draw_sprite`, multiply the size of the part by the old
scale for `dest`, and the old origin by the scale too.

```jai
draw_texture(texture, .{8, 0, 8, 8}, .{position.x, position.y, 8 * scale, 8 * scale},
             .{4 * scale, 4 * scale}, radians * 180 / PI);
```

## Text

| Old | New |
| --- | --- |
| `draw_default_text(text, position, scale, tint)` | `draw_text(text, x, y, font_size, color)` |
| `measure_default_text(text, scale)` | `measure_text(text, font_size)`, the width only |
| `draw_text(font, text, position, scale, tint)` | `draw_text(font, text, position, font_size, spacing, tint)` |
| `measure_text(font, text, scale)` | `measure_text_lines(font, text, font_size, spacing)` for all numbers, `measure_text` for width and height |
| `load_truetype_font(path, pixel_size)` | `load_font(file_name, font_size)` |
| `release_font` | `unload_font` |
| `Text_Metrics` | `TextMetrics` with `float32` fields |

`xx (font.base_size * 2)` as `font_size` and 0 as `spacing` is the old scale 2.
Lines are 2 pixels further apart, as in raylib. The built-in font is raylib's
now, with base size 10 instead of 13.
A TrueType size means the full line height now, so the same number gives
smaller letters than before.

## Cameras

| Old | New |
| --- | --- |
| `Camera2`, `Camera3` | `Camera2D`, `Camera3D` |
| `Camera2.center` | `Camera2D.target` |
| `Camera2.offset`, from the middle | `Camera2D.offset`, from the top left. Add half the window size. |
| `world_to_screen(camera, world, size)` | `get_world_to_screen_2d(position, camera)` |
| `screen_to_world(camera, screen, size)` | `get_screen_to_world_2d(position, camera)` |
| `camera_matrix(camera, size)` for 2D | `get_camera_matrix_2d(camera)` |

The two conversions return only the point. The fields have raylib's order now,
so write them with their names. In a window of 800 by 450, `Camera2.{.{18, 4}, 2}`
becomes:

```jai
camera := Camera2D.{target = .{18, 4}, offset = .{400, 225}, zoom = 2};
```

The other camera calls keep their names.

## Sound

| Old | New |
| --- | --- |
| `open_audio()`, `close_audio()` | `init_audio_device()`, `close_audio_device()` |
| `release_sound` | `unload_sound`, or `unload_sound_alias` for an alias |
| `voice := play_sound(sound, volume)` | `set_sound_volume(sound, volume)`, `play_sound(sound)` |
| `stop_sound(voice)`, `is_sound_playing(voice)`, `set_sound_volume(voice, volume)` | The same names with the sound |
| `Voice` | None. Use a second `Sound` from `load_sound_alias`. |
| `sound.frames`, `sound.channels`, `sound.sample_rate` | `sound.frame_count`, `sound.stream.channels`, `sound.stream.sample_rate` |

## Math and collisions

| Old | New |
| --- | --- |
| `Vec2`, `Vec3`, `Vec4` | `Vector2`, `Vector3`, `Vector4` from Jai's `Math` module |
| `lerp`, `normalize`, `slerp` with a `Quaternion` | See [quaternions](matrices.md) |
| `rectangles_overlap` | `check_collision_recs` |
| `rectangle_intersection` | `get_collision_rec`, which returns only the rectangle. It is empty if there is none. |
| `point_in_rectangle`, `point_in_circle`, `point_in_triangle`, `point_in_polygon` | `check_collision_point_rec`, `check_collision_point_circle`, `check_collision_point_triangle`, `check_collision_point_poly` |
| `circles_overlap`, `circle_overlaps_rectangle` | `check_collision_circles`, `check_collision_circle_rec` |
| `circle_touches_segment`, `point_near_segment` | `check_collision_circle_line`, `check_collision_point_line` |
| `segment_intersection` | `check_collision_lines`, which returns `hit` first and then the point |
| `quadratic_bezier_point`, `cubic_bezier_point` | `get_spline_point_bezier_quadratic`, `get_spline_point_bezier_cubic` |
| `catmull_rom_point`, `b_spline_point` | `get_spline_point_catmull_rom`, `get_spline_point_basis` |
| `random_value` | `get_random_value` |

`Rectangle` also names a type in Jacket's `Windows` module. If you import both,
give one of the imports a name.

## Colors and images

| Old | New |
| --- | --- |
| `color.red`, `.green`, `.blue`, `.alpha` | `color.r`, `.g`, `.b`, `.a` |
| `color_from_hex`, `color_to_hex` | `get_color`, `color_to_int` |
| `color_from_vec4`, `color_to_vec4` | `color_from_normalized`, `color_normalize` |
| `color_to_hsv` with three results | `color_to_hsv` with one `Vector3` |
| `with_alpha` | `color_alpha` or `fade` |
| `tint_color`, `adjust_brightness`, `adjust_contrast` | `color_tint`, `color_brightness`, `color_contrast` |
| `lerp` of two colors | `color_lerp` |
| `blend_colors(top, bottom)` | `color_alpha_blend(bottom, top, WHITE)`, the other way round |
| `Pixel_Format` | `PixelFormat` |
| `.GRAY8`, `.GRAY_ALPHA8` | `.UNCOMPRESSED_GRAYSCALE`, `.UNCOMPRESSED_GRAY_ALPHA` |
| `.R5G6B5`, `.R5G5B5A1`, `.R4G4B4A4` | The same with `UNCOMPRESSED_` in front |
| `.RGB8`, `.RGBA8` | `.UNCOMPRESSED_R8G8B8`, `.UNCOMPRESSED_R8G8B8A8` |
| `.GRAY32F`, `.RGB32F`, `.RGBA32F` | `.UNCOMPRESSED_R32`, `.UNCOMPRESSED_R32G32B32`, `.UNCOMPRESSED_R32G32B32A32` |
| `.GRAY16F`, `.RGB16F`, `.RGBA16F` | `.UNCOMPRESSED_R16`, `.UNCOMPRESSED_R16G16B16`, `.UNCOMPRESSED_R16G16B16A16` |
| Compressed formats such as `.DXT1_RGB` | The same with `COMPRESSED_` in front. PVRTC is spelled `PVRT`. |

The image calls themselves keep their names for now.

## New calls

| Calls | What they do |
| --- | --- |
| `begin_mode_2d`, `end_mode_2d` | Draw through a [2D camera](cameras.md#2d-camera). You no longer move each point yourself. |
| `draw_triangle`, `draw_triangle_fan`, `draw_triangle_strip`, `draw_poly`, `draw_rectangle_rounded`, `draw_circle_sector`, `draw_ring`, `draw_ellipse` | [Filled shapes](shapes.md#filled-shapes) |
| `draw_rectangle_gradient_v`, `draw_rectangle_gradient_h`, `draw_rectangle_gradient`, `draw_triangle_gradient`, `draw_circle_gradient` | [Shapes that change color](shapes.md#color-gradients) |
| `draw_rectangle_lines`, `draw_triangle_lines`, `draw_poly_lines` and others with `_lines` | [Outlines](shapes.md#outlines), one pixel wide or with `thick` |
| `draw_line_strip`, `draw_line_dashed`, `draw_line_bezier`, `draw_spline_linear`, `draw_spline_catmull_rom` and others with `draw_spline_` | [Lines and curves](shapes.md#lines-and-curves) |
| `set_shapes_texture`, `get_shapes_texture`, `get_shapes_texture_rectangle` | [Fill shapes with a texture](drawing-modes.md#fill-shapes-with-a-texture) |
| `begin_scissor_mode`, `end_scissor_mode` | [Draw only inside a rectangle](drawing-modes.md#draw-inside-a-rectangle), Vulkan only |
| `begin_blend_mode`, `end_blend_mode`, `set_blend_factors`, `set_blend_factors_separate` | [Mix colors](drawing-modes.md#mix-colors-with-what-is-already-there) with what is already drawn, Vulkan only |

## Translate a raylib program

- `DrawText` becomes `draw_text` and `BeginMode2D` becomes `begin_mode_2d`.
- The endings `V`, `Rec`, `Ex` and `Pro` go away. `DrawTexture`, `DrawTextureV`,
  `DrawTextureEx`, `DrawTextureRec` and `DrawTexturePro` are all `draw_texture`.
- Constants lose their prefix. `KEY_SPACE` is `.SPACE` and `BLEND_ADDITIVE` is
  `.ADDITIVE`.
- A render texture is not upside down here. Draw it without the minus in front of
  its height.
- raylib programs often draw a render texture inside
  `BeginBlendMode(BLEND_ALPHA_PREMULTIPLY)`. Leave that out. The colors are right
  without it, and with it the transparent parts get too bright.
- Call `reset_temporary_storage()` once in every pass of your loop.

[Still missing](README.md#what-is-still-missing) lists what mrknlib does not have
yet.
