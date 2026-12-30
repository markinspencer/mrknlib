Scene :: enum { empty; sprites; textures; shapes; text; single; instances; lit; animated; target; atlas; }

Work :: struct {
    scene: Scene;
    count: int;
}

SCENES :: Work.[
    .{.empty, 0},
    .{.sprites, 500}, .{.sprites, 20000},
    .{.textures, 500}, .{.textures, 8000},
    .{.shapes, 500}, .{.shapes, 30000},
    .{.text, 12}, .{.text, 800},
    .{.single, 100}, .{.single, 1500},
    .{.instances, 100}, .{.instances, 64000},
    .{.lit, 100}, .{.lit, 1500},
    .{.animated, 1}, .{.animated, 96},
    .{.target, 500}, .{.target, 20000},
    .{.atlas, 20000}
];

WIDTH :: 1280;
HEIGHT :: 720;
TITLE :: "Speed beside raylib";
BACKGROUND :: Color.{17, 24, 39, 255};
INK :: Color.{255, 203, 0, 255};
LABEL :: "Score 01234   Lives 3   Level 8";
ACTOR :: "assets/models/guy/guy.iqm";
TILT :: 0.6;
MOTION :: "assets/models/guy/guyanim.iqm";

INSTANCE_VERTEX :: #string GLSL
#version 330
in vec3 vertexPosition;
in mat4 instanceTransform;
uniform mat4 mvp;
void main() {
    gl_Position = mvp * instanceTransform * vec4(vertexPosition, 1.0);
}
GLSL

INSTANCE_FRAGMENT :: #string GLSL
#version 330
out vec4 finalColor;
void main() {
    finalColor = vec4(1.0, 1.0, 1.0, 1.0);
}
GLSL

LIT_VERTEX :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
uniform mat4 mvp;
out vec3 normal;
void main() {
    gl_Position = mvp * vec4(vertexPosition, 1.0);
    normal = vertexNormal;
}
GLSL

LIT_FRAGMENT :: #string GLSL
#version 330
in vec3 normal;
out vec4 finalColor;
void main() {
    float diffuse = max(0.0, dot(normalize(normal), normalize(vec3(1.0, 3.0, 2.0))));
    finalColor = vec4(vec3(0.25, 0.75, 1.0) * (0.2 + 0.8 * diffuse), 1.0);
}
GLSL

textures: [16] Texture2D;
sheet: Texture2D;
target: RenderTexture2D;
cube, lamp: Model;
actors: [96] Model;
copies: [64000] Matrix;
instances: Material;

prepare :: () {
    for *texture, i: textures {
        tint := Color.{xx (72 + i * 11), xx (220 - i * 9), 208, 255};
        texture.* = checks(tint);
    }
    sheet = checks(.{72, 128, 208, 255}, 64, 5);
    prepare_models();
    for *copy, i: copies {
        x, y := center(i);
        #if RAY {
            copy.* = .{m0 = 1, m5 = 1, m10 = 1, m15 = 1, m12 = x, m13 = y};
        } else copy.* = matrix_translate(x, y, 0);
    }
}

center :: (i: int) -> float32, float32 {
    slot := (i * 1601) % copies.count;
    return xx ((slot % 320) * 4 - 638), xx ((slot / 320) * 3 - 298);
}

draw_atlas :: (count: int) {
    camera := Camera2D.{offset = .{4, 6}, zoom = 2};
    #if RAY BeginMode2D(camera);
    else accept(#code begin_mode_2d(camera));
    for i: 0..count - 1 {
        part := Rectangle.{xx ((i % 4) * 16), xx (((i / 4) % 4) * 16), 16, 16};
        x := (i * 37) % (WIDTH / 2 - 20);
        y := (i * 107) % (HEIGHT / 2 - 22);
        #if RAY DrawTextureRec(sheet, part, .{xx x, xx y}, WHITE);
        else accept(#code draw_texture(sheet, part, .{xx x, xx y}, WHITE));
    }
    #if RAY EndMode2D();
    else accept(#code end_mode_2d());
}

draw_2d :: (work: Work) {
    if work.scene == .target {
        #if RAY {
            BeginTextureMode(target);
            ClearBackground(BACKGROUND);
        } else {
            accept(#code begin_texture_mode(target));
            accept(#code clear_background(BACKGROUND));
        }
    }
    mask := ifx work.scene == .textures then 15 else 0;
    for i: 0..work.count - 1 {
        x := cast(s32) ((i * 37) % (WIDTH - 16));
        y := cast(s32) ((i * 107) % (HEIGHT - 16));
        if work.scene == .text {
            x = xx ((i % 6) * 210 + 4);
            y = xx (((i / 6) * 13) % (HEIGHT - 12));
            #if RAY DrawText(LABEL, x, y, 10, INK);
            else accept(#code draw_text(LABEL, x, y, 10, INK));
        } else if work.scene == .shapes {
            #if RAY DrawRectangle(x, y, 11, 7, INK);
            else accept(#code draw_rectangle(x, y, 11, 7, INK));
        } else {
            #if RAY DrawTexture(textures[i & mask], x, y, WHITE);
            else accept(#code draw_texture(textures[i & mask], x, y, WHITE));
        }
    }
    if work.scene == .target {
        #if RAY {
            EndTextureMode();
            DrawTextureRec(target.texture, .{0, 0, WIDTH, -HEIGHT}, .{}, WHITE);
        } else {
            accept(#code end_texture_mode());
            accept(#code draw_texture(target.texture, 0, 0));
        }
    }
}

draw_3d :: (work: Work, frame: int) {
    camera := Camera3D.{position = .{0, 0, 800}, up = .{0, 1, 0}, fovy = HEIGHT};
    #if RAY camera.projection = CAMERA_ORTHOGRAPHIC;
    else camera.projection = .ORTHOGRAPHIC;
    if work.scene == .animated {
        camera.position = .{0, 0, 60};
        camera.fovy = 96;
        for i: 0..work.count - 1 {
            pose := cast(float32) ((frame + 3 * i) % 30);
            #if RAY UpdateModelAnimation(actors[i], motion[0], pose);
            else accept(#code update_model_animation(actors[i], motion[0], pose));
        }
    }
    #if RAY BeginMode3D(camera);
    else accept(#code begin_mode_3d(camera));
    if work.scene == .instances {
        #if RAY DrawMeshInstanced(cube.meshes[0], instances, copies.data, xx work.count);
        else accept(#code draw_mesh_instanced(cube.meshes[0], instances, .{work.count, copies.data}));
    } else for i: 0..work.count - 1 {
        if work.scene == .single {
            #if RAY DrawMesh(cube.meshes[0], cube.materials[0], copies[i]);
            else accept(#code draw_mesh(cube.meshes[0], cube.materials[0], copies[i]));
        } else if work.scene == .lit {
            position := Vector3.{xx ((i % 60) * 21 - 620), xx ((i / 60) * 21 - 330), 0};
            #if RAY DrawModel(lamp, position, 1, WHITE);
            else accept(#code draw_model(lamp, position, 1, WHITE));
        } else {
            position := Vector3.{xx ((i % 16) * 10 - 75), xx ((i / 16) * 15 - 44), 0};
            #if RAY DrawModel(actors[i], position, 1, WHITE);
            else accept(#code draw_model(actors[i], position, 1, WHITE));
        }
    }
    #if RAY EndMode3D();
    else accept(#code end_mode_3d());
}

draw :: (work: Work, frame: int) {
    #if RAY {
        BeginDrawing();
        #if GPU begin_gpu_frame(frame);
        ClearBackground(BACKGROUND);
    } else {
        accept(#code begin_drawing());
        accept(#code clear_background(BACKGROUND));
    }
    if work.scene == {
        case .single; #through;
        case .instances; #through;
        case .lit; #through;
        case .animated; draw_3d(work, frame);
        case .atlas; draw_atlas(work.count);
        case .empty;
        case; draw_2d(work);
    }
}
