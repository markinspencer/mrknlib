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

vec3 unit(vec3 v)
{
    float largest = max(max(abs(v.x), abs(v.y)), abs(v.z));
    return (largest > 0.0)? normalize(v/largest) : vec3(0.0);
}

void main()
{
    fragTexCoord = vertexTexCoord;
    fragNormal = mat3(matNormal)*transpose(inverse(mat3(instanceTransform)))*unit(vertexNormal);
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

vec3 unit(vec3 v)
{
    float largest = max(max(abs(v.x), abs(v.y)), abs(v.z));
    return (largest > 0.0)? normalize(v/largest) : vec3(0.0);
}

void main()
{
    float light = ambient + intensity*max(dot(unit(fragNormal), unit(direction)), 0.0);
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

The [example for light](../../examples/external/lighting/main.jai) draws a curved surface with the same
shader. Run it with `unlit` to see the texture without light.

| Uniform | Meaning | Without a call |
| --- | --- | --- |
| `direction` | Points from the mesh towards the sun, in the world. Any length from about 1e-30 to 1e30 gives the same light. `(0, 0, 0)` leaves only `ambient`. | `(0, 0, 1)` |
| `intensity` | Strength of the sun, 0 to 1 | `0.8` |
| `ambient` | Light that is everywhere, 0 to 1 | `0.2` |

A pixel shows the color of the texture, times the color of the material, times the tint of the copy,
times the light: `ambient + intensity * max(0, dot(N, L))`, at most 1. `N` is the normal and `L` the
direction. The pixels are opaque.

The light multiplies the colors as they are stored, from 0 to 255. A gray of 203 with `ambient = 0.3`
shows 61 on the side away from the sun. `lighting.fs` ends with gamma and looks brighter.

A normal can have any length in the same range. Bring one outside of it to length 1 before `upload_mesh`.
Where it is zero, also between two corners whose normals cancel each other, only `ambient` counts. With
a matrix that makes the mesh flat, the light is not defined. At a hard edge give each side corners
of its own, with its own normals.

Run the [lighting checks](../../verification/scenarios/lighting.md) to verify
sample colors, instances and depth of the shader for one sun. The
[checks for shaders on meshes](../../verification/scenarios/mesh-shaders.md) compare the
shader for lamps with its formula.

## From the old lit calls to a shader

Releases up to `v0.6.0` had calls with a light of their own: `create_lit_mesh`, `release_lit_mesh`,
`draw_lit_mesh`, `draw_lit_mesh_instances` and `draw_lit_mesh_instances_in_view`. Later ones light a mesh
only by shader. With the [shader for one sun](#a-shader-for-one-sun) the picture stays the same. In our
comparison a color differs by at most 2 of 255. With thousands of tiny copies single pixels at their
edges can differ more. All lines under **Now** are from the program above.

| Before | Now |
| --- | --- |
| `create_lit_mesh(vertices, indices)` | Fill a `Mesh`, then `upload_mesh` |
| `release_lit_mesh(mesh)` | `unload_mesh(mesh)` |
| `draw_lit_mesh` | `draw_mesh` |
| `draw_lit_mesh_instances` | `draw_mesh_instanced` |
| `draw_lit_mesh_instances_in_view` | `draw_mesh_instanced` with the copies that you [want to draw](#copies-outside-the-view) |
| `Directional_Light.{direction, intensity, ambient}` | The three values of the shader |
| `texture` | The `.DIFFUSE` map of the material |
| `tint` | The color of this map, or a color in `tints` for each copy |
| `filter` | `set_texture_filter` for the texture. A call without a filter used `.POINT`. |
| `Transform3` | `Matrix`, for example from `matrix_translate`. [`matrix_of`](names.md#meshes) makes one from three axes and an offset. |
| `Mesh_Instance` | A `Matrix` and a `Color` |

### The mesh

`Lit_Mesh_Vertex` had a place, a texture coordinate and a normal. In a `Mesh` each of them has an array
of its own. The order of the corners and the indices stay as they were.

**Before**

```jai
vertices := Lit_Mesh_Vertex.[
    .{.{-1, -1, 0}, .{0, 1}, .{-0.6, 0, 0.8}},
    .{.{ 1, -1, 0}, .{1, 1}, .{ 0.6, 0, 0.8}},
    .{.{ 1,  1, 0}, .{1, 0}, .{ 0.6, 0, 0.8}},
    .{.{-1,  1, 0}, .{0, 0}, .{-0.6, 0, 0.8}},
];
mesh, error := create_lit_mesh(vertices, u32.[0, 1, 2,  0, 2, 3]);
defer release_lit_mesh(mesh);
```

**Now**

```jai
mesh := Mesh.{
    vertex_count = 4, triangle_count = 2,
    vertices  = float32.[-1, -1, 0,     1, -1, 0,     1, 1, 0,     -1, 1, 0],
    texcoords = float32.[0, 1,          1, 1,         1, 0,        0, 0],
    normals   = float32.[-0.6, 0, 0.8,  0.6, 0, 0.8,  0.6, 0, 0.8, -0.6, 0, 0.8],
    indices   = u32.[0, 1, 2,  0, 2, 3]
};
ok, error = upload_mesh(*mesh, dynamic = false);
defer unload_mesh(mesh);
```

### Light, texture and one draw

The old calls took the light, the filter and the tint with every draw. Now the shader keeps the light,
the texture its filter and the material its color. Set a value again before a draw that needs another one.
The texture needs three settings to look as before:

- **Wrap**: outside of 0 to 1 the old calls showed the outer pixels of the texture. Set `.CLAMP`, or it repeats.
- **Filter**: a call without a filter used `.POINT`, even if the texture was set to another one. Set `.POINT`.
- **Smaller levels**: with `.POINT` and `.BILINEAR` the old calls read only the full-size picture. A shader also
  reads the [smaller levels](textures.md#smaller-levels) if the texture has them. Use a texture without them.
  If you also draw with `.TRILINEAR`, load the picture twice, and call `gen_texture_mipmaps` only for the texture
  of these draws.

**Before**

```jai
sun := Directional_Light.{direction = .{-1, 1, 2}};
draw_lit_mesh(mesh, texture, filter = .BILINEAR, lighting = sun, transform = .{offset = .{0, 0.6, 0}});
```

**Now**

```jai
set_texture_wrap(texture, .CLAMP);
set_texture_filter(texture, .BILINEAR);

shader:, error = load_shader("assets/shaders/sun.vs", "assets/shaders/sun.fs");
set_shader_value(shader, get_shader_location(shader, "direction"), Vector3.{-1, 1, 2});

material := load_material_default();
material.shader = shader;
set_material_texture(*material, .DIFFUSE, texture);
```

```jai
draw_mesh(mesh, material, matrix_translate(0, 0.6, 0));
```

`unload_material` also releases the shader and the texture. Without a texture leave out the lines with
`set_texture_wrap`, `set_texture_filter` and `set_material_texture`.

### Mirrored and stretched meshes

`matrix_scale(-1, 1, 1)` mirrors a mesh. Its corners then run the other way around, so you see the triangles
[from behind](3d.md#directions), and they are not drawn. The old calls did the same. To see a mirrored mesh, draw one
whose indices are turned around: `0, 2, 1,  0, 3, 2` in place of `0, 1, 2,  0, 2, 3`.

A matrix may stretch a mesh more in one direction than in another, also when it mirrors. The shader turns the
normals the right way, so nothing changes in your arrays. For the copies of `draw_mesh_instanced` this holds
for scales from about 1e-12 to 1e12.

### Many copies

**Before**

```jai
copies: [9] Mesh_Instance;
for * copies {
    it.transform = .{x_axis = .{0.4, 0, 0}, y_axis = .{0, 0.4, 0}, z_axis = .{0, 0, 0.4},
                     offset = .{xx (it_index - 4), -1.2, -0.5}};
    if it_index % 2 it.tint = SKYBLUE;
}
draw_lit_mesh_instances_in_view(mesh, texture, copies, filter = .BILINEAR, lighting = sun);
```

**Now**, with the lists `places` and `tints` and the loop of the program above:

```jai
array_add(*places, matrix_translate(place.x, place.y, place.z) * matrix_scale(0.4, 0.4, 0.4));
array_add(*tints, ifx it % 2 then SKYBLUE else WHITE);
```

```jai
draw_mesh_instanced(mesh, material, places, tints);
```

### Copies outside the view

`cull = true` leaves out nothing when the material has a shader, because the shader could move a copy
into the view. The picture is right without it. In a large world leave out copies yourself. This line
skips the ones that are more than 1 behind the camera:

```jai
if dot(place - camera.position, forward) < -1 continue;
```

Use the size of your mesh in place of 1.

### What else is different

- **Speed**: a single `draw_mesh` with a shader takes the processor two to three times as long as a
  `draw_lit_mesh`, about half a microsecond more on our test PC. One `draw_mesh_instanced` with many
  copies is about as fast as before, and with thousands of copies faster. Use it for equal meshes.
- **Checks**: the old calls refused a normal without a length, a light outside of 0 to 1, a tint that is
  not opaque and a flat transform. The shader takes what you give it.
- **Extreme numbers**: the old calls also lit meshes right whose normals, sun direction or scale lie outside of
  the ranges on this page.
- **Files**: your program needs `sun.vs`, `sun.fs` and the [files of the shader compiler](shaders.md).
  `tools/build-project.ps1` puts them beside the program.
- `sun.fs` always writes opaque pixels. For glass, change its last line so that it writes an alpha.
