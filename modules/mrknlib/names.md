# Old and new names

The calls follow raylib now. This page helps you to update a program that was
written for mrknlib before Release 3. The compiler finds every old name. The
first section lists what it cannot find. The last two are the
[new calls](#new-calls) and some help to
[translate a raylib program](#translate-a-raylib-program).

## What changed without a new name

- **Angles.** 2D drawing calls take degrees, as raylib does. `Camera2D.rotation`
  is in degrees too, and so is `Camera3D.fovy`. `rotation(radians)` of a
  `Transform2` and the matrix and quaternion calls still take radians.
- **Window size.** The title moved to the end. The window keeps its size unless
  you call `set_config_flags(.WINDOW_RESIZABLE)` first.
- **Exit key.** Escape closes the window. `set_exit_key(.NULL)` turns that off.
- **Typed text.** It is on after `init_window`. `set_text_input(false)` turns it
  off.
- **2D camera.** `offset` counts from the top left corner of the window and no
  longer from the middle. The camera no longer follows a resize by itself.
- **3D camera.** Without a `target` it looks at the origin and no longer at
  (0, 0, -1).
  `Camera3D.{}` therefore has no direction, and `begin_mode_3d` returns an error.
  The angle of view is 45 degrees and no longer 60. The camera shows what is
  between 0.05 and 4000 units away. That used to be 0.1 and 1000.
- **3D views.** Several views of one frame [share their depth](3d.md#what-covers-what),
  so the first one can cover things in the second. Call `clear_background` between
  them to start over. At the same distance the later drawing wins and no longer the
  first. A point exactly on the far plane is visible.
- **Meshes.** They follow `set_texture_filter` and `set_texture_wrap` of their texture
  now, and the alpha of the texture counts. Places outside of 0 to 1 repeat the
  texture. `set_texture_wrap(texture, .CLAMP)` brings the old edges back.
- **3D camera movement.** `update_camera` takes its time from `get_frame_time()`.
  The right stick turns by up to 0.006 radians per call at any frame rate.
- **Rays.** `Ray.{}` has no direction. It used to point along -Z.
- **Text size.** `font_size` is a height in pixels and no longer a multiple. The
  first `draw_text` argument is the text, or the font if you pass one.
- **Mouse.** `get_mouse_delta()` ignores the scale of `set_mouse_scale`. Mouse
  buttons count from 0.
- **Sound.** A sound plays once at a time. Playing it again starts it over. For
  sounds that overlap, use `load_sound_alias`. Unloading a sound stops it.
- **Texture parts.** `source` is a `Rectangle` and has no "whole texture"
  default. `dest` gives the size in pixels instead of a scale.
- **Empty matrices.** `Matrix` is `Matrix4` of Jai's `Math` now. `Matrix.{}` and
  `m: Matrix;` are all zeros and no longer the identity. Write
  `matrix_identity()`. Also check `.{}` as an argument and matrices in your own
  structs.
- **Numbers of a matrix in memory.** They come row by row now. They used to come
  column by column, which is `transpose(matrix).floats`.
- **Results.** `end_frame(owner)` returns `ok, error, presented`. A minimized
  window is no error, so `ok` is true and `presented` is false.
- **Triggers.** The triggers of a gamepad go from -1 at rest to 1, as in raylib.
  They used to go from 0 to 1.
- **Dropped files.** They stay until you call `unload_dropped_files` or the next
  files are dropped. They used to be gone after one frame.
- **Brightness and contrast of an image.** They are whole numbers from -255 to 255
  and from -100 to 100. They used to go from -1 to 1.
- **Whole numbers.** Positions, sizes, counts and indexes are `int` and no longer
  `s32`. Code that writes the type of a call has to change, for example a
  variable that holds `draw_rectangle`. `draw_texture(texture, xx position, xx tint)`
  now takes `xx position` as a whole number and does not compile. Leave out the
  `xx`, which a `Vector2` and a `Color` do not need.
- **Freed images.** `unload_image(image)` does not empty your variable. Do not use
  or free the image again.
- **Recorded input.** The files contain the new key names, raylib's key numbers
  and triggers from -1 to 1. Record old files again.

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
| `dropped_files()` | `load_dropped_files()`, then `unload_dropped_files(files)`. `is_file_dropped()` tells whether there are any. |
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

### Gamepads, touch and gestures

| Old | New |
| --- | --- |
| `gamepad_connected`, `gamepad_name` | `is_gamepad_available`, `get_gamepad_name` |
| `gamepad_button_state(gamepad, button)` | Still there. Shorter: `is_gamepad_button_pressed(gamepad, button)` and the like |
| `next_pressed_gamepad_button()` | `get_gamepad_button_pressed()`. It returns the last button of this pass, the same one on every call. |
| `gamepad_axis(gamepad, axis)`, `gamepad_axis_count` | `get_gamepad_axis_movement(gamepad, axis)`, `get_gamepad_axis_count` |
| `add_gamepad_mappings`, `vibrate_gamepad` | `set_gamepad_mappings`, `set_gamepad_vibration` |
| `Gamepad_Button`, `Gamepad_Axis` | `GamepadButton`, `GamepadAxis` with raylib's names, for example [`.RIGHT_FACE_DOWN`](gamepads.md#buttons) |
| `touch_contacts()` | `get_touch_point_count()`, then `get_touch_position(index)` and `get_touch_point_id(index)` |
| `set_enabled_gestures` | `set_gestures_enabled` |
| `current_gesture()` | `is_gesture_detected(gesture)`, `get_gesture_detected()` and one call for each number, such as `get_gesture_drag_vector()`. [Angles are degrees.](gestures.md#gestures) |
| `Gesture.DOUBLE_TAP` | `Gesture.DOUBLETAP` |

### Recording

| Old | New |
| --- | --- |
| `Input_Event`, `Input_Event_Kind` | `AutomationEvent` with `type` instead of `kind`, `AutomationEventType` |
| `load_input_events(path)` | `load_automation_event_list(file_name)`. An empty name gives an empty list. |
| `save_input_events(path, events)` | `export_automation_event_list(list, file_name)` |
| `start_recording_input(first_frame)` | `set_automation_event_list(*list)`, `set_automation_event_base_frame(frame)`, `start_automation_event_recording()` |
| `stop_recording_input()` | `stop_automation_event_recording()`. The events are in your list. |
| `play_input_event(event)` | `play_automation_event(event)` |
| `array_free(events)` | `unload_automation_event_list(list)` |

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
| `create_texture(width, height, pixels)` | `load_texture_from_image(.{data = pixels, width = width, height = height})`. The rows must follow each other without gaps. |
| `create_texture_with_mipmaps(width, height, pixels)` | Put the pixels into an image, then call `image_mipmaps(*image)` and `load_texture_from_image(image)`. |
| `Texture`, `Texture_Filter` | `Texture2D`, `TextureFilter` |
| Filter `.NEAREST`, `.LINEAR` | `.POINT`, `.BILINEAR` |
| `Sprite_Source` | `Rectangle` |
| `begin_effect`, `end_effect` | [Own shaders](shaders.md) with `begin_shader_mode`. On Direct3D 12 still `effects.begin_effect`, `effects.end_effect` with `effects :: #import "mrknlib/effects";` |

A render texture is a `RenderTexture2D` and draws as `target.texture`. Its third
field is [`depth`](textures.md#the-depth-of-a-render-texture), so name the fields if
you write one yourself: `.{id = id, texture = texture}`.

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

### 3D camera

| Old | New |
| --- | --- |
| `begin_3d(camera)`, `end_3d()` | `begin_mode_3d(camera)`, `end_mode_3d()` |
| `Camera3D.fov_y` in radians | `Camera3D.fovy` in degrees |
| `Camera3D.near`, `Camera3D.far` | `set_clip_planes(near, far)` for every camera |
| `project_to_screen(camera, world, size)` | `get_world_to_screen(position, camera)`, or with `width` and `height` at the end |
| `screen_to_ray(camera, screen, size)` | `get_screen_to_world_ray(position, camera)`, or with `width` and `height` at the end |
| `camera_matrix(camera)` | `get_camera_matrix(camera)` |
| `update_camera(*camera, mode, seconds)` | `update_camera(*camera, mode)` |
| `move_camera(*camera, forward, right, up, yaw, pitch, roll, zoom)` | `update_camera(*camera, .{forward, right, up}, .{yaw, pitch, roll}, zoom)` with the turns in degrees |
| `Camera_Mode` | `CameraMode` |

To keep the picture of an old camera, write its defaults down. The old `target` was
the fixed point (0, 0, -1), wherever the camera stood. Set the planes after
`init_window`:

```jai
set_clip_planes(0.1, 1000);
camera := Camera3D.{target = .{0, 0, -1}, fovy = 60};
```

`get_world_to_screen` gives the mirrored place for a point behind the camera, with
`false`. `project_to_screen` used to give (0, 0). A failed
`get_screen_to_world_ray` gives a `Ray` of zeros.

## Meshes

| Old | New |
| --- | --- |
| `create_mesh(vertices, indices)` | Fill in a [`Mesh`](3d.md#the-arrays-of-a-mesh) and call `upload_mesh(*mesh, false)` |
| `Mesh_Vertex.position`, `.uv` | The arrays `Mesh.vertices` with three numbers and `Mesh.texcoords` with two numbers for each vertex |
| `release_mesh(mesh)` | `unload_mesh(mesh)` |
| `draw_mesh(mesh, texture, filter, transform, tint)` | `draw_mesh(mesh, material, transform)`. Texture and tint are the texture and the color of the [material](3d.md#materials). The filter belongs to the texture: `set_texture_filter`. |
| `draw_mesh(mesh, transform = pose, tint = color)` | The same with a material without a texture |
| `draw_mesh_instances(mesh, texture, copies)` | `draw_mesh_instanced(mesh, material, transforms, tints)` with two lists |
| `draw_mesh_instances_in_view(mesh, texture, copies)` | `draw_mesh_instanced(mesh, material, transforms, tints, cull = true)` |
| `Transform3` of a mesh | A `Matrix`, for example from `matrix_translate` and `matrix_multiply` |
| `Obj_Model` | [`Model`](models.md) |
| `model.mesh` | The elements of `model.meshes`. A file with several materials gives several meshes. |
| `load_obj(path)` | [`load_model(file_name)`](models.md). Call `init_window` first. The meshes are uploaded, and `model.meshes[0].vertices` and `texcoords` have the corners. There are three for each triangle and no `indices`. |
| `min` and `max` of a loaded model | `get_model_bounding_box(model)` |
| `release_model(*model)` | `unload_model(model)` |

The [lit mesh calls](lighting.md#one-light-on-both-renderers) keep their names, `Transform3` and `Mesh_Instance`.
This gives the matrix of a `Transform3`:

```jai
matrix_of :: (using transform: Transform3) -> Matrix {
    return .{x_axis.x, y_axis.x, z_axis.x, offset.x,
             x_axis.y, y_axis.y, z_axis.y, offset.y,
             x_axis.z, y_axis.z, z_axis.z, offset.z,
             0, 0, 0, 1};
}
```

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
| `random_value`, `random_sequence` | `get_random_value`, `load_random_sequence` |

`Rectangle` also names a type in Jacket's `Windows` module. If you import both,
give one of the imports a name.

### Matrices and rotations

The calls have raymath's names now. Angles are still in radians.

| Old | New |
| --- | --- |
| `Matrix.{}` | `matrix_identity()` |
| `matrix.offset.x`, `.y`, `.z` | `matrix._14`, `matrix._24`, `matrix._34` |
| `matrix.x_axis.y` and the other fields | `matrix._21`, the row first and then the column |
| `(cast(*[16] float32) *matrix).*` | `transpose(matrix).floats` |
| `apply(matrix, point)` | `vector2_transform(point, matrix)`, `vector3_transform(point, matrix)`, the other way round. `matrix * v` for a `Vector4`. |
| `trace`, `determinant`, `inverse_matrix` | `matrix_trace`, `matrix_determinant`, `matrix_invert`. `transpose` keeps its name. If your program also imports `Math`, `determinant` still compiles, but it loses very small and very large scales. |
| `translation_matrix(offset)`, `scaling_matrix(factors)` | `matrix_translate(x, y, z)`, `matrix_scale(x, y, z)` |
| `rotation_matrix(axis, radians)`, `rotation_matrix(rotation)` | `matrix_rotate(axis, angle)`, `quaternion_to_matrix(q)` |
| `frustum_matrix`, `perspective_matrix`, `orthographic_matrix`, `look_at_matrix` | `matrix_frustum`, `matrix_perspective`, `matrix_ortho`, `matrix_look_at` |
| `compose_matrix`, `decompose_matrix` | `matrix_compose`, `matrix_decompose` |
| `unproject` | `vector3_unproject` |
| `rotate(v, axis, radians)` | `vector3_rotate_by_axis_angle(v, axis, angle)`. `rotate(v, radians)` and `rotate(v, rotation)` stay. |
| `rotation_about(axis, radians)`, `axis_angle(rotation)` | `quaternion_from_axis_angle(axis, angle)`, `quaternion_to_axis_angle(q)` |
| `rotation_between(from, to)` | `quaternion_from_vector3_to_vector3(from, to)` |
| `rotation_from_euler(radians)`, `euler_angles(rotation)` | `quaternion_from_euler(pitch, yaw, roll)` with three numbers, `quaternion_to_euler(q)` |
| `inverse_rotation` | `quaternion_invert` |
| `cubic_hermite` with a `Quaternion` | `quaternion_cubic_hermite_spline` |

## Colors and pixel formats

| Old | New |
| --- | --- |
| `color.red`, `.green`, `.blue`, `.alpha` | `color.r`, `.g`, `.b`, `.a` |
| `color_from_hex`, `color_to_hex` | `get_color`, `color_to_int` |
| `color_from_vec4`, `color_to_vec4` | `color_from_normalized`, `color_normalize` |
| `color_to_hsv` with three results | `color_to_hsv` with one `Vector3` |
| `with_alpha` | `color_alpha` or `fade` |
| `tint_color`, `adjust_brightness`, `adjust_contrast` | `color_tint`, `color_brightness`, `color_contrast` |
| `lerp` of two colors | `color_lerp` |
| `blend_colors(top, bottom)` | `color_alpha_blend(bottom, top)`, the other way round |
| `Pixel_Format` | `PixelFormat` |
| `.GRAY8`, `.GRAY_ALPHA8` | `.UNCOMPRESSED_GRAYSCALE`, `.UNCOMPRESSED_GRAY_ALPHA` |
| `.R5G6B5`, `.R5G5B5A1`, `.R4G4B4A4` | The same with `UNCOMPRESSED_` in front |
| `.RGB8`, `.RGBA8` | `.UNCOMPRESSED_R8G8B8`, `.UNCOMPRESSED_R8G8B8A8` |
| `.GRAY32F`, `.RGB32F`, `.RGBA32F` | `.UNCOMPRESSED_R32`, `.UNCOMPRESSED_R32G32B32`, `.UNCOMPRESSED_R32G32B32A32` |
| `.GRAY16F`, `.RGB16F`, `.RGBA16F` | `.UNCOMPRESSED_R16`, `.UNCOMPRESSED_R16G16B16`, `.UNCOMPRESSED_R16G16B16A16` |
| Compressed formats such as `.DXT1_RGB` | The same with `COMPRESSED_` in front. PVRTC is spelled `PVRT`. |

## Images

Every call that changes an image starts with its address, `*image`.

| Old | New |
| --- | --- |
| `image.pixels`, `image.mip_levels` | `image.data`, `image.mipmaps` |
| `release_image(*image)` | `unload_image(image)` |
| `copy_image` | `image_copy` |
| `image_is_valid` | `is_image_valid` |
| `image_from_pixels(pixels, width, height)` | `image_copy(.{data = pixels, width = width, height = height})`. Without `image_copy` the image borrows the pixels. |
| `create_image(width, height, color)` | `gen_image_color(width, height, color)`, then `image_format` for another format |
| `decode_image(bytes, type)` | `load_image_from_memory(file_type, file_data)`, the other way round |
| `load_raw_image` | `load_image_raw` |
| `load_image_animation`, `decode_image_animation`, `release_image_animation` | `load_image_anim`, `load_image_anim_from_memory`, `unload_image`. All frames are [one after the other in one image](image-files.md#animations). |
| `export_image(path, image)` | `export_image(image, file_name)`, the other way round |
| `encode_image(image, type)` | `export_image_to_memory(image, file_type)` |
| `export_image_code(path, image, name)` | `export_image_as_code(image, file_name)`. The file gives the constant its name. |

### Make images

| Old | New |
| --- | --- |
| `gradient_image`, `radial_gradient_image`, `square_gradient_image` | `gen_image_gradient_linear`, `gen_image_gradient_radial`, `gen_image_gradient_square` |
| `checked_image`, `white_noise_image`, `cellular_image` | `gen_image_checked`, `gen_image_white_noise`, `gen_image_cellular` |
| `perlin_noise_image` | `gen_image_perlin_noise(width, height, offset_x, offset_y, scale)` |
| `image_region`, `image_from_channel(image, .RED)` | `image_from_image`, `image_from_channel(image, 0)` |

### Change images

| Old | New |
| --- | --- |
| `convert_image` | `image_format` |
| `resize_image` with `.BICUBIC` or `.NEAREST` | `image_resize`, `image_resize_nn` |
| `resize_canvas`, `pad_to_power_of_two`, `crop_image` | `image_resize_canvas`, `image_to_pot`, `image_crop` |
| `build_mip_levels` | `image_mipmaps` |
| `flip_image` | `image_flip_vertical`, `image_flip_horizontal` |
| `rotate_image(*image, radians)`, `turn_image` | `image_rotate(*image, degrees)`, `image_rotate_cw`, `image_rotate_ccw` |
| `tint_image`, `invert_image`, `replace_image_color` | `image_color_tint`, `image_color_invert`, `image_color_replace` |
| `adjust_image_contrast`, `adjust_image_brightness` | `image_color_contrast`, `image_color_brightness` |
| `trim_transparent`, `clear_transparent`, `mask_alpha`, `premultiply_alpha` | `image_alpha_crop`, `image_alpha_clear`, `image_alpha_mask`, `image_alpha_premultiply` |
| `blur_image`, `convolve_image` | `image_blur_gaussian`, `image_kernel_convolution` |
| `dither_image(*image, .R5G6B5)` | `image_dither(*image, 5, 6, 5, 0)` |

### Read pixels

| Old | New |
| --- | --- |
| `color, ok := read_pixel(image, x, y)` | `color, error := get_image_color(image, x, y)` |
| `color, ok := read_pixel(bytes, format)`, `write_pixel(bytes, format, color)` | `color, error := get_pixel_color(bytes, format)`, `set_pixel_color(bytes, color, format)` |
| `pixel_data_size` | `get_pixel_data_size` |
| `image_colors`, `image_palette` | `load_image_colors`, `load_image_palette` |
| `image_alpha_border` | `get_image_alpha_border` |

### Paint on images

| Old | New |
| --- | --- |
| `clear_image` | `image_clear_background` |
| `paint_pixel`, `paint_line`, `paint_rectangle`, `paint_circle`, `paint_triangle` and the others | `image_draw_pixel`, `image_draw_line` and so on, with the parameters of `draw_pixel`, `draw_line` and so on |
| `paint_image` | `image_draw_image`, with the parameters of `draw_texture`. [Scaled parts are smooth now.](image-painting.md#draw-one-image-into-another) |

## Files, paths and data

| Old | New |
| --- | --- |
| `read_file`, `write_file` | `load_file_data`, `save_file_data` |
| `read_text`, `write_text` | `load_file_text`, `save_file_text` |
| `write_bytes_as_code(path, data)` | `export_data_as_code(data, file_name)`, the other way round |
| `set_read_file_callback`, `set_write_file_callback`, `set_read_text_callback`, `set_write_text_callback` | `set_load_file_data_callback`, `set_save_file_data_callback`, `set_load_file_text_callback`, `set_save_file_text_callback` |
| `copy_file_to`, `move_file_to` | `file_copy`, `file_move` |
| `count, error := replace_in_file(...)` | `ok, error := file_text_replace(...)`. It no longer counts. |
| `scan_directory` | `load_directory_files(dir_path)`, or `load_directory_files(base_path, filter, scan_subdirs)` with a [filter](paths.md#filters) |
| `release_paths` | `unload_directory_files` |
| `has_extension(path, ".png", ".jpg")` | `is_file_extension(file_name, ".png;.jpg")` |
| `is_hidden`, `parent_directory` | `is_file_hidden`, `get_prev_directory_path`. `is_file_hidden` returns an error text and no longer `ok`. |
| `path_is_absolute`, `file_name_is_valid` | `is_path_absolute`, `is_file_name_valid` |
| `encode_base64`, `decode_base64` | `encode_data_base64`, `decode_data_base64` |
| `crc32`, `md5`, `sha1`, `sha256` | `compute_crc32`, `compute_md5`, `compute_sha1`, `compute_sha256` |
| `set_trace_level`, `set_trace_callback` | `set_trace_log_level`, `set_trace_log_callback` |
| `Trace_Level`, `Trace_Callback` | `TraceLogLevel`, `TraceLogCallback` |

Jai's `File` module has a `file_move` too. If you import both, give one of the
imports a name.

## New calls

| Calls | What they do |
| --- | --- |
| `set_clip_planes`, `Camera3D.projection`, `get_camera_projection_matrix` | [The near and far plane](cameras.md#near-and-far) and [cameras without perspective](cameras.md#3d-camera) |
| `camera_yaw`, `camera_pitch`, `camera_move_forward` and others, `get_camera_forward` | [Single steps of a 3D camera](cameras.md#move-the-camera-yourself) |
| `draw_line_3d`, `target.depth` | [Lines in a 3D view](3d.md#3d-view) and [the depth of a render texture](textures.md#the-depth-of-a-render-texture). `begin_mode_3d` also works in render textures, clips and blend modes. |
| `upload_mesh`, `update_mesh_buffer`, `load_material_default`, `set_material_texture`, `load_model_from_mesh` | [Meshes and materials](3d.md#meshes) as open values, with colors on the vertices and transparency. Changing a mesh needs Vulkan. |
| `begin_mode_2d`, `end_mode_2d` | Draw through a [2D camera](cameras.md#2d-camera). You no longer move each point yourself. |
| `draw_triangle`, `draw_triangle_fan`, `draw_triangle_strip`, `draw_poly`, `draw_rectangle_rounded`, `draw_circle_sector`, `draw_ring`, `draw_ellipse` | [Filled shapes](shapes.md#filled-shapes) |
| `draw_rectangle_gradient_v`, `draw_rectangle_gradient_h`, `draw_rectangle_gradient`, `draw_triangle_gradient`, `draw_circle_gradient` | [Shapes that change color](shapes.md#color-gradients) |
| `draw_rectangle_lines`, `draw_triangle_lines`, `draw_poly_lines` and others with `_lines` | [Outlines](shapes.md#outlines), one pixel wide or with `thick` |
| `draw_line_strip`, `draw_line_dashed`, `draw_line_bezier`, `draw_spline_linear`, `draw_spline_catmull_rom` and others with `draw_spline_` | [Lines and curves](shapes.md#lines-and-curves) |
| `set_shapes_texture`, `get_shapes_texture`, `get_shapes_texture_rectangle` | [Fill shapes with a texture](drawing-modes.md#fill-shapes-with-a-texture) |
| `draw_cube`, `draw_sphere`, `draw_cylinder`, `draw_capsule`, `draw_plane`, `draw_grid` and others, `draw_cube_wires` and others with `_wires` | [Shapes in 3D](shapes-3d.md) |
| `begin_scissor_mode`, `end_scissor_mode` | [Draw only inside a rectangle](drawing-modes.md#draw-inside-a-rectangle), Vulkan only |
| `begin_blend_mode`, `end_blend_mode`, `set_blend_factors`, `set_blend_factors_separate` | [Mix colors](drawing-modes.md#mix-colors-with-what-is-already-there) with what is already drawn, Vulkan only |
| `load_texture_from_image`, `load_image_from_texture`, `update_texture` | Make a texture [from an image](textures.md#from-an-image), [read it back](textures.md#read-a-texture-back) or [change its pixels](textures.md#change-the-pixels), the last one Vulkan only |
| `set_texture_filter`, `set_texture_wrap`, `gen_texture_mipmaps` | [Smooth](textures.md#filter), [repeated](textures.md#wrap) and [strongly shrunk](textures.md#smaller-levels) textures, in 2D with Vulkan only |
| `draw_texture_npatch` | [Frames and buttons of any size](textures.md#frames-and-buttons-of-any-size) |
| `take_screenshot`, `load_image_from_screen` | [Save or read what the window shows](textures.md#take-a-screenshot), Vulkan only |
| `toggle_fullscreen`, `set_window_size`, `set_window_title`, `set_window_icon` and others | [Change the open window](windows.md) and ask about the monitors |
| `image_color_grayscale` | [Takes the color out of an image](image-editing.md#colors-and-alpha) |
| `file_text_find_index`, `get_directory_file_count` | [Find a text in a file](files.md), [count the files in a directory](paths.md) |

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
