# Pictures for a headset

A headset shows the left half of a picture to the left eye and the right half to the right
eye. Between `begin_vr_stereo_mode()` and `end_vr_stereo_mode()` everything you draw appears
in both halves, each time as this eye sees it. You draw the scene only once.

The library makes the picture. It does not talk to the headset and does not know where the
player looks. That needs the software of the headset.

```jai
#import "Basic";
#import "mrknlib";

LENSES :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform sampler2D texture0;
uniform vec2 leftLensCenter;
uniform vec2 rightLensCenter;
uniform vec2 leftScreenCenter;
uniform vec2 rightScreenCenter;
uniform vec2 scale;
uniform vec2 scaleIn;
uniform vec4 bend;
void main() {
    bool left = fragTexCoord.x < 0.5;
    vec2 lens = left ? leftLensCenter : rightLensCenter;
    vec2 away = (fragTexCoord - lens) * scaleIn;
    float r = dot(away, away);
    vec2 place = lens + scale * away * (bend.x + r * (bend.y + r * (bend.z + r * bend.w)));
    vec2 outside = abs(place - (left ? leftScreenCenter : rightScreenCenter)) - vec2(0.25, 0.5);
    finalColor = max(outside.x, outside.y) > 0.0 ? vec4(0.0, 0.0, 0.0, 1.0) : texture(texture0, place);
}
GLSL

main :: () {
    init_window(1080, 600, "Both eyes");
    defer close_window();
    set_target_fps(60);

    headset := VrDeviceInfo.{
        h_resolution = 2160,
        v_resolution = 1200,
        h_screen_size = 0.133793,
        v_screen_size = 0.0669,
        eye_to_screen_distance = 0.041,
        lens_separation_distance = 0.07,
        interpupillary_distance = 0.07,
        lens_distortion_values = .[1, 0.22, 0.24, 0],
        chroma_ab_correction = .[0.996, -0.004, 1.014, 0]
    };
    config := load_vr_stereo_config(headset);
    both_eyes := load_render_texture(headset.h_resolution, headset.v_resolution);

    lenses := load_shader_from_memory("", LENSES);
    set_shader_value(lenses, get_shader_location(lenses, "leftLensCenter"), config.left_lens_center);
    set_shader_value(lenses, get_shader_location(lenses, "rightLensCenter"), config.right_lens_center);
    set_shader_value(lenses, get_shader_location(lenses, "leftScreenCenter"), config.left_screen_center);
    set_shader_value(lenses, get_shader_location(lenses, "rightScreenCenter"), config.right_screen_center);
    set_shader_value(lenses, get_shader_location(lenses, "scale"), config.scale);
    set_shader_value(lenses, get_shader_location(lenses, "scaleIn"), config.scale_in);
    set_shader_value(lenses, get_shader_location(lenses, "bend"), headset.lens_distortion_values);

    sign := load_render_texture(300, 60);
    begin_texture_mode(sign);
    clear_background(DARKBLUE);
    draw_text("Look around", 20, 10, 40, GOLD);
    end_texture_mode();

    camera := Camera3D.{position = .{5, 2, 5}, target = .{0, 2, 0}, up = .{0, 1, 0}, fovy = 60};
    disable_cursor();

    while !window_should_close() {
        update_camera(*camera, .FIRST_PERSON);

        begin_texture_mode(both_eyes);
        clear_background(RAYWHITE);
        begin_vr_stereo_mode(config);
        begin_mode_3d(camera);
        draw_cube(.{0, 0, 0}, 2, 2, 2, RED);
        draw_cube_wires(.{0, 0, 0}, 2, 2, 2, MAROON);
        draw_grid(40, 1);
        draw_billboard(camera, sign.texture, .{0, 3, 0}, 0.5, WHITE);
        end_mode_3d();
        end_vr_stereo_mode();
        end_texture_mode();

        begin_drawing();
        clear_background(BLACK);
        begin_shader_mode(lenses);
        draw_texture(both_eyes.texture, .{0, 0, 2160, 1200}, .{0, 0, 1080, 600}, .{0, 0}, 0);
        end_shader_mode();
        end_drawing();
        reset_temporary_storage();
    }
}
```

The lenses of a headset bend the picture outward. The shader bends it inward before, so that
the player sees straight lines. On a monitor you see two round pictures.

## The steps

1. Describe the headset with a `VrDeviceInfo`. The maker publishes these numbers. Lengths are
   in meters.
2. `load_vr_stereo_config` calculates how each eye looks at the scene. The numbers for the
   lenses go into your shader. The library itself does not use them.
3. Draw into a render texture with the resolution of the headset, between
   `begin_vr_stereo_mode` and `end_vr_stereo_mode`. Open your 3D view inside.
4. Show the render texture through the lens shader.

`unload_vr_stereo_config` exists because raylib has it. There is nothing to free.

## What changes inside the mode

| Drawing | In the mode |
| --- | --- |
| 3D shapes, meshes, models, copies, billboards, skies | Once for each eye, also with your own shaders |
| `clear_background` | Clears both halves |
| Thin lines | One pixel wide in both halves |
| `draw_circle` and `draw_circle_lines` | A polygon with 36 sides, as in raylib |
| Clips of `begin_scissor_mode` | A rectangle of the whole picture. It does not move with the eyes. |
| `fovy` and `projection` of the camera | Have no effect. The numbers of the headset decide how much each eye sees. |
| `cull` of `draw_mesh_instanced` | Has no effect. Every copy is drawn. |
| 2D shapes, textures and texts | [On a wall one meter in front of the eyes](#2d-in-front-of-the-eyes) |

Things nearer than 0.05 or farther than 4000 stay invisible. To change that, call
[`set_clip_planes`](3d.md) before `load_vr_stereo_config`. A later call does not
change the config.

The mode belongs to the picture in which you began it. A render texture that you open inside
the mode starts without it, so a mirror or a sign gets a normal picture. Call
`begin_vr_stereo_mode` again if it is for both eyes too, and end the mode before
`end_texture_mode`.

If the width is odd, the last column of the picture stays as it was.

`get_world_to_screen` and `get_screen_to_world_ray` do not know the headset. They calculate
for one normal view.

## 2D in front of the eyes

2D drawings outside of a 3D view stand one meter in front of the eyes. There one pixel is one
meter, (0, 0) is straight ahead and Y grows **up**. So a text of size 20 is 20 meters high and
upside down. A camera with a small zoom makes shapes smaller:

```jai
begin_vr_stereo_mode(config);
begin_mode_2d(.{zoom = 0.001});
draw_circle(0, 0, 4, RED);
end_mode_2d();
end_vr_stereo_mode();
```

For texts and menus draw into a render texture first. Then show it in the 3D view with
`draw_billboard`, as the sign in the example.

## Your own shaders

`mvp`, `matView` and `matProjection` belong to the eye. Every shader that works in a normal 3D
view works here too, also one for skies or copies. A shader that you write for the finished
picture gets both halves at once, like the one for the lenses above.

## Your own eyes

You can fill in a `VrStereoConfig` yourself. For each eye, `view_offset` moves from the camera
to the eye, and `projection` decides what it sees, as from `matrix_perspective` or
`matrix_frustum`. The number 0 is the left eye. The offset may also turn the eye. Then 2D
drawings without an own shader return an error, because the library draws them only for eyes
that look straight ahead.

## Errors

| Error | What to do |
| --- | --- |
| The resolution, the screen size or the distance to the screen must be positive | Fill in these five numbers of the `VrDeviceInfo`. |
| The numbers describe no headset | Give the lens and pupil distances and the distortion of a real headset. The picture would have no size or no end. |
| Provide a config | `load_vr_stereo_config` failed before, or a number of your own config is not finite. |
| Call `end_mode_3d` first | Begin and end the mode outside of a 3D view. |
| Frame discarded | The mode was still open at `end_drawing`. The window keeps its last picture. |

## Differences from raylib

| Subject | raylib | mrknlib |
| --- | --- | --- |
| Place of every point in 3D | | The same |
| 2D drawings in the mode | Often appear only once and over both halves, because raylib draws them after the mode has ended. If it draws them in time, filled shapes are invisible. | Appear for both eyes |
| Drawings before the mode | Can appear twice | Appear once |
| `matView` and `matProjection` in a shader for meshes | Belong to the camera, so a sky looks wrong and the same for both eyes | Belong to the eye |
| A render texture that you open inside the mode | Gets two halves too | Starts without the mode |
| The window after a smaller render texture | Uses the size of the render texture | Uses its own size |
| `clear_background` in the mode | Also happens before drawings that came earlier | Happens in its place |

The mode calculates every drawing twice on the processor and draws it twice. Nothing changes
for programs that do not use it.

[The checks for both eyes](../../verification/scenarios/stereo.md)
