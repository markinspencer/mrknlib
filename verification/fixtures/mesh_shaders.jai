#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";

TITLE :: "mrknlib shaders on meshes";
WIDTH :: 400;
HEIGHT :: 200;

BRICK :: Color.{200, 100, 50, 255};
SWAPPED_BRICK :: Color.{50, 100, 200, 255};
PURE_RED :: Color.{255, 0, 0, 255};
PURE_GREEN :: Color.{0, 255, 0, 255};
PURE_BLUE :: Color.{0, 0, 255, 255};
SHADER_UNLOADED :: "The shader of this material is already unloaded.";
TEXTURE_UNLOADED :: "Provide a live texture. This one is already unloaded.";
CORNERS :: float32.[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0];
SQUARE_INDICES :: u32.[0, 1, 2, 0, 2, 3];

SHOW_SHADE :: #string GLSL
#version 330
in vec4 shade;
out vec4 finalColor;
void main() { finalColor = shade; }
GLSL

EVERY_INPUT :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in vec3 vertexNormal;
in vec4 vertexColor;
in vec4 vertexTangent;
in vec2 vertexTexCoord2;
in vec4 vertexBoneIndices;
in vec4 vertexBoneWeights;
uniform mat4 mvp;
uniform int shown;
out vec4 shade;
void main() {
    vec3 color = vec3(vertexTexCoord, 0.0);
    if (shown == 1) color = vertexNormal;
    if (shown == 2) color = vertexColor.rgb;
    if (shown == 3) color = vertexTangent.xyz;
    if (shown == 4) color = vec3(vertexTexCoord2, 0.0);
    if (shown == 5) color = vertexBoneIndices.xyz/255.0;
    if (shown == 6) color = vertexBoneWeights.xyz;
    if (shown == 7) color = vec3(vertexTangent.w, vertexBoneIndices.w/255.0, vertexBoneWeights.w);
    shade = vec4(color, vertexColor.a);
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL
KINDS_OF_INPUT :: 8;

EVERY_MATRIX :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
uniform mat4 mvp;
uniform mat4 matModel;
uniform mat4 matView;
uniform mat4 matProjection;
uniform mat4 matNormal;
uniform int shown;
uniform vec3 corner;
out vec4 shade;
bool same(vec3 a, vec3 b) { return distance(a, b) < 0.01; }
void main() {
    vec3 seen = (matView*vec4(corner, 1.0)).xyz;
    bool right = same((matModel*vec4(0.0, 0.0, 0.0, 1.0)).xyz, corner) && same(seen, vec3(seen.xy, -100.0));
    shade = right ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 1.0, 1.0);
    if (shown == 1) shade = vec4(normalize((matNormal*vec4(vertexNormal, 1.0)).xyz), 1.0);
    gl_Position = shown == 0 ? matProjection*matView*matModel*vec4(vertexPosition, 1.0) : mvp*vec4(vertexPosition, 1.0);
}
GLSL

RENAMED_NORMAL_MATRIX :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
uniform mat4 mvp;
uniform mat4 tilt;
out vec4 shade;
void main() {
    shade = vec4(normalize((tilt*vec4(vertexNormal, 1.0)).xyz), 1.0);
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL

TWO_COLORS :: #string GLSL
#version 330
in vec2 fragTexCoord;
uniform vec4 colDiffuse;
uniform vec4 shine;
out vec4 finalColor;
void main() { finalColor = fragTexCoord.x < 0.5 ? colDiffuse : shine; }
GLSL

TWO_TEXTURES :: #string GLSL
#version 330
in vec2 fragTexCoord;
uniform sampler2D texture0;
uniform sampler2D other;
out vec4 finalColor;
void main() { finalColor = fragTexCoord.x < 0.5 ? texture(texture0, fragTexCoord) : texture(other, fragTexCoord); }
GLSL

SWAP :: #string GLSL
#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
uniform sampler2D texture0;
uniform vec4 colDiffuse;
out vec4 finalColor;
void main() { finalColor = (texture(texture0, fragTexCoord)*colDiffuse*fragColor).bgra; }
GLSL

COPIES :: #string GLSL
#version 330
in vec3 vertexPosition;
in mat4 instanceTransform;
in vec4 instanceTint;
uniform mat4 mvp;
uniform vec4 colDiffuse;
uniform int shown;
uniform float shift;
out vec4 shade;
void main() {
    shade = colDiffuse*instanceTint;
    if (shown == 1) shade = vec4(float(gl_InstanceID/256)/255.0, float(gl_InstanceID%256)/255.0, 0.0, 1.0);
    vec4 place = instanceTransform*vec4(vertexPosition, 1.0);
    gl_Position = mvp*(place + vec4(shift, 0.0, 0.0, 0.0));
}
GLSL

OUTWARD :: #string GLSL
#version 330
in vec3 fragNormal;
in vec4 fragColor;
uniform vec3 viewer;
out vec4 finalColor;
void main() { finalColor = dot(normalize(fragNormal), viewer) > -0.35 ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 1.0, 1.0); }
GLSL

SHOWN_NORMAL :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
uniform mat4 mvp;
out vec4 shade;
void main() { shade = vec4(vertexNormal, 1.0); gl_Position = mvp*vec4(vertexPosition, 1.0); }
GLSL

BONES :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
in vec4 vertexBoneIndices;
in vec4 vertexBoneWeights;
uniform mat4 mvp;
uniform mat4 boneMatrices[64];
out vec4 shade;
void main() {
    mat4 bone = mat4(0.0);
    for (int i = 0; i < 4; i++) bone += vertexBoneWeights[i]*boneMatrices[int(vertexBoneIndices[i])];
    shade = vec4((bone*vec4(vertexNormal, 0.0)).xyz, 1.0);
    gl_Position = mvp*bone*vec4(vertexPosition, 1.0);
}
GLSL

PALETTE :: #string GLSL
#version 330
in vec2 fragTexCoord;
uniform vec4 palette[2];
out vec4 finalColor;
void main() { finalColor = fragTexCoord.x < 0.5 ? palette[0] : palette[1]; }
GLSL

TWO_TRANSFORMS :: #string GLSL
#version 330
in vec3 vertexPosition;
uniform mat4 transforms[2];
out vec4 shade;
void main() {
    shade = vec4(0.0, 0.0, 1.0, 1.0);
    gl_Position = transforms[1]*transforms[0]*vec4(vertexPosition, 1.0);
}
GLSL

quad: Mesh;
swap: Shader;

place :: (x: float32, y: float32, width: float32, height: float32, distance: float32 = 100) -> Matrix {
    corner := at(x, y + height, distance);
    return matrix_multiply(matrix_scale(width, height, 1), matrix_translate(corner.x, corner.y, corner.z));
}

upload :: (mesh: Mesh) -> Mesh {
    result := mesh;
    accept(#code upload_mesh(*result, false));
    return result;
}

square :: (texcoords: [] float32 = .[], normals: [] float32 = .[], colors: [] u8 = .[], tangents: [] float32 = .[], texcoords2: [] float32 = .[],
           bone_indices: [] u8 = .[], bone_weights: [] float32 = .[]) -> Mesh {
    return upload(.{vertex_count = 4, triangle_count = 2, vertices = CORNERS, indices = SQUARE_INDICES, texcoords = texcoords, normals = normals,
                    colors = colors, tangents = tangents, texcoords2 = texcoords2, bone_indices = bone_indices, bone_weights = bone_weights});
}

four_times :: (values: [$N] $T) -> [4 * N] T {
    all: [4 * N] T;
    for * all it.* = values[it_index % N];
    return all;
}

shader_from :: (vertex: string, fragment: string) -> Shader {
    shader, error := load_shader_from_memory(vertex, fragment);
    check(is_shader_valid(shader) && !error, error);
    return shader;
}

location :: (shader: Shader, name: string) -> s32 {
    found, error := get_shader_location(shader, name);
    check(found >= 0 && !error, error);
    return found;
}

set :: (shader: Shader, name: string, value: $T) {
    accept(#code set_shader_value(shader, location(shader, name), value));
}

material_with :: (shader: Shader, color := WHITE, texture := Texture2D.{}) -> Material {
    maps := NewArray(2, MaterialMap, allocator = temp);
    maps[0] = .{texture = texture, color = color};
    maps[1].color = WHITE;
    return .{shader = shader, maps = maps};
}

solid_texture :: (color: Color, size := 10) -> Texture2D {
    image := gen_image_color(size, size, color);
    texture, error := load_texture_from_image(image);
    check(!error, error);
    unload_image(image);
    return texture;
}

draw_square :: (material: Material, x: int, y: int, width: int, height: int, distance: float32 = 100) {
    accept(#code draw_mesh(quad, material, place(xx x, xx y, xx width, xx height, distance)));
}

check_updates_after_release :: () {
    check(round != "first" || quad.id == 1, "the first square needs id 1, or this picture cannot find an update that goes to the wrong mesh");
    small := float32.[0, 0, 0, 0.25, 0, 0, 0.25, 0.25, 0, 0, 0.25, 0];
    kept := square();
    released := square();
    material := material_with(swap, PURE_GREEN);
    start_frame();
    begin_view();
    draw_square(material, 10, 10, 100, 100);
    end_view();
    accept(#code update_mesh_buffer(quad, .POSITION, small, 0));
    accept(#code end_drawing());

    replacement := square();
    start_frame();
    begin_view();
    accept(#code draw_mesh(released, material, place(10, 10, 100, 100)));
    end_view();
    accept(#code end_drawing());
    accept(#code unload_mesh(released));

    start_frame();
    begin_view();
    draw_square(material, 10, 10, 100, 100);
    accept(#code update_mesh_buffer(quad, .POSITION, CORNERS, 0));
    draw_square(material, 120, 10, 100, 100);
    accept(#code draw_mesh(kept, material, place(230, 10, 20, 20)));
    accept(#code draw_mesh(replacement, material, place(260, 10, 20, 20)));
    refuse("Provide an uploaded mesh. This one was never uploaded or is already unloaded.",
           #code draw_mesh(.{vertex_count = 4, triangle_count = 2}, material, place(300, 10, 20, 20)));
    end_view();
    paint(*expected, 10, 85, 25, 25, PURE_GREEN);
    paint(*expected, 120, 10, 100, 100, PURE_GREEN);
    paint(*expected, 230, 10, 20, 20, PURE_GREEN);
    paint(*expected, 260, 10, 20, 20, PURE_GREEN);
    show("updates-after-release");
    accept(#code unload_mesh(kept));
    accept(#code unload_mesh(replacement));
}

check_inputs :: () {
    texcoords, normals := four_times(float32.[0.2, 0.4]), four_times(float32.[0.4, 0.6, 0.8]);
    colors, tangents := four_times(u8.[51, 102, 204, 255]), four_times(float32.[0.6, 0.2, 0.4, 0.8]);
    texcoords2, indices, weights := four_times(float32.[0.8, 0.6]), four_times(u8.[10, 200, 255, 3]), four_times(float32.[1, 0.2, 0.6, 0.4]);
    full := square(texcoords, normals, colors, tangents, texcoords2, indices, weights);
    bare := square();
    mixed := square(normals = normals, bone_indices = indices);
    turned := four_times(float32.[0.8, 0, 0.2]);
    last := four_times(u8.[1, 2, 3, 4]);
    Expected_Input :: struct { full, bare, mixed: Color; }
    COLORS :: Expected_Input.[
        .{.{51, 102, 0, 255}, BLACK, BLACK},
        .{.{102, 153, 204, 255}, PURE_BLUE, .{102, 153, 204, 255}},
        .{.{51, 102, 204, 255}, WHITE, WHITE},
        .{.{153, 51, 102, 255}, PURE_RED, PURE_RED},
        .{.{204, 153, 0, 255}, BLACK, BLACK},
        .{.{10, 200, 255, 255}, BLACK, .{10, 200, 255, 255}},
        .{.{255, 51, 153, 255}, BLACK, BLACK},
        .{.{204, 3, 102, 255}, PURE_RED, .{255, 3, 0, 255}}
    ];
    #assert COLORS.count == KINDS_OF_INPUT;
    shader := shader_from(EVERY_INPUT, SHOW_SHADE);
    material := material_with(shader);
    start_frame();
    begin_view();
    for COLORS {
        set(shader, "shown", cast(s32) it_index);
        for mesh, row: Mesh.[full, bare, mixed] {
            accept(#code draw_mesh(mesh, material, place(xx (10 + 20 * it_index), xx (10 + 20 * row), 15, 15)));
        }
        paint(*expected, 10 + 20 * it_index, 10, 15, 15, it.full);
        paint(*expected, 10 + 20 * it_index, 30, 15, 15, it.bare);
        paint(*expected, 10 + 20 * it_index, 50, 15, 15, it.mixed);
    }
    accept(#code update_mesh_buffer(mixed, .NORMAL, turned, 0));
    accept(#code update_mesh_buffer(mixed, .BONEINDICES, last, 0));
    for kind: s32.[1, 5, 7] {
        set(shader, "shown", kind);
        accept(#code draw_mesh(mixed, material, place(xx (10 + 20 * it_index), 80, 15, 15)));
    }
    paint(*expected, 10, 80, 15, 15, .{204, 0, 51, 255});
    paint(*expected, 30, 80, 15, 15, .{1, 2, 3, 255});
    paint(*expected, 50, 80, 15, 15, .{255, 4, 0, 255});
    end_view();
    show("inputs");
    for Mesh.[full, bare, mixed] accept(#code unload_mesh(it));
    accept(#code unload_shader(shader));
}

check_tangents_after_the_upload :: () {
    texcoords, normals := float32.[1, 0, 1, 1, 0, 1, 0, 0], four_times(float32.[0, 0, 1]);
    colors := four_times(u8.[255, 255, 255, 255]);
    corners, indices := CORNERS, SQUARE_INDICES;
    mesh := square(texcoords = texcoords, normals = normals, colors = colors);
    mesh.vertices = corners;
    mesh.indices = indices;
    mesh.texcoords = texcoords;
    mesh.normals = normals;
    shader := shader_from(EVERY_INPUT, SHOW_SHADE);
    material := material_with(shader);
    start_frame();
    begin_view();
    set(shader, "shown", cast(s32) 3);
    accept(#code draw_mesh(mesh, material, place(10, 10, 20, 20)));
    accept(#code gen_mesh_tangents(*mesh));
    accept(#code draw_mesh(mesh, material, place(40, 10, 20, 20)));
    set(shader, "shown", cast(s32) 1);
    accept(#code draw_mesh(mesh, material, place(70, 10, 20, 20)));
    set(shader, "shown", cast(s32) 7);
    accept(#code draw_mesh(mesh, material, place(100, 10, 20, 20)));
    for * texcoords it.* = float32.[0, 0, 0, 1, 1, 1, 1, 0][it_index];
    for * mesh.tangents it.* = 0.5;
    set(shader, "shown", cast(s32) 3);
    for * mesh.normals it.* = float32.[1, 0, 0][it_index % 3];
    accept(#code gen_mesh_tangents(*mesh));
    accept(#code draw_mesh(mesh, material, place(130, 10, 20, 20)));
    end_view();
    paint(*expected, 10, 10, 20, 20, PURE_RED);
    paint(*expected, 40, 10, 20, 20, BLACK);
    paint(*expected, 70, 10, 20, 20, PURE_BLUE);
    paint(*expected, 100, 10, 20, 20, PURE_RED);
    paint(*expected, 130, 10, 20, 20, PURE_GREEN);
    show("tangents-after-the-upload");
    mesh.texcoords, mesh.normals = .[], .[];
    accept(#code unload_mesh(mesh));
    accept(#code unload_shader(shader));
}

check_matrices :: () {
    normals := four_times(float32.[0.6, 0.8, 0]);
    tilted := square(normals = normals);
    shader := shader_from(EVERY_MATRIX, SHOW_SHADE);
    renamed := shader_from(RENAMED_NORMAL_MATRIX, SHOW_SHADE);
    renamed.locs[ShaderLocationIndex.MATRIX_NORMAL] = location(renamed, "tilt");
    draw :: (tilted: Mesh, shader: Shader, x: int, y: int) {
        for 0..1 {
            left: float32 = xx (x + 50 * it);
            set(shader, "shown", cast(s32) it);
            set(shader, "corner", at(left, xx (y + 20), 100));
            accept(#code draw_mesh(tilted, material_with(shader), place(left, xx y, 40, 20)));
        }
    }
    target := new_target(110, 40);
    begin_target(target, BACKGROUND);
    begin_target_view(target);
    draw(tilted, shader, 5, 10);
    end_view();
    accept(#code end_texture_mode());
    start_frame();
    begin_view();
    draw(tilted, shader, 10, 10);
    accept(#code draw_mesh(tilted, material_with(renamed), place(110, 10, 40, 20)));
    end_view();
    accept(#code begin_mode_3d(.{position = .{FAR_AWAY - 100, 0, -FAR_AWAY}, target = .{FAR_AWAY - 100, 0, 0}, fovy = xx get_screen_height(), projection = .ORTHOGRAPHIC}));
    accept(#code draw_mesh(quad, material_with(swap, BRICK), matrix_multiply(matrix_multiply(matrix_scale(20, 10, 1), matrix_rotate_y(PI)), matrix_translate(FAR_AWAY - 90, 20, 0))));
    end_view();
    accept(#code draw_texture(target.texture, 200, 150, WHITE));
    FOLLOWED :: Color.{90, 239, 0, 255};
    paint(*expected, 10, 10, 40, 20, PURE_GREEN);
    paint(*expected, 60, 10, 40, 20, FOLLOWED);
    paint(*expected, 110, 10, 40, 20, FOLLOWED);
    paint(*expected, get_screen_width() / 2 - 10, get_screen_height() / 2 - 30, 20, 10, SWAPPED_BRICK);
    paint(*expected, 205, 160, 40, 20, PURE_GREEN);
    paint(*expected, 255, 160, 40, 20, FOLLOWED);
    show("matrices");
    accept(#code unload_render_texture(target));
    accept(#code unload_mesh(tilted));
    accept(#code unload_shader(shader));
    accept(#code unload_shader(renamed));
}

check_colors_and_maps :: () {
    colors := shader_from("", TWO_COLORS);
    colors.locs[ShaderLocationIndex.COLOR_SPECULAR] = location(colors, "shine");
    textures := shader_from("", TWO_TEXTURES);
    red, green, blue := solid_texture(PURE_RED), solid_texture(PURE_GREEN), solid_texture(PURE_BLUE);
    maps: [11] MaterialMap;
    for * maps it.color = WHITE;
    maps[MaterialMapIndex.DIFFUSE].color = BRICK;
    maps[MaterialMapIndex.SPECULAR].color = .{0, 102, 51, 255};
    material := Material.{shader = colors, maps = maps};
    halves :: (x: int, left: Color, right: Color) {
        paint(*expected, x, 10, 10, 20, left);
        paint(*expected, x + 10, 10, 10, 20, right);
    }

    start_frame();
    begin_view();
    draw_square(material, 10, 10, 20, 20);
    halves(10, BRICK, .{0, 102, 51, 255});
    draw_square(.{shader = colors}, 40, 10, 20, 20);
    halves(40, WHITE, WHITE);

    material.shader = textures;
    draw_square(material, 70, 10, 20, 20);
    halves(70, WHITE, WHITE);
    maps[MaterialMapIndex.DIFFUSE].texture = red;
    draw_square(material, 100, 10, 20, 20);
    halves(100, PURE_RED, PURE_RED);
    accept(#code set_shader_value_texture(textures, location(textures, "other"), green));
    draw_square(material, 130, 10, 20, 20);
    halves(130, PURE_RED, PURE_GREEN);
    for map: MaterialMapIndex.METALNESS..MaterialMapIndex.BRDF {
        x := 160 + 22 * (cast(int) map - 1);
        index := cast(ShaderLocationIndex) (cast(int) ShaderLocationIndex.MAP_DIFFUSE + cast(int) map);
        textures.locs[index] = location(textures, "other");
        maps[map].texture = blue;
        draw_square(material, x, 10, 20, 20);
        halves(x, PURE_RED, PURE_BLUE);
        textures.locs[index] = -1;
        maps[map].texture = .{};
    }
    end_view();
    show("colors-and-maps");
    for Texture2D.[red, green, blue] accept(#code unload_texture(it));
    accept(#code unload_shader(colors));
    accept(#code unload_shader(textures));
}

check_elements_of_lists :: () {
    colors, matrices := shader_from("", PALETTE), shader_from(TWO_TRANSFORMS, SHOW_SHADE);
    colors.locs[ShaderLocationIndex.COLOR_DIFFUSE] = location(colors, "palette[0]");
    colors.locs[ShaderLocationIndex.COLOR_SPECULAR] = location(colors, "palette[1]");
    matrices.locs[ShaderLocationIndex.MATRIX_MVP] = location(matrices, "transforms[1]");
    accept(#code set_shader_value_matrix(matrices, location(matrices, "transforms[0]"), matrix_translate(2, 0, 0)));
    material := material_with(colors, PURE_RED);
    material.maps[1].color = PURE_GREEN;
    start_frame();
    begin_view();
    draw_square(material, 10, 10, 40, 20);
    draw_square(material_with(matrices), 60, 10, 20, 20);
    end_view();
    paint(*expected, 10, 10, 20, 20, PURE_RED);
    paint(*expected, 30, 10, 20, 20, PURE_GREEN);
    paint(*expected, 100, 10, 20, 20, PURE_BLUE);
    show("elements-of-lists");
    accept(#code unload_shader(colors));
    accept(#code unload_shader(matrices));
}

check_shader_mode_and_material :: () {
    plain, shaded := material_with(.{}, BRICK), material_with(swap, BRICK);
    start_frame();
    begin_view();
    accept(#code begin_shader_mode(swap));
    draw_square(plain, 10, 10, 20, 20);
    draw_square(shaded, 40, 10, 20, 20);
    draw_box(70, 10, 20, 20, 100, BRICK);
    accept(#code end_shader_mode());
    draw_square(shaded, 100, 10, 20, 20);
    draw_box(130, 10, 20, 20, 100, BRICK);
    draw_square(plain, 160, 10, 20, 20);
    draw_square(shaded, 190, 10, 40, 40, 100);
    draw_square(material_with(.{}, PURE_GREEN), 210, 30, 40, 40, 200);
    draw_square(material_with(swap, PURE_GREEN), 200, 20, 10, 10, 50);
    accept(#code begin_blend_mode(.ADDITIVE));
    draw_square(material_with(swap, .{10, 20, 30, 255}), 270, 10, 20, 20);
    accept(#code end_blend_mode());
    accept(#code begin_scissor_mode(310, 10, 5, 5));
    draw_square(shaded, 300, 0, 40, 40);
    accept(#code end_scissor_mode());
    end_view();
    accept(#code draw_rectangle(10, 100, 20, 20, BRICK));
    for int.[10, 130, 160] paint(*expected, it, 10, 20, 20, BRICK);
    for int.[40, 70, 100] paint(*expected, it, 10, 20, 20, SWAPPED_BRICK);
    paint(*expected, 210, 30, 40, 40, PURE_GREEN);
    paint(*expected, 190, 10, 40, 40, SWAPPED_BRICK);
    paint(*expected, 200, 20, 10, 10, PURE_GREEN);
    paint(*expected, 270, 10, 20, 20, .{47, 44, 49, 255});
    paint(*expected, 310, 10, 5, 5, SWAPPED_BRICK);
    paint(*expected, 10, 100, 20, 20, BRICK);
    show("shader-mode-and-material");
}

check_releases_while_draws_wait :: () {
    everywhere := place(0, 0, 400, 200);
    shader := shader_from("", SWAP);
    brick := solid_texture(BRICK);
    material := load_material_default();
    material.shader = shader;
    accept(#code set_material_texture(*material, .DIFFUSE, brick));
    kept := load_material_default();
    kept.shader = swap;
    mesh := square();
    start_frame();
    begin_view();
    accept(#code draw_mesh(mesh, material, place(10, 10, 20, 20)));
    accept(#code draw_mesh(mesh, kept, place(40, 10, 20, 20)));
    accept(#code unload_mesh(mesh));
    check(is_material_valid(material), "a material with a live shader is valid");
    accept(#code unload_material(material));
    check(!is_shader_valid(shader) && !is_material_valid(material), "unload_material releases the shader");
    kept.shader = .{};
    accept(#code unload_material(kept));
    check(is_shader_valid(swap), "a shader that was taken out stays");
    refuse("Provide an uploaded mesh. This one was never uploaded or is already unloaded.", #code draw_mesh(mesh, material_with(swap, HIDDEN), everywhere));
    refuse(TEXTURE_UNLOADED, #code draw_mesh(quad, material_with(swap, HIDDEN, brick), everywhere));
    refuse("Provide an uploaded mesh to unload_mesh(). This one was never uploaded or is already unloaded.", #code unload_mesh(mesh));
    refuse("Provide a live texture. This one is empty or already unloaded.", #code unload_texture(brick));
    accept(#code draw_mesh(square(), material_with(swap, texture = solid_texture(PURE_RED)), place(70, 10, 20, 20)));
    end_view();
    paint(*expected, 10, 10, 20, 20, SWAPPED_BRICK);
    paint(*expected, 40, 10, 20, 20, WHITE);
    paint(*expected, 70, 10, 20, 20, PURE_BLUE);
    show("released");

    start_frame();
    begin_view();
    draw_square(material_with(swap, BRICK), 10, 10, 20, 20);
    end_view();
    paint(*expected, 10, 10, 20, 20, SWAPPED_BRICK);
    show("after-released");
}

check_copies :: () {
    COLUMNS :: 100;
    COPIES_IN_ALL :: 2000;
    TINTS :: Color.[PURE_RED, PURE_GREEN, .{255, 255, 0, 255}];
    COLOR :: Color.{204, 102, 51, 255};
    TINTED :: Color.[.{204, 0, 0, 255}, .{0, 102, 0, 255}, .{204, 102, 0, 255}];
    shader := shader_from(COPIES, SHOW_SHADE);
    material := material_with(shader, COLOR);
    transforms: [COPIES_IN_ALL] Matrix;
    tints: [COPIES_IN_ALL] Color;
    target := new_target(60, 20);
    three := Matrix.[place(0, 0, 20, 20), place(20, 0, 20, 20), place(40, 0, 20, 20)];

    start_frame();
    begin_view();
    for * transforms {
        x, y := 2 * (it_index % COLUMNS), 5 + 3 * (it_index / COLUMNS);
        it.* = place(xx x, xx y, 2, 3);
        tints[it_index] = TINTS[it_index % 3];
        paint(*expected, x, y, 2, 3, .{xx (it_index / 256), xx (it_index % 256), 0, 255});
        paint(*expected, 200 + x, y, 2, 3, TINTED[it_index % 3]);
        paint(*expected, 200 + x, 100 + y, 2, 3, TINTED[it_index % 3]);
    }
    set(shader, "shown", cast(s32) 1);
    accept(#code draw_mesh_instanced(quad, material, transforms));
    set(shader, "shown", cast(s32) 0);
    set(shader, "shift", 5200.0);
    for * transforms it._14 -= 5000;
    accept(#code draw_mesh_instanced(quad, material, transforms, tints, cull = true));
    for * transforms it._24 -= 100;
    accept(#code draw_mesh_instanced(quad, material, transforms, tints));
    for * transforms it.* = .{};
    for * tints it.* = HIDDEN;
    set(shader, "shift", 0.0);
    end_view();

    accept(#code begin_texture_mode(target));
    accept(#code clear_background(BLACK));
    begin_target_view(target);
    accept(#code draw_mesh_instanced(quad, material, three, TINTS));
    end_view();
    accept(#code end_texture_mode());
    image, error := load_image_from_texture(target.texture);
    check(!error, error);
    for TINTED check(same_color(image, 10 + 20 * it_index, 10, it), "a copy in a render texture that is read before the frame ends");
    unload_image(image);

    begin_view();
    accept(#code draw_mesh_instanced(quad, material, .[place(10, 80, 20, 20), place(40, 80, 20, 20)]));
    accept(#code draw_mesh_instanced(quad, material, .[]));
    draw_square(material, 70, 80, 20, 20);
    end_view();
    paint(*expected, 10, 80, 20, 20, COLOR);
    paint(*expected, 40, 80, 20, 20, COLOR);
    paint(*expected, 70, 80, 20, 20, COLOR);
    show("copies");
    accept(#code unload_render_texture(target));
    accept(#code unload_shader(shader));
}

same_color :: (image: Image, x: int, y: int, color: Color, tolerance := 0) -> bool {
    found := get_image_color(image, xx x, xx y);
    return abs(cast(int) found.r - color.r) <= tolerance && abs(cast(int) found.g - color.g) <= tolerance && abs(cast(int) found.b - color.b) <= tolerance;
}

model_of :: (meshes: [] Mesh, materials: [] Material) -> Model {
    materials_of_meshes := NewArray(meshes.count, s64, allocator = temp);
    for * materials_of_meshes it.* = it_index;
    return .{transform = matrix_identity(), meshes = array_copy(meshes,, temp), materials = array_copy(materials,, temp), mesh_material = materials_of_meshes};
}

check_neighboring_draws :: () {
    SAMPLE :: #string GLSL
#version 330
uniform sampler2D picture;
out vec4 finalColor;
void main() { finalColor = texture(picture, vec2(1.125, 0.5)); }
GLSL
    sample := shader_from("", SAMPLE);
    sample.locs[ShaderLocationIndex.MAP_SPECULAR] = location(sample, "picture");
    copies := shader_from(COPIES, SHOW_SHADE);
    pixels := u8.[200, 0, 0, 255, 0, 0, 200, 255];
    pair, error := load_texture_from_image(.{data = pixels, width = 2, height = 1});
    check(!error, error);
    green := solid_texture(PURE_GREEN);
    accept(#code set_texture_filter(green, .POINT));
    accept(#code set_texture_wrap(green, .REPEAT));
    mapped := material_with(sample);
    mapped.maps[MaterialMapIndex.SPECULAR].texture = pair;
    fallback := material_with(sample, texture = pair);
    solid := material_with(swap, PURE_GREEN);
    targets := RenderTexture2D.[new_target(20, 20), new_target(20, 20)];

    start_frame();
    begin_view();
    draw_square(solid, 10, 10, 20, 20);
    draw_square(solid, 40, 10, 20, 20);
    accept(#code begin_scissor_mode(70, 10, 10, 20));
    draw_square(solid, 70, 10, 20, 20);
    accept(#code end_scissor_mode());
    draw_square(solid, 100, 10, 20, 20);
    half := quad;
    half.triangle_count = 1;
    accept(#code draw_mesh(half, solid, place(129.75, 10, 20.5, 20.5)));
    draw_square(solid, 160, 10, 20, 20);
    for x: int.[10, 40, 100, 160] paint(*expected, x, 10, 20, 20, PURE_GREEN);
    paint(*expected, 70, 10, 10, 20, PURE_GREEN);
    for row: 0..19 for column: 20 - row..19 paint(*expected, 130 + column, 10 + row, 1, 1, PURE_GREEN);

    for material: Material.[mapped, fallback] {
        y := 40 + 30 * it_index;
        accept(#code set_texture_filter(pair, .POINT));
        accept(#code set_texture_wrap(pair, .REPEAT));
        draw_square(material, 10, y, 20, 20);
        accept(#code set_texture_filter(pair, .BILINEAR));
        draw_square(material, 40, y, 20, 20);
        accept(#code set_texture_wrap(pair, .CLAMP));
        draw_square(material, 70, y, 20, 20);
        paint(*expected, 10, y, 20, 20, .{200, 0, 0, 255});
        paint(*expected, 40, y, 20, 20, .{150, 0, 50, 255});
        paint(*expected, 70, y, 20, 20, .{0, 0, 200, 255});
    }
    accept(#code set_texture_filter(pair, .POINT));
    accept(#code set_texture_wrap(pair, .REPEAT));
    draw_square(material_with(sample, texture = green), 100, 70, 20, 20);
    draw_square(fallback, 130, 70, 20, 20);
    paint(*expected, 100, 70, 20, 20, PURE_GREEN);
    paint(*expected, 130, 70, 20, 20, .{200, 0, 0, 255});

    instanced := material_with(copies, PURE_GREEN);
    accept(#code draw_mesh_instanced(quad, instanced, .[place(10, 100, 20, 20), place(40, 100, 20, 20)]));
    accept(#code draw_mesh_instanced(quad, instanced, .[place(70, 100, 20, 20), place(100, 100, 20, 20)]));
    accept(#code draw_mesh_instanced(quad, instanced, .[place(130, 100, 20, 20)]));
    accept(#code draw_mesh_instanced(quad, instanced, .[place(160, 100, 20, 20)]));
    for i: 0..5 paint(*expected, 10 + 30 * i, 100, 20, 20, PURE_GREEN);
    end_view();

    for targets {
        begin_target(it, BACKGROUND);
        accept(#code end_texture_mode());
    }
    for targets {
        accept(#code begin_texture_mode(it));
        begin_target_view(it);
        draw_square(solid, 0, 0, 20, 20);
        end_view();
        accept(#code end_texture_mode());
    }
    for targets {
        x := 10 + 30 * it_index;
        accept(#code draw_texture(it.texture, xx x, 130));
        paint(*expected, x, 130, 20, 20, PURE_GREEN);
    }
    show("neighbors");
    for targets accept(#code unload_render_texture(it));
    accept(#code unload_texture(pair));
    accept(#code unload_texture(green));
    accept(#code unload_shader(sample));
    accept(#code unload_shader(copies));
}

check_filters_of_one_texture :: () {
    LEVEL_OF_DETAIL :: 1.25;
    COLUMN :: 0.375;
    HEIGHT_OF_PANEL :: 40;
    pixels: [4 * 4 + 2 * 2 + 1] Color;
    for * pixels {
        if it_index < 16 it.* = HIDDEN;
        else if it_index == 20 it.* = .{0, 0, 240, 255};
        else it.* = ifx it_index % 2 then BLACK else Color.{240, 0, 0, 255};
    }
    texture, error := load_texture_from_image(.{data = cast([] u8) .{pixels.count * size_of(Color), xx pixels.data}, width = 4, height = 4, mipmaps = 3});
    check(!error, error);
    rows := HEIGHT_OF_PANEL * pow(2.0, LEVEL_OF_DETAIL) / 4;
    panel := square(texcoords = float32.[COLUMN, rows, COLUMN, rows, COLUMN, 0, COLUMN, 0]);
    start_frame();
    begin_view();
    for filter: TextureFilter.[.POINT, .BILINEAR, .TRILINEAR, .POINT] {
        accept(#code set_texture_filter(texture, filter));
        accept(#code draw_mesh(panel, material_with(swap, texture = texture), place(xx (10 + 30 * it_index), 10, 20, HEIGHT_OF_PANEL)));
    }
    end_view();
    image := finish_picture("filters-of-one-texture");
    for Color.[.{0, 0, 240, 255}, .{0, 0, 180, 255}, .{60, 0, 135, 255}, .{0, 0, 240, 255}] {
        expect_near(image, 20 + 30 * it_index, 30, it, 3, "a texture whose filter changed between two draws");
    }
    unload_image(image);
    accept(#code unload_mesh(panel));
    accept(#code unload_texture(texture));
}

check_numbers_of_vertices :: () {
    shader := shader_from(#string GLSL
#version 330
in vec3 vertexPosition;
in mat4 instanceTransform;
uniform mat4 mvp;
out vec4 shade;
void main() {
    vec2 corners[4] = vec2[4](vec2(0.0, 0.0), vec2(1.0, 0.0), vec2(1.0, 1.0), vec2(0.0, 1.0));
    bool right = gl_VertexID < 4 && vertexPosition.xy == corners[gl_VertexID%4];
    shade = right ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 1.0, 1.0);
    gl_Position = mvp*instanceTransform*vec4(vertexPosition, 1.0);
}
GLSL, SHOW_SHADE);
    material := material_with(shader);
    start_frame();
    begin_view();
    accept(#code begin_shader_mode(swap));
    draw_box(10, 10, 20, 20, 100, BRICK);
    accept(#code end_shader_mode());
    draw_square(material, 40, 10, 20, 20);
    accept(#code draw_mesh_instanced(quad, material, .[place(70, 10, 20, 20), place(100, 10, 20, 20)]));
    draw_square(material, 130, 10, 20, 20);
    end_view();
    paint(*expected, 10, 10, 20, 20, SWAPPED_BRICK);
    for int.[40, 70, 100, 130] paint(*expected, it, 10, 20, 20, PURE_GREEN);
    show("numbers-of-vertices");
    accept(#code unload_shader(shader));
}

check_models :: () {
    TINT :: Color.{255, 51, 102, 255};
    first, second := square(), square();
    shader := shader_from("", SWAP);
    gone := solid_texture(HIDDEN);
    model := model_of(.[first, second], .[material_with(swap, BRICK), material_with(shader, BRICK)]);
    owned, error := load_model_from_mesh(square());
    check(!error, error);
    owned.materials[0].shader = swap;

    start_frame();
    begin_view();
    accept(#code draw_model(model, at(10, 30, 100), .{0, 0, 1}, 0, .{20, 20, 1}, TINT));
    check(is_model_valid(model), "a model whose shaders are loaded is valid");
    accept(#code draw_model(owned, at(40, 30, 100), 20, BRICK));
    accept(#code draw_model(owned, at(90, 30, 100), .{0, 0, 1}, 90, .{20, 20, 1}, BRICK));
    accept(#code draw_model_wires(owned, at(200.25, 50.75, 100), 40.5, BRICK));
    accept(#code unload_model(owned));
    check(is_shader_valid(swap), "unload_model leaves the shader alone");
    model.materials[1].maps[0].texture = gone;
    accept(#code unload_texture(gone));
    refuse("Provide a live texture. This one is already unloaded.", #code draw_model(model, at(200, 30, 100), 20, HIDDEN));
    model.materials[1].maps[0].texture = .{};
    accept(#code unload_shader(shader));
    check(!is_model_valid(model) && !is_material_valid(model.materials[1]) && is_material_valid(model.materials[0]), "a model with an unloaded shader");
    refuse(SHADER_UNLOADED, #code draw_model(model, at(200, 30, 100), 20, HIDDEN));
    draw_square(material_with(swap, BRICK), 100, 10, 20, 20);
    ended := shader_from("", SWAP);
    accept(#code begin_shader_mode(ended));
    accept(#code unload_shader(ended));
    model.materials[1].shader = .{};
    accept(#code draw_model(model, at(130, 30, 100), 20));
    accept(#code end_shader_mode());
    end_view();
    paint(*expected, 130, 10, 20, 20, BRICK);
    paint(*expected, 10, 10, 20, 20, .{20, 20, 200, 255});
    paint(*expected, 40, 10, 20, 20, SWAPPED_BRICK);
    paint(*expected, 70, 10, 20, 20, SWAPPED_BRICK);
    paint(*expected, 100, 10, 20, 20, SWAPPED_BRICK);
    for int.[10, 50] paint(*expected, 200, it, 41, 1, SWAPPED_BRICK);
    for int.[200, 240] paint(*expected, it, 10, 1, 41, SWAPPED_BRICK);
    for 0..40 paint(*expected, 200 + it, 50 - it, 1, 1, SWAPPED_BRICK);
    show("models");
    accept(#code unload_mesh(first));
    accept(#code unload_mesh(second));
}

check_refused_draws :: () {
    everywhere := place(0, 0, 400, 200);
    dead := shader_from("", SWAP);
    accept(#code unload_shader(dead));
    textures := shader_from("", TWO_TEXTURES);
    textures.locs[ShaderLocationIndex.MAP_SPECULAR] = location(textures, "other");
    gone := solid_texture(HIDDEN);
    accept(#code unload_texture(gone));
    target, empty := new_target(20, 20), new_target(20, 20);
    without_color := shader_from(COPIES, "#version 330\nout vec4 finalColor;\nvoid main() { finalColor = vec4(1.0); }\n");
    in_second_map :: (shader: Shader, texture: Texture2D) -> Material {
        material := material_with(shader, HIDDEN);
        material.maps[1].texture = texture;
        return material;
    }
    broken := everywhere;
    broken._11 = FLOAT32_INFINITY;

    refuse("Call begin_drawing() before begin_mode_3d().", #code begin_mode_3d(window_camera()));
    start_frame();
    refuse("Call begin_mode_3d() before draw_mesh().", #code draw_mesh(quad, material_with(swap), everywhere));
    begin_view();
    draw_square(material_with(swap, BRICK), 10, 10, 20, 20);
    refuse(SHADER_UNLOADED, #code draw_mesh(quad, material_with(dead, HIDDEN), everywhere));
    refuse(SHADER_UNLOADED, #code draw_mesh_instanced(quad, material_with(dead, HIDDEN), .[everywhere]));
    refuse(TEXTURE_UNLOADED, #code draw_mesh(quad, in_second_map(textures, gone), everywhere));
    refuse("This render texture has no contents. Draw into it after begin_texture_mode() first.", #code draw_mesh(quad, in_second_map(textures, empty.texture), everywhere));
    refuse("The transform of a mesh must be finite.", #code draw_mesh(quad, material_with(swap, HIDDEN), broken));
    refuse("The transform of a mesh must be finite.", #code draw_mesh_instanced(quad, material_with(swap, HIDDEN), .[everywhere, broken]));
    refuse("The output of this shader does not use 'instanceTint'. Leave out the tints in this pass, or use the input in the shader.",
           #code draw_mesh_instanced(quad, material_with(swap, HIDDEN), .[everywhere], .[HIDDEN]));
    refuse("The output of this shader does not use 'instanceTint'. Leave out the tints in this pass, or use the input in the shader.",
           #code draw_mesh_instanced(quad, material_with(without_color), .[everywhere], .[HIDDEN]));
    refuse("Provide one tint for each transform, or none.", #code draw_mesh_instanced(quad, material_with(swap, HIDDEN), .[everywhere], .[HIDDEN, HIDDEN]));
    draw_square(in_second_map(swap, gone), 40, 10, 20, 20);
    end_view();
    accept(#code begin_texture_mode(target));
    accept(#code clear_background(BACKGROUND));
    begin_target_view(target);
    refuse("A render texture cannot be drawn into itself. Call end_texture_mode() first.", #code draw_mesh(quad, in_second_map(textures, target.texture), everywhere));
    end_view();
    accept(#code end_texture_mode());
    paint(*expected, 10, 10, 20, 20, SWAPPED_BRICK);
    paint(*expected, 40, 10, 20, 20, HIDDEN);
    show("refused");
    accept(#code unload_render_texture(target));
    accept(#code unload_render_texture(empty));
    accept(#code unload_shader(textures));
    accept(#code unload_shader(without_color));
}

check_canceled_frames :: () {
    shaded := material_with(swap, BRICK);
    owner, error := begin_frame(BACKGROUND);
    check(!error, error);
    begin_view();
    accept(#code draw_mesh_instanced(quad, material_with(swap, HIDDEN), .[place(0, 0, 400, 200)]));
    end_view();
    accept(#code cancel_frame(owner));
    accept(#code begin_drawing());
    begin_view();
    draw_square(material_with(swap, HIDDEN), 0, 0, 400, 200);
    refuse("Frame discarded. Call end_mode_3d() before the frame ends.", #code end_drawing());
    start_frame();
    begin_view();
    draw_square(shaded, 10, 10, 20, 20);
    end_view();
    paint(*expected, 10, 10, 20, 20, SWAPPED_BRICK);
    show("after-canceled");
}

Lamp :: struct {
    enabled: bool;
    point: bool;
    position, target: Vector3;
    color: [3] float64;
}

Numbers :: [3] float64;

lit_color :: (place: Vector3, normal: Vector3, viewer: Vector3, tint: Numbers, ambient: float64, lamps: [] Lamp) -> Color {
    dot3 :: (a: Numbers, b: Numbers) -> float64 { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
    towards :: (from: Vector3, to: Vector3) -> Numbers {
        way := float64.[cast(float64) to.x - from.x, cast(float64) to.y - from.y, cast(float64) to.z - from.z];
        size := sqrt(dot3(way, way));
        return .[way[0] / size, way[1] / size, way[2] / size];
    }
    out := towards(.{}, normal);
    seen := towards(place, viewer);
    diffuse: Numbers;
    specular: float64;
    for lamp: lamps if lamp.enabled {
        light := towards(ifx lamp.point then place else lamp.target, lamp.position);
        strength := max(dot3(out, light), 0.0);
        for * diffuse it.* += lamp.color[it_index] * strength;
        if strength <= 0 continue;
        mirrored: Numbers;
        for * mirrored it.* = -light[it_index] + 2 * strength * out[it_index];
        specular += pow(max(0.0, dot3(seen, mirrored)), 16.0);
    }
    shown: [3] u8;
    for * shown {
        value := (tint[it_index] + specular) * diffuse[it_index] + ambient / 10 * tint[it_index];
        it.* = cast(u8) (clamp(pow(value, 1.0 / 2.2), 0.0, 1.0) * 255 + 0.5);
    }
    return .{shown[0], shown[1], shown[2], 255};
}

light_shader :: (viewer: Vector3, ambient: float32, lamps: [] Lamp) -> Shader {
    shader, error := load_shader("assets/shaders/lighting.vs", "assets/shaders/lighting.fs");
    check(!error, error);
    shader.locs[ShaderLocationIndex.VECTOR_VIEW] = location(shader, "viewPos");
    accept(#code set_shader_value(shader, shader.locs[ShaderLocationIndex.VECTOR_VIEW], viewer));
    set(shader, "ambient", Vector4.{ambient, ambient, ambient, 1});
    for lamps {
        name :: (field: string) -> string #expand { return tprint("lights[%].%", it_index, field); }
        set(shader, name("enabled"), cast(s32) it.enabled);
        set(shader, name("type"), cast(s32) it.point);
        set(shader, name("position"), it.position);
        set(shader, name("target"), it.target);
        set(shader, name("color"), Vector4.{xx it.color[0], xx it.color[1], xx it.color[2], 1});
    }
    return shader;
}

finish_picture :: (name: string) -> Image {
    accept(#code end_drawing());
    image, error := load_image_from_screen();
    check(!error, error);
    accept(#code export_image(image, tprint("%/%-%.png", output, round, name)));
    return image;
}

expect_near :: (image: Image, x: int, y: int, wanted: Color, tolerance: int, what: string) {
    found := get_image_color(image, xx x, xx y);
    check(same_color(image, x, y, wanted, tolerance), tprint("% at (%, %) is % instead of %", what, x, y, found, wanted));
}

check_light :: () {
    AMBIENT :: 0.5;
    TURN :: 0.7;
    RADIUS :: 40.0;
    viewer := at(200, 100, 0);
    lamps := Lamp.[
        .{true, true, at(60, 40, 40), .{}, .[0.4, 0.3, 0.1]},
        .{true, false, at(330, 0, 20), at(200, 100, 100), .[0.1, 0.2, 0.3]},
        .{false, true, at(200, 100, 50), .{}, .[1, 1, 1]},
        .{true, true, at(240, 190, -60), .{}, .[0.05, 0.3, 0.05]}
    ];
    shader := light_shader(viewer, AMBIENT, lamps);
    flat := square(normals = four_times(float32.[0, 0, 1]));
    ball, error := gen_mesh_sphere(RADIUS, 64, 64);
    check(!error, error);
    turned := matrix_multiply(matrix_multiply(matrix_scale(120, 120, 1), matrix_rotate_y(TURN)), matrix_translate(150, -160, FAR_AWAY - 100));
    center := at(320, 90, 100);
    start_frame();
    begin_view();
    accept(#code draw_mesh(flat, material_with(shader, .{255, 204, 153, 255}), place(20, 40, 110, 120)));
    accept(#code draw_mesh(flat, material_with(shader, .{153, 204, 255, 255}), turned));
    accept(#code draw_mesh(ball, material_with(shader, .{204, 255, 204, 255}), matrix_translate(center.x, center.y, center.z)));
    end_view();
    image := finish_picture("light");
    for x: int.[25, 60, 100, 125] for y: int.[45, 90, 155] {
        wanted := lit_color(at(x + 0.5, y + 0.5, 100), .{0, 0, 1}, viewer, .[1, 0.8, 0.6], AMBIENT, lamps);
        expect_near(image, x, y, wanted, 1, "light on a flat square");
    }
    for x: int.[155, 180, 235] for y: int.[45, 90, 155] {
        along := (x + 0.5 - 150) / cos(cast(float32) TURN);
        point := Vector3.{x + 0.5, -(y + 0.5), FAR_AWAY - 100 - along * sin(cast(float32) TURN)};
        wanted := lit_color(point, .{sin(cast(float32) TURN), 0, cos(cast(float32) TURN)}, viewer, .[0.6, 0.8, 1], AMBIENT, lamps);
        expect_near(image, x, y, wanted, 1, "light on a turned square");
    }
    for spot: ([2] int).[.[0, 0], .[-20, -20], .[25, 5], .[-10, 30], .[5, -35]] {
        dx, dy := spot[0] + 0.5, -(spot[1] + 0.5);
        out := Vector3.{dx, dy, sqrt(cast(float32) (RADIUS * RADIUS) - dx * dx - dy * dy)};
        wanted := lit_color(center + out, out, viewer, .[0.8, 1, 0.8], AMBIENT, lamps);
        expect_near(image, 320 + spot[0], 90 + spot[1], wanted, 3, "light on a ball");
    }
    unload_image(image);
    accept(#code unload_mesh(flat));
    accept(#code unload_mesh(ball));
    accept(#code unload_shader(shader));
}

made :: (action: Code) -> Mesh #expand {
    mesh, error := #insert action;
    check(!error, error);
    return mesh;
}

check_normals_point_outward :: () {
    hills, walls := gen_image_checked(6, 6, 2, 2, WHITE, BLACK), gen_image_checked(4, 4, 1, 1, WHITE, BLACK);
    meshes: [11] Mesh;
    meshes[0] = made(#code gen_mesh_cube(1.6, 1.2, 1.4));
    meshes[1] = made(#code gen_mesh_sphere(0.9, 16, 24));
    meshes[2] = made(#code gen_mesh_hemi_sphere(0.9, 16, 24));
    meshes[3] = made(#code gen_mesh_cylinder(0.8, 1, 24));
    meshes[4] = made(#code gen_mesh_cone(0.8, 1.2, 24));
    meshes[5] = made(#code gen_mesh_torus(0.4, 1.6, 16, 32));
    meshes[6] = made(#code gen_mesh_knot(0.4, 1, 24, 160));
    meshes[7] = made(#code gen_mesh_poly(6, 0.9));
    meshes[8] = made(#code gen_mesh_plane(1.6, 1.6, 2, 2));
    meshes[9] = made(#code gen_mesh_heightmap(hills, .{1.6, 0.5, 1.6}));
    meshes[10] = made(#code gen_mesh_cubicmap(walls, .{0.4, 0.6, 0.4}));
    shader, error := load_shader_from_memory(read_text("assets/shaders/lighting.vs"), OUTWARD);
    check(!error, error);
    set(shader, "viewer", Vector3.{0, 0, 1});
    HALF_TURN :: 3.14159265;
    SIDES :: Vector3.[.{0, 0, 0}, .{HALF_TURN / 2, 0, 0}, .{-HALF_TURN / 2, 0, 0}, .{0, HALF_TURN / 2, 0}, .{0, HALF_TURN, 0}, .{0.6, 0.5, 0.4}];
    STEP :: 36;
    ROW :: 32;
    start_frame();
    begin_view();
    for angles, row: SIDES for mesh, column: meshes {
        middle := at(xx (20 + STEP * column), xx (17 + ROW * row), 100);
        turned := matrix_multiply(matrix_scale(13, 13, 13), matrix_rotate_xyz(angles));
        accept(#code draw_mesh(mesh, material_with(shader), matrix_multiply(turned, matrix_translate(middle.x, middle.y, middle.z))));
    }
    end_view();
    image := finish_picture("outward");
    seen: [11] int;
    for y: 0..get_screen_height() - 1 for x: 0..get_screen_width() - 1 {
        color := get_image_color(image, xx x, xx y);
        if color == BACKGROUND continue;
        column := min((x - 2) / STEP, 10);
        check(color == PURE_GREEN, tprint("mesh % has a normal that points inward at (%, %)", column, x, y));
        seen[column] += 1;
    }
    for seen check(it > 400, tprint("mesh % shows only % pixels", it_index, it));
    unload_image(image);
    unload_image(hills);
    unload_image(walls);
    for meshes accept(#code unload_mesh(it));
    accept(#code unload_shader(shader));
}

read_text :: (path: string) -> string {
    text, error := load_file_text(path);
    check(!error, error);
    return text;
}

check_bones :: () {
    UPRIGHT :: Transform.{scale = .{1, 1, 1}, rotation = .{0, 0, 0, 1}};
    ROOT_HALF :: 0.70710678;
    indices, weights := four_times(u8.[0, 1, 0, 0]), four_times(float32.[0, 1, 0, 0]);
    sideways := four_times(float32.[1, 0, 0]);
    corners := CORNERS;
    bar := square(normals = sideways, bone_indices = indices, bone_weights = weights);
    bar.vertices = corners;
    bar.normals = sideways;
    bar.bone_indices = indices;
    bar.bone_weights = weights;
    bar.bone_count = 2;
    by_shader, by_program := shader_from(BONES, SHOW_SHADE), shader_from(SHOWN_NORMAL, SHOW_SHADE);
    model := model_of(.[bar], .[material_with(by_shader)]);
    rest, pose := Transform.[UPRIGHT, UPRIGHT], Transform.[UPRIGHT, UPRIGHT];
    bones := BoneInfo.[.{name = "still", parent = -1}, .{name = "moving", parent = 0}];
    matrices := Matrix.[matrix_identity(), matrix_identity()];
    model.skeleton = .{bones = bones, bind_pose = rest};
    model.current_pose = pose;
    model.bone_matrices = matrices;
    turned := Transform.[UPRIGHT, UPRIGHT];
    turned[1].rotation = .{0, 0, ROOT_HALF, ROOT_HALF};
    turned[1].translation = .{0, 1, 0};
    moved := Transform.[UPRIGHT, UPRIGHT];
    moved[1].translation = .{2, 0, 0};
    poses := ModelAnimPose.[turned, moved];
    animation := ModelAnimation.{name = "turn", bone_count = 2, keyframe_poses = poses};

    start_frame();
    begin_view();
    draw :: (model: Model, x: int) { accept(#code draw_model(model, at(xx x, 60, 100), 20)); }
    draw(model, 50);
    paint(*expected, 50, 40, 20, 20, PURE_RED);
    accept(#code update_model_animation(model, animation, 0));
    check(!model.meshes[0].anim_vertices.count, "update_model_animation moved the vertices of a mesh whose shader does it");
    draw(model, 100);
    paint(*expected, 80, 20, 20, 20, PURE_GREEN);
    accept(#code update_model_animation(model, animation, 1));
    draw(model, 110);
    paint(*expected, 150, 40, 20, 20, PURE_RED);
    model.materials[0].shader = by_program;
    accept(#code update_model_animation(model, animation, 0));
    check(model.meshes[0].anim_vertices.count == 12, "update_model_animation moves the vertices for other shaders");
    draw(model, 200);
    paint(*expected, 180, 20, 20, 20, PURE_GREEN);
    model.materials[0].shader = by_shader;
    accept(#code update_model_animation(model, animation, 0));
    draw(model, 250);
    paint(*expected, 230, 20, 20, 20, PURE_GREEN);
    end_view();
    show("bones");

    gone := solid_texture(HIDDEN);
    accept(#code unload_texture(gone));
    without_triangles := model.meshes[0];
    without_triangles.triangle_count = 0;
    other := shader_from(BONES, SHOW_SHADE);
    pair, nothing := model, model;
    pair.meshes = .[model.meshes[0], model.meshes[0]];
    pair.materials = .[material_with(by_shader), material_with(other)];
    pair.mesh_material = .[0, 1];
    nothing.meshes = .[without_triangles];
    nothing.mesh_material = .[0, 9];
    start_frame();
    begin_view();
    accept(#code update_model_animation(pair, animation, 0));
    draw(pair, 50);
    paint(*expected, 30, 20, 20, 20, PURE_GREEN);
    accept(#code update_model_animation(pair, animation, 1));
    pair.materials[1].maps[0].texture = gone;
    refuse("Provide a live texture. This one is already unloaded.", #code draw_model(pair, at(300, 60, 100), 20));
    accept(#code draw_mesh(pair.meshes[0], pair.materials[0], place(100, 40, 20, 20)));
    paint(*expected, 80, 20, 20, 20, PURE_GREEN);
    draw(nothing, 100);
    pair.materials[1].maps[0].texture = .{};
    draw(pair, 150);
    paint(*expected, 190, 40, 20, 20, PURE_RED);
    accept(#code draw_mesh(pair.meshes[0], pair.materials[0], place(220, 40, 20, 20)));
    paint(*expected, 260, 40, 20, 20, PURE_RED);
    accept(#code draw_mesh(pair.meshes[1], pair.materials[1], place(290, 40, 20, 20)));
    paint(*expected, 330, 40, 20, 20, PURE_RED);
    end_view();
    show("bones-after-a-refused-model");
    accept(#code unload_mesh(model.meshes[0]));
    accept(#code unload_shader(other));
    accept(#code unload_shader(by_shader));
    accept(#code unload_shader(by_program));
}

check_all :: (name: string) {
    round = name;
    quad = square(texcoords = float32.[0, 1, 1, 1, 1, 0, 0, 0]);
    swap = shader_from("", SWAP);
    check_updates_after_release();
    check_inputs();
    check_tangents_after_the_upload();
    check_matrices();
    check_colors_and_maps();
    check_elements_of_lists();
    check_shader_mode_and_material();
    check_releases_while_draws_wait();
    check_copies();
    check_neighboring_draws();
    check_filters_of_one_texture();
    check_numbers_of_vertices();
    check_models();
    check_refused_draws();
    check_canceled_frames();
    check_light();
    check_normals_point_outward();
    check_bones();
    accept(#code unload_shader(swap));
    accept(#code unload_mesh(quad));
    reset_temporary_storage();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: mesh_shaders.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("first");
    accept(#code set_window_size(420, 240));
    poll_input_events();
    check(get_screen_width() == 420 && get_screen_height() == 240, "the window did not take the new size");
    check_all("resized");
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("reopened");
    close_window();
    print("PASS shaders on meshes\n");
}
