# Own shaders

A shader is a small program that runs on the graphics card and decides the color of
each pixel. It works on [2D shapes, textures and 3D shapes](#a-first-shader) and on
[meshes and models](#meshes-and-models). You write it in GLSL, like in raylib. Most files for raylib with `#version 330`
work without a change. The [limits](#limits) name what does not. Of raylib's examples take the
files in `glsl330`. Those in `glsl100` and `glsl120` are for older devices and do not compile
here. Shaders draw the same on both [renderers](renderers.md). [Direct3D 12](#direct3d-12) refuses a few
things that Vulkan accepts.

## A first shader

This program lets a chessboard wave.

```jai
#import "Basic";
#import "mrknlib";

WAVE :: #string GLSL
#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
out vec4 finalColor;
uniform sampler2D texture0;
uniform float seconds;
void main() {
    vec2 place = fragTexCoord + vec2(0.0, 0.03*sin(12.0*fragTexCoord.x + 4.0*seconds));
    finalColor = texture(texture0, place)*fragColor;
}
GLSL

main :: () {
    init_window(480, 320, "A first shader");
    defer close_window();
    set_target_fps(60);

    image := gen_image_checked(240, 240, 30, 30, DARKBLUE, SKYBLUE);
    board := load_texture_from_image(image);
    unload_image(image);
    wave := load_shader_from_memory("", WAVE);
    seconds := get_shader_location(wave, "seconds");

    while !window_should_close() {
        set_shader_value(wave, seconds, cast(float32) get_time());

        begin_drawing();
        clear_background(RAYWHITE);
        begin_shader_mode(wave);
        draw_texture(board, 120, 40, WHITE);
        end_shader_mode();
        draw_text("Drawn without the shader", 10, 10, 20, DARKGRAY);
        end_drawing();
        reset_temporary_storage();
    }
}
```

The empty text stands for raylib's own vertex stage. If the shader is in a file, load
it with `load_shader("", "wave.fs")`. A relative path starts at the working directory.
[`package_asset_path`](renderers.md#locate-packaged-assets) finds a file in the `assets` folder of your program.

## Calls

| Call | What it does |
| --- | --- |
| `load_shader(vs_file_name, fs_file_name) -> Shader, string` | Loads a shader from two files. An empty name takes raylib's own stage. |
| `load_shader_from_memory(vs_code, fs_code) -> Shader, string` | The same with texts |
| `is_shader_valid(shader) -> bool` | Is it loaded and not yet unloaded? |
| `begin_shader_mode(shader)` | Draws with this shader from now on. |
| `end_shader_mode()` | Draws without it again. |
| `get_shader_location(shader, uniform_name) -> s32, string` | Number of a uniform. It is -1 if the picture does not depend on it. |
| `get_shader_location_attrib(shader, attrib_name) -> s32, string` | Number of an input of the vertex stage |
| `set_shader_value(shader, loc_index, value)` | Sets a uniform, or several elements of a list. |
| `set_shader_value_matrix(shader, loc_index, mat)` | Sets a `mat4`. |
| `set_shader_value_texture(shader, loc_index, texture)` | Sets a second texture. |
| `unload_shader(shader)` | Releases the shader. |

Calls without a result above return `ok, error`.

`load_shader` compiles the text while your program runs. The first shader takes about 30
milliseconds, each further one about 2, or 7 on Direct3D 12. Load them before your loop.

## Names in a shader

The library fills these names if the shader uses them.

| Stage | Name | Content |
| --- | --- | --- |
| Vertex | `in vec3 vertexPosition` | Corner in the coordinates of your draw call |
| Vertex | `in vec2 vertexTexCoord` | Place in the texture, from 0 to 1 |
| Vertex | `in vec4 vertexColor` | Color of the draw call, from 0 to 1 |
| Vertex | `in vec3 vertexNormal` | Direction of the surface, `(0, 0, 1)` in 2D |
| Both | `uniform mat4 mvp` | From your coordinates to the screen, with the camera |
| Both | `uniform mat4 matView`, `matProjection` | The camera and its lens, the parts of `mvp` |
| Both | `uniform sampler2D texture0` | Texture of the draw call, white for shapes |
| Fragment | `in vec2 fragTexCoord`, `in vec4 fragColor` | From raylib's vertex stage |

[Meshes](#meshes-and-models) fill more names. For everything else `matModel` and `matNormal` are the
identity and `colDiffuse` is white.

With your own vertex stage, the fragment stage reads what your `out` variables are called.
Their order does not matter. The first `out` of the fragment stage is the color. A second one
that you write needs its own number, such as `layout(location = 1) out vec4 glow`. Nobody reads it yet.
`shader.locs` has the numbers of the known names, for example
`shader.locs[ShaderLocationIndex.MATRIX_VIEW]`.

`gl_FragCoord` starts at the lower left, as in raylib. It counts in the size of
`get_screen_width()` and `get_screen_height()`, or in pixels of the render texture you draw into.

## Meshes and models

A mesh takes the shader of its material. `begin_shader_mode` does not change it, as in raylib.

```jai
material := load_material_default();
material.shader = load_shader("glow.vs", "glow.fs");
material.maps[MaterialMapIndex.DIFFUSE].color = ORANGE;

begin_mode_3d(camera);
draw_mesh(ball, material, matrix_translate(0, 1, 0));
end_mode_3d();
```

For a model write the shader into its materials. `draw_model` then uses it:

```jai
for * castle.materials it.shader = shader;
draw_model(castle, .{0, 0, 0}, 1);
```

The [lighting guide](lighting.md) has a complete program. These names have a meaning of their own here:

| Stage | Name | Content |
| --- | --- | --- |
| Both | `uniform mat4 matModel` | The matrix of the draw call. It leads from the mesh into the world. |
| Both | `uniform mat4 matNormal` | The same for normals: the transposed inverse of `matModel`. Directions stay right if a matrix stretches the mesh. |
| Both | `uniform vec4 colDiffuse` | Color of the `.DIFFUSE` map, multiplied with the tint of `draw_model` |
| Both | `uniform sampler2D texture0`, `texture1`, `texture2` | Textures of the maps `.DIFFUSE`, `.SPECULAR` and `.NORMAL` |

The vertex stage can read every [array of the mesh](3d.md#the-arrays-of-a-mesh). If the mesh does not have
an array, the shader gets the same value as in raylib:

| Input | Array | Without it |
| --- | --- | --- |
| `in vec3 vertexPosition` | `vertices` | |
| `in vec2 vertexTexCoord` | `texcoords` | `(0, 0)` |
| `in vec3 vertexNormal` | `normals` | `(0, 0, 1)` |
| `in vec4 vertexColor` | `colors`, from 0 to 1 | White |
| `in vec4 vertexTangent` | `tangents` | `(1, 0, 0, 1)` |
| `in vec2 vertexTexCoord2` | `texcoords2` | `(0, 0)` |
| `in vec4 vertexBoneIndices`, `vertexBoneWeights` | `bone_indices`, `bone_weights`. See [animations](animation.md#let-a-shader-move-the-vertices). | 0 |

### More maps

Each map of a material has a texture, a color and a value. `shader.locs` says which uniform gets
which texture. For names other than `texture0` to `texture2` write the number yourself:

```jai
shader.locs[ShaderLocationIndex.MAP_ROUGHNESS] = get_shader_location(shader, "roughnessMap");
shader.locs[ShaderLocationIndex.COLOR_SPECULAR] = get_shader_location(shader, "shine");
material.shader = shader;
set_material_texture(*material, .ROUGHNESS, load_texture("rough.png"));
```

- `COLOR_DIFFUSE` and `COLOR_SPECULAR` are the only colors that a shader gets on its own. Set the other
  colors, `value` and `params` with `set_shader_value`, as in raylib.
- This works for the maps `.ALBEDO` to `.BRDF`. Set further textures with `set_shader_value_texture`.
- `.CUBEMAP`, `.IRRADIANCE` and `.PREFILTER` take a [cubemap](cubemaps.md) for a `samplerCube`. The library
  goes by the type in the shader, so other maps can hold a cubemap too, but not `.DIFFUSE`, which is also `.ALBEDO`.
- A map without a texture leaves its uniform alone. The uniform then shows what `set_shader_value_texture`
  gave it. Without that it shows the texture of the `.DIFFUSE` map, as in raylib. A `samplerCube` is black.
- A texture that the shader reads has to be loaded, and so does the one of the `.DIFFUSE` map. Otherwise the
  call returns an error and draws nothing.

### Many copies with one shader

`draw_mesh_instanced` gives the shader the matrix and the tint of each copy:

```glsl
#version 330
in vec3 vertexPosition;
in vec4 vertexColor;
in mat4 instanceTransform;
in vec4 instanceTint;
uniform mat4 mvp;
out vec4 fragColor;
void main() {
    fragColor = vertexColor*instanceTint;
    gl_Position = mvp*instanceTransform*vec4(vertexPosition, 1.0);
}
```

- Your vertex stage has to use `instanceTransform`. Without it all copies lie on top of each other at the
  origin, as in raylib. This also happens with raylib's own vertex stage, the empty text.
- `matModel` and `matNormal` are the identity. To turn a normal write
  `mat3(transpose(inverse(instanceTransform)))*vertexNormal`.
- `gl_InstanceID` is the number of the copy in your list, from 0.
- `tints` needs `instanceTint` in the vertex stage, and the picture has to depend on it. Otherwise the call
  returns an error.
- `cull = true` skips nothing, because the shader can move a copy into the view.
- `draw_mesh` works with the same shader. `instanceTransform` is the identity then and `instanceTint` white.

## Values

```jai
place := get_shader_location(shader, "light");
set_shader_value(shader, place, Vector3.{0.5, 1, 0.25});
```

| Uniform | Value |
| --- | --- |
| `float`, `vec2`, `vec3`, `vec4` | `float32`, `Vector2`, `Vector3`, `Vector4` or an array of `float32` with the same length |
| `int`, `ivec2`, `ivec3`, `ivec4` | `s32` or an array of `s32`. For an `int` of Jai write `cast(s32) count`. |
| `uint`, `uvec2`, `uvec3`, `uvec4` | `u32` or an array of `u32` |
| `bool` | `1` or `0`, as `s32` or `u32` |
| `vec3 lights[8]` | A slice, for example `[] Vector3`. A longer slice sets only as many as the list has. |
| `mat4` | A `Matrix`, with `set_shader_value_matrix` |

- A value of another type returns `false` with the reason, and the last value stays. An `s32`
  does not fit a `uint`, for example.
- raylib's form works too: `set_shader_value(shader, place, *value, .VEC3)`. A pointer does not say
  what it points to. The call compares only the type that you name with the uniform. Make sure that
  the memory holds these numbers. An `int` of Jai has 8 bytes, but `.INT` reads 4.
- For a list from plain numbers write `set_shader_value(shader, place, numbers, .VEC3)`. Here the
  call checks the type of the numbers. A list of `Vector2` does not fit `.VEC3`.
- Parts of a list or a struct have names like `lights[2].color`. Ask for each one. Do not
  calculate one number from another.
- The location -1 returns `false` and changes nothing. You can ignore that, as in raylib.
- A value stays until you change it, also in the next frames. You can set it before
  `begin_shader_mode` or inside it.
- A new value changes only what you draw afterwards.
- A start value in the text, such as `uniform float size = 0.5;`, counts until you set another one.
  Structs and lists can have start values too.
- If both stages have the same uniform, both get its value. Its type must be the same in both,
  and so must its start value if both have one. This also counts for a stage that uses it without
  effect, as in `gain*0`.
- If both stages use a struct, write the same start values in both. Otherwise a member that only the
  other stage reads starts at 0.

## A second texture

```jai
mask_place := get_shader_location(shader, "mask");
set_shader_value_texture(shader, mask_place, mask);
```

The texture stays set until you give the shader another one. A shader can read
16 textures. Each one keeps its [filter and wrap](textures.md).

A `samplerCube` takes a [cubemap](cubemaps.md), such as a sky, in the same way.

## Change the whole picture

Draw the game into a [render texture](textures.md#render-textures). Then draw that
texture with a shader.

```jai
target := load_render_texture(get_screen_width(), get_screen_height());

begin_drawing();
begin_texture_mode(target);
clear_background(SKYBLUE);
begin_mode_3d(camera);
draw_cube(.{0, 1, 0}, 2, 2, 2, RED);
end_mode_3d();
end_texture_mode();

begin_shader_mode(blur);
draw_texture(target.texture, 0, 0, WHITE);
end_shader_mode();
end_drawing();
```

For several effects in a row, use two render textures and draw from one into the other.

## What a shader changes

- All 2D shapes, textures and texts, the [3D shapes and lines](shapes-3d.md), boxes and
  [billboards](models.md#billboards) between `begin_shader_mode` and `end_shader_mode`.
  `clear_background` stays as it is, and so do `draw_mesh`, `draw_mesh_instanced` and `draw_model`.
  They take the [shader of their material](#meshes-and-models).
- Clip, blend modes, cameras and `begin_mode_3d` work together with a shader, in any order.
- For a shape without a texture, `texture0` is white. [The next section](#coordinates-on-a-shape) says what
  `fragTexCoord` holds in 2D. It is `(0, 0)` for a 3D shape. A billboard gives its texture and the places in it.
- `begin_shader_mode` inside another one switches to the new shader. One `end_shader_mode` ends both.
- `begin_shader_mode` with an empty or unloaded shader returns `false` and draws without a shader from then on.
- With your own vertex stage a shape or line that starts outside the window can move into it. Only a
  dashed line with more than 100,000 dashes is cut at the edge of the window before the stage moves it.
- A render texture starts without a shader. After `end_texture_mode` the one from before
  is active again.

## Coordinates on a shape

What `fragTexCoord` holds on a 2D shape depends on how the shape is built:

| `fragTexCoord` | Shapes |
| --- | --- |
| From `(0, 0)` at the top left to `(1, 1)` at the bottom right of the whole shape. It turns with the shape. | `draw_rectangle` in every form, `draw_rectangle_gradient`, `draw_rectangle_gradient_h`, `draw_rectangle_gradient_v`, `draw_pixel` |
| `(0, 0)` at `v1`, `(0, 1)` at `v2` and `(1, 1)` at `v3` | `draw_triangle`, `draw_triangle_gradient` |
| From 0 to 1 in each piece. A gradient starts again in every piece. | `draw_circle`, `draw_circle_gradient`, `draw_circle_sector`, `draw_ellipse`, `draw_ring`, `draw_poly`, `draw_rectangle_rounded`, `draw_triangle_fan`, `draw_triangle_strip`, `draw_line_bezier`, all splines, every outline with `thick`, and `draw_rectangle_lines` and `draw_circle_lines` without it |
| `(0, 0)` everywhere | `draw_line` in every form, `draw_line_strip`, `draw_line_dashed`, and without `thick` the outlines of triangles, rounded rectangles, sectors, rings, ellipses and polygons |

raylib builds round shapes from pieces too and gives lines no coordinates either. With a
[shapes texture](drawing-modes.md#fill-shapes-with-a-texture) the numbers are places in that texture, except on the shapes
that stay plain.

For a gradient along a line, draw a turned rectangle. It covers the same place as `draw_line` with `thick`:

```jai
draw_shaded_line :: (start: Vector2, end: Vector2, thick: float32, color: Color) {
    rec := Rectangle.{start.x, start.y, distance(start, end), thick};
    draw_rectangle(rec, .{0, thick / 2}, -line_angle(start, end) * RAD2DEG, color);
}
```

`fragTexCoord.x` then goes from 0 at `start` to 1 at `end`, and `fragTexCoord.y` from one side of the line to the other.
For a gradient across a circle, draw a square with `draw_rectangle` and leave out its corners in the shader:

```glsl
if (distance(fragTexCoord, vec2(0.5)) > 0.5) discard;
```

## Errors

The error of `load_shader` names the file and the line of your text. It also appears in the
[log](trace.md). The shader that you get is empty then.
Loading never changes the active shader. So you can load a changed file in the middle of the game
and keep the old shader if the new one has a mistake. `begin_shader_mode` with an empty shader
returns an error and turns the active one off.

```jai
changed, error := load_shader("", "wave.fs");
if !error {
    unload_shader(wave);
    wave = changed;
}
```

```text
The fragment stage does not compile. wave.fs:9: error: 'colour' : undeclared identifier
```

| Error | What to do |
| --- | --- |
| `The fragment stage reads 'glow', but the vertex stage has no such output.` | Write `out` in the vertex stage with the same name, or remove it from the fragment stage. |
| `The vertex stage reads 'vertexWeight'. No drawing call fills it.` | Use the [names above](#names-in-a-shader). |
| `The vertex stage has to read 'instanceTransform' as mat4.` | Write `in mat4 instanceTransform;`. The other inputs are `float` or `vec`. |
| `The shader of this material is already unloaded.` | Put another shader into `material.shader`, or `.{}` for none. |
| `The output of this shader does not use 'instanceTint'. ...` | Call `draw_mesh_instanced` without tints in this pass, for example when you draw a shadow map. Otherwise read the input in the vertex stage and use it for the color. |
| `'sky' is neither a sampler2D nor a samplerCube. ...` | Only these two work so far. |
| `A samplerCube needs a cubemap from load_texture_cubemap(). ...` | The texture is flat. [Load a cubemap](cubemaps.md#load-a-cubemap), or read the texture with a `sampler2D`. |
| `This texture is a cubemap. ...` | Read it with a `samplerCube`, or give the shader a flat texture. |
| `The block 'Lights' is not supported. ...` | Write its values as single uniforms. |
| `The uniform 'size' has different types in the two stages.` | Declare it the same way in both, or give one of them another name. |
| `The uniform 'size' has different start values in the two stages.` | Write the same start value in both. |
| `The uniforms of one stage can have at most 16384 bytes.` | Make a list shorter, or put the numbers into a texture. |
| `The location is -1. ...` | The shader has no such uniform, or its result does not depend on it. You can ignore this error, as in raylib. |
| `This location belongs to another shader. ...` | Ask for the location again after you load a shader. Two shaders never share a number. |
| `This uniform is a vec3. Pass a Vector3.` | Nothing was set. Pass the type that the text names. |
| `The list has other numbers than this uniform type. ...` | Nothing was set. `.VEC3` needs `float32`, for example. |
| `The vectors in the list have another size than this uniform type. ...` | Nothing was set. `.VEC3` needs `Vector3` or `float32`, for example. |
| `Frame discarded. Call end_shader_mode() before the frame ends.` | The picture was not shown. Add the missing call. |
| `The active shader was unloaded. ...` | Call `end_shader_mode()` before `unload_shader`. |
| `The active shader reads the render texture that is being drawn. ...` | Draw into another render texture. |
| `Own shaders need shaderc_shared.dll beside the program. ...` | See [below](#give-your-program-to-others). |
| `Own shaders on Direct3D 12 need spirv-cross-c-shared.dll beside the program. ...` | The same. This file is needed on Direct3D 12 only. |
| `shaderc_shared.dll beside the program does not load. ...` | It is damaged, or it is the one of the Vulkan SDK, which needs the Microsoft Visual C++ runtime. Take the [file of the library](#give-your-program-to-others). |
| `The fragment stage does not compile for Direct3D 12. wave.fs:12: ...` | The shader works on Vulkan, but not on Direct3D 12. The text names the way out. See [Direct3D 12](#direct3d-12). |

## Direct3D 12

A shader draws the same picture as on Vulkan, in 2D and in 3D, on shapes, meshes, copies and models, into the
window and into a render texture. Your program does not change. [Some pixels can differ](#pixels-that-differ).

Windows compiles the shader a second time for Direct3D 12. Its compiler refuses a few things that Vulkan accepts.
Most shaders never do them. The error of `load_shader` then names the file, mostly also the line, and the way out:

| In the shader | Write instead |
| --- | --- |
| `texture()`, `dFdx()`, `dFdy()` or `fwidth()` in a loop that takes a different number of steps for each pixel | `textureLod()` or `textureGrad()`. Call the others before the loop. |
| `color[i] = 1.0` on a part of a vector or matrix, if `i` is only known while drawing | A loop with a fixed number of steps, or a list. Reading `color[i]` works. |
| `s.turn[1][i]` or `s.steps[i]` with a matrix or list in a struct from the vertex stage, if `i` is only known while drawing | The matrix or list as an `out` of its own, without the struct |
| More than 31 registers from the vertex stage. A vector or an element of a list takes one, a `mat2x4` takes 4 and not 2. Up to four single numbers can share one. | Shorter lists |
| A loop without an end, a whole number divided by the constant 0, a function without `return` on one of its paths | These are mistakes. Vulkan does not report them. |

A long shader with many loops loads slowly. raylib's `raymarching.fs` takes about 0.7 seconds.

### Pixels that differ

- A pixel can differ from Vulkan by one level, or show the neighboring texel if the shader reads exactly between two.
- With `.ANISOTROPIC_4X`, `_8X` and `_16X` the graphics driver chooses the samples that `texture()` and
  `textureGrad()` mix, and it chooses others for each renderer. On a fine checkerboard the colors
  differed by up to 37 of 255. The other [filters](textures.md#filter) give the same picture on both.
- Thin 3D lines with a shader and the edges of `draw_model_wires` can differ by single pixels, because each
  renderer has its own rule for a line that passes between two pixels. In a window with `.MSAA_4X_HINT` they
  are the same. Direct3D 12 needs Windows 11 24H2 and a recent graphics driver for that. Otherwise these
  lines are 1.4 pixels wide there and not 1.

## Limits

- Write the color of the fragment stage as `out vec4`. With `out vec3` the alpha can be anything, and your
  drawing can be invisible or black on both renderers.
- Textures are `sampler2D` and `samplerCube`. Lists of textures and other kinds do not work yet.
- A block such as `uniform Lights { ... };` does not work. Write single uniforms.
- The uniforms of one stage have at most 16 KiB. That is 256 values of the type `mat4` or 1,024 of the
  type `vec4`. Each element of a list of `float` or `vec3` takes as much as a `vec4`.
- A shader reads at most 16 textures.
- The text needs `#version 140` or newer.
- In 2D `gl_FrontFacing` is false for textures, circles and thick lines on both renderers. In raylib it is true
  there. For thin 2D lines it depends on the direction of the line. In 3D it is the same as in raylib.
- In rare texts the library cannot read the start values, for example with `gl_VertexIndex` in place of
  `gl_VertexID`. They are 0 then, and `load_shader` writes a warning to the log. Set them yourself.

## Who frees what

- `unload_shader` releases a shader. `close_window` releases those that are left.
- `unload_material` also releases the shader and the textures of the material, as in raylib. To keep the shader,
  for example for another material, write `material.shader = .{};` first. `unload_model` leaves shaders alone.
- You can unload a shader or its second texture right after a draw call. What you have
  already drawn still appears.
- A shader does not own its second texture. Unload that yourself.
- The texts and the file names are yours. The shader does not need them after loading.

## Give your program to others

A program that loads a shader needs more files beside it:

| File | Size | License | Needed on |
| --- | --- | --- | --- |
| `shaderc_shared.dll` | 5.3 MB | `shaderc-LICENSE.txt` | Vulkan and Direct3D 12 |
| `spirv-cross-c-shared.dll` | 1.5 MB | `spirv-cross-LICENSE.txt` | Direct3D 12 |

[`tools/build-project.ps1`](../../README.md#build-a-relocatable-jai-project) puts them into the package together with
their licenses. Pass both on. A program without shaders does not need them and gets none.

They come with the library and need nothing but Windows. The program itself can need
[more](../../README.md#what-the-other-computer-needs) if you add a C++ library or a DLL. If you build with
`jaic` yourself, copy them from [shader_compiler](shader_compiler) and [shader_translator](shader_translator).
The Vulkan SDK has files with the same names, but those need the Microsoft Visual C++ runtime.
With another version of the second file `load_shader` returns an error.

## Differences from raylib

- If loading fails, raylib gives you its default shader. Here the shader is empty and you get the reason.
- A new value never changes what you have already drawn. In raylib it can change earlier draws of the same frame.
- A second texture stays set. raylib forgets it after drawing.
- `instanceTint` and the tints of `draw_mesh_instanced` are new.
- A value of the wrong type or for another shader changes nothing and returns the reason.
- A name can have a number here and -1 in raylib if only a calculation shows that it does not matter: a value times 0,
  the last elements of a list that a loop never reaches, or a member of a struct that goes into a function as a whole.
- Texture coordinates of a render texture start at its top. `-height` in the source rectangle, which raylib needs, is not
  necessary and turns the picture upside down. An effect that counts
  pixels in `fragTexCoord.y`, such as raylib's `pixelizer.fs`, starts its rows at the top.
- If a mesh shows a render texture through `texcoords2`, such as a light map, write `1 - v` for each `v` that you take from raylib.
- A shader that projects a place into a render texture or `target.depth`, such as raylib's `shadowmap.fs`, needs the Y axis
  turned: `matrix_multiply(light_view_projection, matrix_scale(1, -1, 1))`.
- A render texture starts without a shader, even inside `begin_shader_mode`.
- Without a texture, [what `fragTexCoord` holds](#coordinates-on-a-shape) depends on the shape. The table there has
  four groups. In raylib the coordinates point to a white spot in the texture of the font.
- Lines in 3D come from the graphics card while a shader is active. Single pixels can differ
  from lines without one.
- The wrap mode `.MIRROR_CLAMP` works like `.CLAMP` in your own shader.
- Render textures store colors that are already multiplied by alpha. This matters only
  if they contain transparent pixels.
