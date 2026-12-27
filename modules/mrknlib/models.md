# Models, boxes and billboards

A model is a list of meshes with their materials. Load it from a file, draw it where you
want, and unload it at the end. Open the window first, and draw between
`begin_mode_3d` and `end_mode_3d`.

```jai
#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(800, 450, "Cabin");
    if !ok { print("%\n", error); return; }
    defer close_window();

    cabin:, error = load_model("assets/models/cabin.obj");
    defer unload_model(cabin);
    if error { print("%\n", error); return; }

    camera := Camera3D.{position = .{4, 3, 6}, target = .{0, 0, 0}};
    while !window_should_close() {
        begin_drawing();
        clear_background(DARKBLUE);
        begin_mode_3d(camera);
        draw_model(cabin, .{0, 0, 0}, 1, GOLD);
        draw_bounding_box(get_model_bounding_box(cabin), LIME);
        end_mode_3d();
        end_drawing();
    }
}
```

The [models example](../../examples/models.jai) shows a model that you can turn, its box
and a sign that faces you. Drop a file on its window to see another model.

## Files

| Ending | Guide |
| --- | --- |
| `.obj` | [OBJ models with materials](obj.md) |
| `.gltf`, `.glb` | [glTF models and animations](gltf.md) |
| `.iqm` | [IQM models and animations](iqm.md) |
| `.vox`, `.m3d` | Not yet. You get an error. |

The case of the letters does not matter, so `CABIN.OBJ` works too.
`load_model_animations(file_name)` reads the animations of `.gltf`, `.glb` and `.iqm`
files. For `.m3d` it gives an error until that is supported. The
[animation guide](animation.md) shows how to play them.

To make a model from your own mesh, call `load_model_from_mesh(mesh)`. It has one white
material.

## Draw a model

```jai
draw_model(cabin, .{0, 0, 0}, 1);
draw_model(cabin, .{4, 0, 0}, 0.5, SKYBLUE);
draw_model(cabin, .{8, 0, 0}, .{0, 1, 0}, 90, .{1, 2, 1}, WHITE);
```

- The short form takes the position, one scale and the tint.
- The long form also takes an axis, an angle in degrees and one scale for each direction.
  It scales first, then turns, then moves.
- A positive angle turns counterclockwise if the axis points at you. `.{0, 1, 0}` turns
  the model on the floor.
- The tint is multiplied with the color of each material. `WHITE` changes nothing and is
  the default.
- `model.transform` comes before all of this. Use it once if a file has another
  direction or size. This puts a model from a program where Z points up on its feet:

```jai
model.transform = matrix_rotate_x(-90 * DEG2RAD);
```

`draw_model` shows the `DIFFUSE` color and texture of each material. For light and the other
maps write a shader into the materials. This needs Vulkan. The [lighting guide](lighting.md)
shows a whole program:

```jai
for * cabin.materials it.shader = light;
```

The shader stays loaded when you unload the model.

## Materials of a model

`model.mesh_material[i]` is the number of the material of mesh `i`. Change a material and
every mesh that uses it changes. To give one mesh another material, call
`set_model_mesh_material(*model, mesh, material)`.

Put this after `defer unload_model(cabin);` in the program above, and the front of the
cabin gets a checked pattern:

```jai
squares := gen_image_checked(64, 64, 8, 8, BROWN, WHITE);
walls:, error = load_texture_from_image(squares);
defer unload_texture(walls);
unload_image(squares);
set_material_texture(*cabin.materials[0], .DIFFUSE, walls);
cabin.materials[0].maps[MaterialMapIndex.DIFFUSE].color = BEIGE;
```

`load_texture("walls.png")` loads a picture of your own instead.

## The box around a model

`get_model_bounding_box(model)` gives a box that contains the whole model after
`model.transform`. After a turn in `model.transform` it can be larger than needed. The
position, angle and scale of `draw_model` are not in it. `draw_bounding_box(box, color)`
draws its 12 edges.

If the model or one of its meshes is unloaded, the box has the size 0 and lies at the
origin.

The call reads every corner of the model each time. Keep the box if the model stays the
same.

## Billboards

A billboard is a picture that always faces the viewer, for example a tree, a cloud or a
name above a player.

```jai
draw_billboard(camera, tree, .{2, 1, 0}, 2);
draw_billboard(camera, sheet, .{32, 0, 32, 32}, .{4, 1, 0}, .{1.5, 1.5}, GREEN);
draw_billboard(camera, sheet, .{32, 0, 32, 32}, .{6, 0, 0}, .{0, 1, 0}, .{1, 2}, .{0.5, 0}, 15, WHITE);
```

- `tree` and `sheet` are textures that you loaded. Pass the camera of the open view.
- The first form takes the height. The width follows from the picture. `position` is the
  middle.
- The second form shows the part `source` of the picture, in pixels, at your own width
  and height.
- The third form also takes the direction that is up, an origin and an angle in degrees.
  `position` is where the origin is. `.{0, 0}` is the lower left corner of the billboard
  and `size * 0.5` its middle. A positive angle turns counterclockwise.
- A negative width or height in `source` or `size` mirrors the picture.

Billboards stay upright. From above they look shorter, and exactly from above you only
see their edge. To make one lie flat towards you there, pass `camera.up` as `up` in the
third form. A longer `up` makes the billboard higher.

### Transparent pictures

Draw solid things first and then the billboards from far to near. A billboard also hides
what is behind its transparent parts if you draw that later.

Leave some empty pixels between the pictures of a sheet if its filter is not `.POINT`.
Otherwise the edge shows a little of the picture beside it.

Direct3D 12 shows only opaque pictures and tints here and returns an error for others.

## Who frees what

| You have | Release it with |
| --- | --- |
| A model from `load_model` or `load_model_from_mesh` | `unload_model(model)`. It frees the meshes, materials and lists. |
| Textures and shaders of its materials | `unload_texture` and `unload_shader`. They stay when you unload the model, because several models can share them. |
| Animations | `unload_model_animations(animations)`, with the whole list |
| A model that you put together yourself | Release what you made. `unload_model` refuses it. |
| Everything that is left | `close_window` |

This frees a model with its textures:

```jai
for material: model.materials for material.maps {
    if it.texture.id unload_texture(it.texture);
}
unload_model(model);
```

A second release returns `false` and does nothing. You can unload a model right after you
drew it. The frame still shows it. The [table for meshes](3d.md#who-frees-what) says more.

## Errors

Every call returns an error text that says what to do. `load_model` and
`load_model_animations` also print it.

- After an error of `load_model` or `load_model_from_mesh` you still get a model, also
  before `init_window`. It has a number in `id`, no meshes and one white material, so
  drawing it shows nothing. You can unload it. `close_window` does it too.
- `draw_model` draws the whole model or nothing. If a mesh, or the material, shader or
  texture of a mesh, is unloaded or a number in `mesh_material` is wrong, no part of the model shows.
- `is_model_valid(model)` tells you before drawing whether the model has meshes, all of
  them are uploaded and each has a material that is not unloaded. The shader of the material
  must not be unloaded either. It does not look at the textures. On Direct3D 12 a model with
  a shader is not valid.
- Outside of a 3D view the drawing calls return an error.
- A scale of 0 draws nothing. That is no error.
- A position, angle or scale that is not a finite number is an error.
- On Direct3D 12 a model with a shader, a transparent color, colors on the corners or a
  repeated texture gives an error.

`draw_model_wires`, `load_materials`, `export_mesh`, `export_mesh_as_code`,
`load_texture_cubemap` and the four calls for stereo views, such as `begin_vr_stereo_mode`,
exist, but return an error that says that they are not ready yet.

## Differences from raylib

| Call | raylib | mrknlib |
| --- | --- | --- |
| `load_model` | Writes a line into the log if something is wrong | Also returns the error |
| `load_model` | Reads `.vox` and `.m3d` | Not yet |
| `load_model_animations` | Reads `.m3d` | Not yet |
| `load_model_from_mesh` | Makes a model with one mesh, even from an empty mesh | An empty or unloaded mesh gives an error and a model without meshes |
| `load_model`, `load_model_from_mesh` | The white material has a white texture of 1 by 1 pixel and a shader, both with a number | `texture.id` and `shader.id` are 0. The material looks the same. |
| `update_model_animation` | | [A table of its own](animation.md#differences-from-raylib) |
| `get_model_bounding_box` | Moves only two corners with `model.transform`. After a turn the box no longer fits around the model. | Moves all eight corners, so the box always contains the whole model |
| `get_model_bounding_box` | Reads memory that is already free after `UnloadModel` or `UnloadMesh` | A box of size 0 |
| `is_model_valid` | Does not look at the material numbers | `false` if a number in `mesh_material` is wrong, or a mesh or the material of a mesh is unloaded |
| `draw_model` | Reads memory that is already free after `UnloadMaterial` | An error, and nothing is drawn |
| `draw_model` | Reads past the list with a wrong material number | An error, and nothing is drawn |
| `draw_model` | Draws the other meshes if one cannot be drawn | An error, and nothing is drawn |
| `draw_model` | The tint is cut off to a whole number | It is rounded, so a color can differ by 1 |
| `draw_model` | With the axis `.{0, 0, 0}` the model shrinks | The model does not turn |
| `draw_model`, `draw_billboard`, `draw_bounding_box` | Draw outside of a 3D view too, with the 2D view | An error |
| `draw_model`, `draw_billboard`, `draw_bounding_box` | Numbers that are not finite give a broken picture | An error, and nothing is drawn |
| `draw_bounding_box` | With `min` and `max` swapped the box moves away | The box is where the two corners are |
| `draw_billboard` | An empty or unloaded texture shows a plain rectangle | An error |
| `draw_billboard` | Shows a render texture upside down | Shows it upright |
| `draw_billboard` | A negative `size` also moves `source` by that many pixels, so you often see another part | It mirrors the part you asked for |

The [model checks](../../verification/scenarios/models-3d.md) show all this in a real
window.
