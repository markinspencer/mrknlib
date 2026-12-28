# Light

Light comes from a [shader](shaders.md), as in raylib. It works out for each pixel how much
light arrives there. You write it into the material of a mesh or a model.

raylib's own shader for up to four lamps is in
[`assets/shaders`](../../assets/shaders/README.md). [`rlights.jai`](../../examples/rlights.jai)
sets its values. Copy `rlights.jai` beside your `main.jai`, and `lighting.vs` and `lighting.fs` into
`assets/shaders` there.

```jai
#import "Basic";
#import "Math";
#import "mrknlib";
#load "rlights.jai";

main :: () {
    ok, error := init_window(800, 450, "Light");
    if !ok { print("%\n", error); return; }
    defer close_window();
    set_target_fps(60);

    shader:, error = load_shader("assets/shaders/lighting.vs", "assets/shaders/lighting.fs");
    if error return;
    view := get_shader_location(shader, "viewPos");
    set_shader_value(shader, get_shader_location(shader, "ambient"), Vector4.{0.5, 0.5, 0.5, 1});
    lamp := create_light(.POINT, .{0, 1.5, 1.5}, .{0, 0, 0}, WHITE, shader);

    ball := gen_mesh_sphere(1, 32, 32);
    defer unload_mesh(ball);
    material := load_material_default();
    defer unload_material(material);
    material.shader = shader;
    material.maps[MaterialMapIndex.DIFFUSE].color = ORANGE;
    camera := Camera3D.{position = .{0, 2, 5}};

    while !window_should_close() {
        reset_temporary_storage();
        lamp.position.x = 2 * sin(cast(float32) get_time());
        update_light_values(shader, lamp);
        set_shader_value(shader, view, camera.position);

        begin_drawing();
        clear_background(DARKBLUE);
        begin_mode_3d(camera);
        draw_mesh(ball, material, matrix_identity());
        draw_sphere(lamp.position, 0.1, lamp.color);
        end_mode_3d();
        end_drawing();
    }
}
```

The [lights example](../../examples/lights.jai) has four lamps, a dancing figure and keys that
switch the lamps.

## What gets light

- **A mesh**: write the shader into `material.shader`. `unload_material` then releases it too.
- **A model**: write it into every material, `for * model.materials it.shader = shader;`.
  Unload it yourself after `unload_model`.
- **Cubes, balls and other [3D shapes](shapes-3d.md)**: draw them between
  `begin_shader_mode(shader)` and `end_shader_mode()`.
- **An [animated model](animation.md)**: nothing more to do. Its normals turn with the bones.

The shader needs the `normals` of the mesh. Every [generated mesh](generated-meshes.md) has them,
and so do most files. Without them each point counts as if it faced along Z, `(0, 0, 1)`.

## The values of the shader

| Uniform | Meaning |
| --- | --- |
| `viewPos` | Place of the camera, for the shine. Set it again when the camera moves. |
| `ambient` | Light that is everywhere. The shader divides it by 10, so `0.5` is a weak one. |
| `lights[0]` to `lights[3]` | `enabled`, `type`, `position`, `target` and `color` of a lamp |

`create_light(type, position, target, color, shader)` turns on the next free lamp and
`update_light_values(shader, light)` sends your changes. `.POINT` shines from `position` to all
sides. `.DIRECTIONAL` is like the sun: only the direction from `position` to `target` counts.
Before you create lamps for another shader, write `lights_count = 0;`.

- Light does not get weaker with the distance, and nothing casts a shadow.
- The light of all lamps is added. A color that gets too bright turns white.
- At the end the shader makes every color brighter (gamma 2.2), as in raylib. So `ORANGE` looks golden.
- For more lamps, change `MAX_LIGHTS` in `lighting.fs` and in `rlights.jai`.
- A value changes only what you draw afterwards, so two meshes can have different light.

raylib's shaders for fog, normal maps and physically based colors work the same way. Take them from
the folder [`glsl330`](https://github.com/raysan5/raylib/tree/6.2/examples/shaders/resources/shaders/glsl330).
The [shader guide](shaders.md#meshes-and-models) lists what a shader gets from a mesh and its material.

## A shader for one sun

For light from one direction a small shader is enough. Copy these two texts from
[`assets/shaders`](../../assets/shaders/README.md) into `assets/shaders` beside your `main.jai`.

`sun.vs` places the mesh and turns its normals:

```glsl
#version 330

in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec3 vertexNormal;
in mat4 instanceTransform;
in vec4 instanceTint;

uniform mat4 mvp;
uniform mat4 matNormal;

out vec2 fragTexCoord;
out vec3 fragNormal;
flat out vec4 fragTint;

void main()
{
    fragTexCoord = vertexTexCoord;
    fragNormal = mat3(matNormal)*transpose(inverse(mat3(instanceTransform)))*normalize(vertexNormal);
    fragTint = instanceTint;
    gl_Position = mvp*instanceTransform*vec4(vertexPosition, 1.0);
}
```

`sun.fs` works out the light for each pixel:

```glsl
#version 330

in vec2 fragTexCoord;
in vec3 fragNormal;
flat in vec4 fragTint;

uniform sampler2D texture0;
uniform vec4 colDiffuse;
uniform vec3 direction = vec3(0.0, 0.0, 1.0);
uniform float intensity = 0.8;
uniform float ambient = 0.2;

out vec4 finalColor;

void main()
{
    float light = ambient + intensity*max(dot(normalize(fragNormal), normalize(direction)), 0.0);
    vec3 color = texture(texture0, fragTexCoord).rgb*colDiffuse.rgb*fragTint.rgb;
    finalColor = vec4(color*min(light, 1.0), 1.0);
}
```

This program draws one large tile with a texture and nine small ones behind it:

```jai
#import "Basic";
#import "Math";
#import "mrknlib";

main :: () {
    ok, error := init_window(640, 360, "One sun");
    if !ok { print("%\n", error); return; }
    defer close_window();
    set_target_fps(60);

    mesh := Mesh.{
        vertex_count = 4, triangle_count = 2,
        vertices  = float32.[-1, -1, 0,     1, -1, 0,     1, 1, 0,     -1, 1, 0],
        texcoords = float32.[0, 1,          1, 1,         1, 0,        0, 0],
        normals   = float32.[-0.6, 0, 0.8,  0.6, 0, 0.8,  0.6, 0, 0.8, -0.6, 0, 0.8],
        indices   = u32.[0, 1, 2,  0, 2, 3]
    };
    ok, error = upload_mesh(*mesh, dynamic = false);
    if !ok { print("%\n", error); return; }
    defer unload_mesh(mesh);

    checked := gen_image_checked(64, 64, 16, 16, GOLD, ORANGE);
    defer unload_image(checked);
    texture := load_texture_from_image(checked);
    set_texture_wrap(texture, .CLAMP);
    set_texture_filter(texture, .BILINEAR);

    shader:, error = load_shader("assets/shaders/sun.vs", "assets/shaders/sun.fs");
    if error { print("%\n", error); return; }
    set_shader_value(shader, get_shader_location(shader, "direction"), Vector3.{-1, 1, 2});

    material := load_material_default();
    defer unload_material(material);
    material.shader = shader;
    set_material_texture(*material, .DIFFUSE, texture);
    material.maps[MaterialMapIndex.DIFFUSE].color = WHITE;

    camera := Camera3D.{position = .{0, 0, 5}};
    while !window_should_close() {
        reset_temporary_storage();
        begin_drawing();
        clear_background(DARKBLUE);
        begin_mode_3d(camera);

        draw_mesh(mesh, material, matrix_translate(0, 0.6, 0));

        places: [..] Matrix;
        tints: [..] Color;
        places.allocator = temp;
        tints.allocator = temp;
        forward := normalize(camera.target - camera.position);
        for 0..8 {
            place := Vector3.{xx (it - 4), -1.2, -0.5};
            if dot(place - camera.position, forward) < -1 continue;
            array_add(*places, matrix_translate(place.x, place.y, place.z) * matrix_scale(0.4, 0.4, 0.4));
            array_add(*tints, ifx it % 2 then SKYBLUE else WHITE);
        }
        draw_mesh_instanced(mesh, material, places, tints);

        end_mode_3d();
        end_drawing();
    }
}
```

| Uniform | Meaning | Without a call |
| --- | --- | --- |
| `direction` | Points from the mesh towards the sun, in the world. Its length does not matter. | `(0, 0, 1)` |
| `intensity` | Strength of the sun, 0 to 1 | `0.8` |
| `ambient` | Light that is everywhere, 0 to 1 | `0.2` |

A pixel shows the color of the texture, times the color of the material, times the tint of the copy,
times the light: `ambient + intensity * max(0, dot(N, L))`, at most 1. `N` is the normal and `L` the
direction. The pixels are opaque.

The light multiplies the colors as they are stored, from 0 to 255. A gray of 203 with `ambient = 0.3`
shows 61 on the side away from the sun. `lighting.fs` ends with gamma and looks brighter.

Every normal needs a length. For `(0, 0, 0)`, and for a matrix that makes the mesh flat, the light of
the pixels is not defined. At a hard edge give each side corners of its own, with its own normals.

## One light on both renderers

These calls draw meshes with one directional light, on Vulkan and on Direct3D 12. They are
older than shaders in materials and have a mesh type of their own. Build a
[standalone example](../../examples/external/lighting/main.jai) with the
[relocatable project command](../../README.md#build-a-relocatable-jai-project).
Run it again with `unlit` to display the same surface with its original
texture colors.

### Upload and draw

Supply a position, UV and object-space normal for each vertex. Use the
same indices as an unlit mesh when each vertex already has the right
normal for every face that shares it. Duplicate a vertex at a hard crease
if the adjacent faces have different normals there. At a smooth join,
share the vertex and normal. All faces with one texture can use one indexed
mesh and one draw. A mesh from [`load_model`](models.md) keeps its `vertices`,
`texcoords` and `normals`, so you can fill in these values from a file.

Both excerpts fit in one function that returns a diagnostic string. Open
a window before uploading the mesh.

```jai
vertices := mrknlib.Lit_Mesh_Vertex.[
    .{.{-1, -1, 0}, .{0, 1}, .{0, 0, 1}},
    .{.{ 1, -1, 0}, .{1, 1}, .{0, 0, 1}},
    .{.{-1,  1, 0}, .{0, 0}, .{0, 0, 1}},
];
mesh, upload_error := mrknlib.create_lit_mesh(vertices, u32.[0, 1, 2]);
if upload_error return upload_error;
defer mrknlib.release_lit_mesh(mesh);
```

Between `begin_mode_3d()` and `end_mode_3d()`, draw the mesh by itself or with a live
texture.

```jai
sun := mrknlib.Directional_Light.{direction = .{-1, 1, 2}};
pose := mrknlib.Transform3.{offset = .{0, 0, -4}};
ok, draw_error := mrknlib.draw_lit_mesh(mesh, lighting = sun, transform = pose);
if !ok return draw_error;
```

Pass `texture = image` for textured drawing and `tint = color` for
an opaque tint. The solid form uses a white texel. The default tint is
opaque white, and the default transform is the identity.

Use `draw_lit_mesh_instances(mesh, instances = copies, lighting = sun)`
and its textured overload for a group with one light and one material.
Each `Mesh_Instance` supplies its own tint and transform. Use
`draw_lit_mesh_instances_in_view` to discard copies outside the camera
frustum. Both accept the same arguments. The renderer draws up to 1,024
instances per native draw, with a second draw for 1,025 copies.

The textured overloads take the filter as an argument: `.POINT`, `.BILINEAR` or
`.TRILINEAR`. Without it they use `.POINT`. They do not follow `set_texture_filter` or
`set_texture_wrap`. Places outside of the texture always show its outer pixels.
`.TRILINEAR` needs a texture with [smaller levels](textures.md#smaller-levels). For
example, pass the following inside a 3D view.

```jai
filtered, filter_error := mrknlib.draw_lit_mesh(mesh, image, filter = .TRILINEAR,
                                                lighting = sun, transform = pose);
if !filtered return filter_error;
```

For positional calls, the scalar form takes the filter after the
texture and before the light. The instance forms take it after
`instances` and before the light.

### Light and transforms

`Directional_Light.direction` is the world-space vector pointing from the
surface toward the light. Its length does not change the result.
`intensity` and `ambient` range from zero to one, inclusive. The defaults
are direction `(0, 0, 1)`, intensity `0.8` and ambient `0.2`.

At upload the library converts each finite, nonzero normal to unit length.
It applies the inverse transpose of the transform's linear part in world
space. Translation and camera motion do not rotate the light or normals.
The shader perspective-interpolates the transformed normal, normalizes it
per fragment and uses the ambient contribution where interpolated normals
cancel. Geometric winding still controls back-face culling. A reflection
reverses winding. Reverse the input index order when authoring a mirrored
copy that should preserve the original visible faces.

The shading factor is `clamp(ambient + intensity * max(0, dot(N, L)), 0, 1)`.
RGB output is the texture's RGB times the tint RGB times this factor. Both
colors use the same encoded 8-bit channel values as other [meshes](3d.md#meshes).
The shader uses normalized channel values directly and writes opaque pixels.
The alpha of the texture does not count.

For example, a linear gray of 0.6 is 203 in sRGB. Draw a white texture with
that tint and `ambient = 0.3`. A face turned away from the light shows
`203 * 0.3`, which rounds to 61. Scaling the linear value before encoding
would give about 118. Choose `ambient` for the encoded result you want.

The depth works as for [everything in a 3D view](3d.md#what-covers-what). Texture
coordinates count from the top left corner, (0, 0), to the bottom right one, (1, 1).

### Limits and errors

- Supply at most 16,777,216 vertices and at most 1 GiB of vertex and index
  data per upload, subject to available memory. Each lit vertex uses 32
  bytes. A frame can record up to 1 GiB of lit instance data, currently
  132 bytes per copy. The copies of other meshes have a limit of their own.
- A bad normal, position, UV or index returns a zero handle before allocating
  mesh storage. On a draw, invalid light data, stale handles, translucent
  tint and invalid transforms reject the entire call, including instances
  outside the view. A singular or poorly conditioned linear transform is an
  error. The limit compares the determinant magnitude with
  `1e-8 * max_abs_axis_component * max_abs_cofactor_component`.
- A release with `release_lit_mesh(mesh)` invalidates all copies of the
  handle immediately, including for further draws in the current frame.
  Previously queued draws keep their data until cancellation or completion.
- The renderer loads shaders on the first presentation that uses them.
  A nearest lit draw loads `lit_mesh.vert` and `lit_mesh.frag` and checks both
  against `lighting.sha256`. A `.BILINEAR` or `.TRILINEAR` lit draw checks
  `lit_mesh.vert` against `lighting.sha256` and `lit_mesh.filtered.frag`
  against `filtering.sha256`. It does not load `lit_mesh.frag`.
- Keep all the [package files](../../shaders/README.md#package-files) together.
  Vulkan reads `.spv` modules from `shaders`. Direct3D 12 reads `.dxil`
  modules from `dxil`. If a file that the draw needs is missing or altered,
  `end_frame(owner)` names it and draws nothing. The mesh stays valid, and
  nearest unlit meshes still draw. Restore the file to draw lit meshes again.

Run the [lighting checks](../../verification/scenarios/lighting.md) to verify
sample colors, instances, depth and resource ownership of these calls. The
[checks for shaders on meshes](../../verification/scenarios/mesh-shaders.md) compare the
shader for lamps with its formula.
