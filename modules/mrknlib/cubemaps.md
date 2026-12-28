# Cubemaps, skies and reflections

A cubemap is a texture with six square sides, one for each direction. A shader reads it with
a direction and not with a place in the picture. Use it for a sky, for mirrors and for light
that comes from everywhere. Both renderers can load one. On Direct3D 12 a shader shows it only while you
draw [in 2D](shaders.md#direct3d-12), so the sky, the mirrors and the light below need Vulkan.

## Load a cubemap

```jai
image := load_image("assets/sky.png");
cubemap := load_texture_cubemap(image, .AUTO_DETECT);
unload_image(image);
defer unload_texture(cubemap);
```

One image holds all six sides. The layout says where each side lies:

| Layout | Image |
| --- | --- |
| `.AUTO_DETECT` | One of the four below. The size decides which one. |
| `.LINE_VERTICAL` | 1 by 6 squares, from the top: `+X`, `-X`, `+Y`, `-Y`, `+Z`, `-Z` |
| `.LINE_HORIZONTAL` | 6 by 1 squares, from the left in the same order |
| `.CROSS_THREE_BY_FOUR` | 3 by 4 squares, see below |
| `.CROSS_FOUR_BY_THREE` | 4 by 3 squares, see below |

```text
CROSS_THREE_BY_FOUR        CROSS_FOUR_BY_THREE

     +Y                         +Y
 +Z  +X  -Z                 -X  +Z  +X  -Z
     -Y                         -Y
     -X
```

The empty squares of a cross can have any color if the image has no [smaller levels](#smooth-and-blurred-sides). `cubemap.width` and `cubemap.height` are the
size of one side. The cubemap is a copy. You can change or free the image right after the call.

`TextureCubemap` is another name for `Texture2D`. `is_texture_valid`, `unload_texture` and
`set_texture_filter` take both.

## Draw a sky

```jai
sky := load_model_from_mesh(gen_mesh_cube(1, 1, 1));
shader, error := load_shader("sky.vs", "sky.fs");
shader.locs[ShaderLocationIndex.MAP_CUBEMAP] = get_shader_location(shader, "sky");
sky.materials[0].shader = shader;
set_material_texture(*sky.materials[0], .CUBEMAP, cubemap);
```

```jai
begin_mode_3d(camera);
draw_model(cabin, .{0, 0, 0}, 1);
draw_model(sky, camera.position, .{0, 1, 0}, 0, .{-1, -1, -1});
end_mode_3d();
```

```glsl
#version 330
in vec3 vertexPosition;
uniform mat4 mvp;
uniform mat4 matModel;
out vec3 direction;
void main() {
    direction = mat3(matModel)*vertexPosition;
    gl_Position = (mvp*vec4(vertexPosition, 1.0)).xyww;
}
```

```glsl
#version 330
in vec3 direction;
uniform samplerCube sky;
out vec4 finalColor;
void main() { finalColor = texture(sky, direction); }
```

- **The scale of -1 turns the cube inside out.** Meshes show only their outside, and the camera
  is inside the cube.
- **`.xyww` puts the sky behind everything.** It hides nothing, however small the cube is.
- **`camera.position` keeps the sky far away.** It stays where it is while the camera moves.
- **Draw the sky after the solid things and before the transparent ones.** Then the graphics card
  skips the hidden part of the sky, and you see the sky through glass.

The [sky example](../../examples/sky.jai) is a complete program. It paints its own sky.

From the inside a picture looks mirrored from left to right, as in raylib. For a sky with writing
or a known skyline use `texture(sky, vec3(-direction.x, direction.yz))`. Then you see it as in
the cross: `+X` lies to the right of `+Z`.

### A sky from raylib's example

raylib's `skybox.vs` and `skybox.fs` work without a change. That example turns two settings off that
mrknlib does not have, `rlDisableBackfaceCulling` and `rlDisableDepthMask`. The shader also ignores
the place and the scale of the model. So turn the triangles of the cube around and make it large:

```jai
cube := gen_mesh_cube(1000, 1000, 1000);
for 0..cube.triangle_count - 1 swap(*cube.indices[3 * it], *cube.indices[3 * it + 1]);
update_mesh_buffer(cube, .INDICES, cube.indices, 0);
skybox := load_model_from_mesh(cube);
```

- Things that are more than 500 units away can disappear behind this cube.
- raylib writes the number `MATERIAL_MAP_CUBEMAP` into the uniform `environmentMap`. Here
  `shader.locs[ShaderLocationIndex.MAP_CUBEMAP]` takes the location of that uniform, as above.

## Reflections

A mirror asks the cubemap for the direction in which the view leaves its surface:

```glsl
#version 330
in vec3 position;
in vec3 normal;
uniform samplerCube sky;
uniform vec3 viewer;
out vec4 finalColor;
void main() { finalColor = texture(sky, reflect(position - viewer, normalize(normal))); }
```

`position` and `normal` come from your vertex stage, `(matModel*vec4(vertexPosition, 1.0)).xyz` and
`mat3(matNormal)*vertexNormal`. Set `viewer` to `camera.position` in every frame.

## Give a shader its cubemap

There are two ways. Both work in 2D and 3D, and in both stages of a shader.

- `set_shader_value_texture(shader, location, cubemap)` works for every shader. The cubemap stays set
  until you change it.
- A [material](shaders.md#more-maps) has the maps `.CUBEMAP`, `.IRRADIANCE` and `.PREFILTER`. Write the
  location of each uniform into `shader.locs` first.

A `samplerCube` without a cubemap is black.

## Smooth and blurred sides

A cubemap starts with `.BILINEAR`, and the edges between its sides do not show. For a pixel look call
`set_texture_filter(cubemap, .POINT)`. An image with smaller levels gives a cubemap with smaller levels
and `.TRILINEAR`:

```jai
image_mipmaps(*image);
cubemap := load_texture_cubemap(image, .AUTO_DETECT);
```

`textureLod(sky, direction, 3.0)` reads level 3 then, which looks blurred. `image_mipmaps` shrinks the whole
image, so at the edges of a side some color of the square beside it mixes in, also of an empty square. raylib
shows the same. Without that mix, shrink each side on its own and paint the levels yourself, for example for
`.PREFILTER`. Write them one after the other into `image.data`, each half as wide
and high as the one before, and set `image.mipmaps`. If a level does not consist of equal squares, the
library makes it from the level before.

## Who frees what

- `unload_texture` releases a cubemap. What you have already drawn in the frame still appears.
  `close_window` releases those that are left.
- `unload_material` also releases the cubemaps of the material. `unload_model` and `unload_shader` leave
  them alone.

## Errors

A call that returns an error changes and draws nothing.

| Error | What to do |
| --- | --- |
| `The size of this image fits no cubemap. ...` | Use an image with one of the four shapes. A line of 6 squares is exactly 6 times as long as wide. |
| `LINE_VERTICAL needs an image of 6 equal squares, ...` | The image has another shape. Choose its layout or `.AUTO_DETECT`. The other layouts have errors like this. |
| `A samplerCube needs a cubemap from load_texture_cubemap(). ...` | The shader reads this texture as a cubemap, but it is flat. |
| `This texture is a cubemap. ...` | Calls for flat pictures take no cubemap. That is every `draw_texture`, billboards, the `.DIFFUSE` map, a `sampler2D`, `update_texture`, `gen_texture_mipmaps`, `set_texture_wrap` and `load_image_from_texture`. |
| `Provide a live cubemap. ...` | The cubemap was unloaded. Give the shader or the material another one. |

## Differences from raylib

- The image has to consist of exactly equal squares. raylib also takes one that is a few pixels too large.
- Every cubemap stores 8 bits for each channel, like [other textures](textures.md#from-an-image).
- `cubemap.mipmaps` is the number of levels that a side really has.
- `set_texture_filter` changes a cubemap. In raylib the filter of a cubemap needs `rlCubemapParameters`.
- raylib shows nothing if a call for flat pictures gets a cubemap. Here you get an error.

The [cubemap checks](../../verification/scenarios/cubemaps.md) compare all layouts, a sky in every
direction and the errors with colors worked out by hand.
