#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "mesh_shared.jai";

Vec2 :: mrknlib.Vector2;
Vec3 :: mrknlib.Vector3;
RGB :: [3] u8;

WALL   :: Vec2.{0.03125, 0.3125};
SHADOW :: Vec2.{0.03125, 0.1875};
ROOF   :: Vec2.{0.03125, 0.0625};
BASE   :: Vec2.{0.03125, 0.9375};

VERTICES :: Mesh_Vertex.[
    .{.{-1.5,  -1, 1}, .{0, 1}}, .{.{ 1.5,  -1, 1}, .{1, 1}},
    .{.{ 1.5, 0.5, 1}, .{1, 0}}, .{.{-1.5, 0.5, 1}, .{0, 0}},

    .{.{-1.5, 0.5, 1}, WALL}, .{.{1.5, 0.5, 1}, WALL}, .{.{-0.5, 1.5, 1}, WALL},

    .{.{ 1.5,  -1, -1}, SHADOW}, .{.{-1.5,  -1, -1}, SHADOW},
    .{.{-1.5, 0.5, -1}, SHADOW}, .{.{ 1.5, 0.5, -1}, SHADOW},
    .{.{-0.5, 1.5, -1}, SHADOW},
    .{.{ 1.5,  -1,  1}, SHADOW}, .{.{ 1.5, 0.5,  1}, SHADOW},
    .{.{-1.5,  -1,  1}, SHADOW}, .{.{-1.5, 0.5,  1}, SHADOW},

    .{.{ 1.5, 0.5,  1}, ROOF}, .{.{ 1.5, 0.5, -1}, ROOF},
    .{.{-0.5, 1.5, -1}, ROOF}, .{.{-0.5, 1.5,  1}, ROOF},
    .{.{-1.5, 0.5, -1}, ROOF}, .{.{-1.5, 0.5,  1}, ROOF},

    .{.{-1.5, -1,  1}, BASE}, .{.{-1.5, -1, -1}, BASE},
    .{.{ 1.5, -1, -1}, BASE}, .{.{ 1.5, -1,  1}, BASE}
];

INDICES :: u32.[
     0,  1,  2,   0,  2,  3,   4,  5,  6,
     7,  8,  9,   7,  9, 10,  10,  9, 11,
    12,  7, 10,  12, 10, 13,   8, 14, 15,   8, 15,  9,
    16, 17, 18,  16, 18, 19,  19, 18, 20,  19, 20, 21,
    22, 23, 24,  22, 24, 25
];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

same :: (a: Vec3, b: Vec3) -> bool {
    return a.x == b.x && a.y == b.y && a.z == b.z;
}

empty :: (model: mrknlib.Obj_Model) -> bool {
    using model.mesh;
    return !vertex_count && !triangle_count && !vertices.data && !texcoords.data && !indices.data &&
           same(model.min, .{}) && same(model.max, .{});
}

reject :: (path: string, line: string, cause: string) {
    model, error := mrknlib.load_obj(path);
    check(empty(model) && contains(error, line) && contains(error, cause), tprint("reject % (%)", path, error));
    print("Rejected %\n", error);
}

load_cabin :: () -> mrknlib.Mesh {
    push_allocator(temp);
    model, error := mrknlib.load_obj("assets/models/cabin.obj");
    check(!error, error);
    reset_temporary_storage();
    bytes := context.temporary_storage.size;
    memset(talloc(bytes), 0, bytes);
    reset_temporary_storage();
    print("Reused % temporary bytes after load\n", bytes);
    check(same(model.min, .{-1.5, -1, -1}) && same(model.max, .{1.5, 1.5, 1}),
          tprint("bounds % to %", model.min, model.max));
    mesh := model.mesh;
    check(mesh.vertex_count == VERTICES.count && mesh.vertices.count == 3 * VERTICES.count &&
          mesh.texcoords.count == 2 * VERTICES.count && mesh.triangle_count == INDICES.count / 3 && mesh.indices.count == INDICES.count,
          tprint("got % vertices and % indices", mesh.vertex_count, mesh.indices.count));
    for ref, i: VERTICES {
        position := Vec3.{mesh.vertices[3 * i], mesh.vertices[3 * i + 1], mesh.vertices[3 * i + 2]};
        check(same(position, ref.position) && mesh.texcoords[2 * i] == ref.uv.x && mesh.texcoords[2 * i + 1] == ref.uv.y,
              tprint("vertex % expected %, got %", i, ref, position));
    }
    for index, i: mesh.indices {
        check(index == INDICES[i], tprint("index % expected %, got %", i, INDICES[i], index));
    }
    print("% vertices, % indices, bounds % to % matched\n",
          mesh.vertex_count, mesh.indices.count, model.min, model.max);

    uploaded, upload_error := mrknlib.upload_mesh(*mesh, false);
    mrknlib.release_model(*model);
    check(empty(model), "clear released model");
    check(uploaded && mesh.id && !upload_error, upload_error);
    return mesh;
}

BACKGROUND :: u8.[17, 24, 39];

inside_wall :: (x: s64, y: s64) -> bool {
    return 160 <= x && x < 352 && 160 <= y && y < 256;
}

front :: (x: s64, y: s64) -> RGB {
    if y < 160 && x + y >= 319 && x <= 2*y + 32 return .[252, 176, 64];
    if !inside_wall(x, y) return BACKGROUND;
    colors :: RGB.[
        .[240, 48, 48],   .[48, 208, 112],
        .[252, 176, 64],  .[24, 199, 211],
        .[169, 96, 224],  .[252, 216, 72],
        .[72, 128, 240],  .[224, 88, 160]
    ];
    return colors[2*((y - 160)/24) + (x - 160)/96];
}

back :: (x: s64, y: s64) -> RGB {
    if inside_wall(x, y) || (y < 160 && x + 2*y >= 479 && x < y + 192) return .[240, 48, 48];
    return BACKGROUND;
}

present :: (title: string, file: string, mesh: mrknlib.Mesh, texture: mrknlib.Texture2D,
            z: float32, expected: (x: s64, y: s64) -> RGB) {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255});
    check(owner.status == .READY && !error, error);
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(.{position = .{0, 0, z}, fovy = 90});
    check(ok && !error, error);
    ok, error = mrknlib.draw_mesh(mesh, showing(texture), mrknlib.matrix_identity());
    check(ok && !error, error);
    ok, error = mrknlib.end_mode_3d();
    check(ok && !error, error);
    check(mrknlib.unload_mesh(mesh), "release queued mesh");
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, error);
    check(mrknlib.frame_stats().native_draws == 1, "one indexed draw");
    check(capture.check_image(title, file, 512, 384, expected), file);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: model-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib model checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(512, 384, title);
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(0.1, 1000), "set clip planes");
    print("ready %\n", title);

    direct, mesh_error := mesh_from(VERTICES, INDICES);
    check(direct.id && !mesh_error, mesh_error);
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());

    loaded := load_cabin();
    reject("verification/fixtures/bad-index.obj", "line 7", "UV index");
    reject("verification/fixtures/quad.obj", "line 6", "triangular");
    reloaded := load_cabin();

    texture, texture_error := mrknlib.load_texture_from_image(.{data = u8.[
        240, 48, 48, 255,   48, 208, 112, 255,
        252, 176, 64, 255,  24, 199, 211, 255,
        169, 96, 224, 255,  252, 216, 72, 255,
        72, 128, 240, 255,  224, 88, 160, 255
    ], width = 2, height = 4});
    check(texture.id && !texture_error, texture_error);
    present(title, tprint("%/direct.bmp", args[1]), direct, texture, 4, front);
    present(title, tprint("%/back.bmp", args[1]), loaded, texture, -4, back);
    present(title, tprint("%/loaded.bmp", args[1]), reloaded, texture, 4, front);
    check(mrknlib.unload_texture(texture), "release texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS % OBJ model\n", renderer_protocol_backend(DRAWING_RENDERER));
}
