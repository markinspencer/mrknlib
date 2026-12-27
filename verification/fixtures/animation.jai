#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";

TITLE :: "mrknlib animations";
WIDTH :: 400;
HEIGHT :: 200;
VULKAN :: #run DRAWING_RENDERER != .D3D12;
SCALE :: 10;
HALF_ROOT :: 0.70710678;
QUARTER_TURN :: Quaternion.{0, 0, HALF_ROOT, HALF_ROOT};
REST :: Transform.{scale = .{1, 1, 1}, rotation = .{0, 0, 0, 1}};

LOWER_COLOR :: Color.{204, 51, 51, 255};
UPPER_COLOR :: Color.{51, 204, 102, 255};
STILL_COLOR :: Color.{51, 102, 204, 255};

Vertex :: struct {
    place: Vector3;
    normal := Vector3.{0, 0, 1};
    bones: [4] u8;
    weights: [4] float32;
}

Part :: enum {
    LOWER;
    UPPER;
    STILL;
}

HALF_AND_HALF :: 4;
WITHOUT_WEIGHT :: 5;
QUARTER_AND_QUARTER :: 6;
UNUSED_BONE_200 :: 7;

LOWER_VERTICES :: Vertex.[
    .{place = .{0, 0, 0}, bones = .[0, 0, 0, 0], weights = .[1, 0, 0, 0]},
    .{place = .{1, 0, 0}, bones = .[0, 0, 0, 0], weights = .[1, 0, 0, 0]},
    .{place = .{1, 1, 0}, bones = .[0, 0, 0, 0], weights = .[1, 0, 0, 0]},
    .{place = .{0, 1, 0}, bones = .[0, 0, 0, 0], weights = .[1, 0, 0, 0]}
];
UPPER_VERTICES :: Vertex.[
    .{place = .{0, 1, 0}, bones = .[1, 0, 0, 0], weights = .[1, 0, 0, 0]},
    .{place = .{1, 1, 0}, bones = .[0, 1, 0, 0], weights = .[0, 1, 0, 0]},
    .{place = .{1, 4, 0}, bones = .[0, 0, 1, 0], weights = .[0, 0, 1, 0]},
    .{place = .{0, 4, 0}, bones = .[0, 0, 0, 1], weights = .[0, 0, 0, 1], normal = .{HALF_ROOT, HALF_ROOT, 0}},
    .{place = .{1, 1, 0}, bones = .[0, 1, 0, 0], weights = .[0.5, 0.5, 0, 0], normal = .{1, 0, 0}},
    .{place = .{5, 6, 7}, bones = .[1, 1, 1, 1], weights = .[0, 0, 0, 0], normal = .{0, 1, 0}},
    .{place = .{1, 1, 0}, bones = .[0, 1, 0, 0], weights = .[0.25, 0.25, 0, 0], normal = .{1, 0, 0}},
    .{place = .{0, 4, 0}, bones = .[200, 1, 0, 0], weights = .[0, 1, 0, 0]}
];
STILL_CORNERS :: Vector3.[.{2, 0, 0}, .{3, 0, 0}, .{3, 1, 0}, .{2, 1, 0}];
SQUARE :: u32.[0, 1, 2, 0, 2, 3];

keep :: (values: [] $T) -> [] T {
    return array_copy(values,, temp);
}

numbers_of :: (values: [] Vector3) -> [] float32 {
    return .{3 * values.count, xx values.data};
}

skinned :: (vertices: [] Vertex) -> Mesh {
    places := NewArray(vertices.count, Vector3, allocator = temp);
    normals := NewArray(vertices.count, Vector3, allocator = temp);
    bones := NewArray(4 * vertices.count, u8, allocator = temp);
    weights := NewArray(4 * vertices.count, float32, allocator = temp);
    for vertex, i: vertices {
        places[i], normals[i] = vertex.place, vertex.normal;
        for vertex.bones bones[4 * i + it_index] = it;
        for vertex.weights weights[4 * i + it_index] = it;
    }
    return .{
        vertex_count = vertices.count, triangle_count = 2, indices = keep(SQUARE),
        vertices = numbers_of(places), normals = numbers_of(normals), bone_count = 2, bone_indices = bones, bone_weights = weights
    };
}

plain :: (color: Color) -> Material {
    maps := NewArray(1, MaterialMap, allocator = temp);
    maps[0].color = color;
    return .{maps = maps};
}

at_place :: (translation: Vector3, rotation := Quaternion.{0, 0, 0, 1}, scale := Vector3.{1, 1, 1}) -> Transform {
    return .{translation, rotation, scale};
}

JOINT :: Vector3.{0, 1, 0};
BIND_POSE :: Transform.[.{.{0, 0, 0}, .{0, 0, 0, 1}, .{1, 1, 1}}, .{JOINT, .{0, 0, 0, 1}, .{1, 1, 1}}];

new_bar :: () -> Model {
    meshes := Mesh.[
        skinned(LOWER_VERTICES),
        skinned(UPPER_VERTICES),
        .{vertex_count = 4, triangle_count = 2, vertices = numbers_of(keep(STILL_CORNERS)), indices = keep(SQUARE)}
    ];
    for * meshes accept(#code upload_mesh(it, false));
    return .{
        meshes = keep(meshes),
        materials = keep(Material.[plain(LOWER_COLOR), plain(UPPER_COLOR), plain(STILL_COLOR)]),
        mesh_material = keep(s64.[0, 1, 2]),
        skeleton = .{bones = keep(BoneInfo.[.{name = "lower", parent = -1}, .{name = "upper", parent = 0}]), bind_pose = keep(BIND_POSE)},
        current_pose = keep(BIND_POSE),
        bone_matrices = keep(Matrix.[matrix_identity(), matrix_identity()])
    };
}

unload_bar :: (bar: Model) {
    for bar.meshes accept(#code unload_mesh(it));
}

animation :: (frames: .. [2] Transform) -> ModelAnimation {
    poses := NewArray(frames.count, ModelAnimPose, allocator = temp);
    for * poses it.* = keep(frames[it_index]);
    return .{name = "bend", bone_count = 2, keyframe_poses = poses};
}

upper_only :: (upper: Transform) -> [2] Transform {
    return .[at_place(.{0, 0, 0}), upper];
}

vector_at :: (numbers: [] float32, index: int) -> Vector3 {
    return .{numbers[3 * index], numbers[3 * index + 1], numbers[3 * index + 2]};
}

near :: (a: Vector3, b: Vector3) -> bool {
    return distance(a, b) < 0.00001;
}

expect_place :: (bar: Model, part: Part, vertex: int, wanted: Vector3) {
    found := vector_at(bar.meshes[part].anim_vertices, vertex);
    check(near(found, wanted), tprint("vertex % of % is at % instead of %", vertex, part, found, wanted));
}

expect_normal :: (bar: Model, part: Part, vertex: int, wanted: Vector3) {
    found := vector_at(bar.meshes[part].anim_normals, vertex);
    check(near(found, wanted), tprint("normal % of % is % instead of %", vertex, part, found, wanted));
}

check_bent_bar :: (bar: Model) {
    bend := animation(BIND_POSE, upper_only(at_place(JOINT, QUARTER_TURN)));
    accept(#code update_model_animation(bar, bend, 1));
    for vertex, i: LOWER_VERTICES expect_place(bar, .LOWER, i, vertex.place);
    expect_place(bar, .UPPER, 0, .{0, 1, 0});
    expect_place(bar, .UPPER, 1, .{0, 2, 0});
    expect_place(bar, .UPPER, 2, .{-3, 2, 0});
    expect_place(bar, .UPPER, 3, .{-3, 1, 0});
    expect_place(bar, .UPPER, HALF_AND_HALF, .{0.5, 1.5, 0});
    expect_place(bar, .UPPER, QUARTER_AND_QUARTER, .{0.5, 1.5, 0});
    expect_place(bar, .UPPER, WITHOUT_WEIGHT, .{5, 6, 7});
    expect_place(bar, .UPPER, UNUSED_BONE_200, .{-3, 1, 0});
    expect_normal(bar, .UPPER, 0, .{0, 0, 1});
    expect_normal(bar, .UPPER, 3, .{-HALF_ROOT, HALF_ROOT, 0});
    expect_normal(bar, .UPPER, HALF_AND_HALF, .{HALF_ROOT, HALF_ROOT, 0});
    expect_normal(bar, .UPPER, WITHOUT_WEIGHT, .{0, 1, 0});
    check(!bar.meshes[Part.STILL].anim_vertices && !bar.meshes[Part.STILL].anim_normals, "a mesh without bones stays as it is");

    check(near(bar.current_pose[1].translation, JOINT) && abs(bar.current_pose[1].rotation.z - HALF_ROOT) < 0.00001, "the pose of the upper bone");
    check(near(vector3_transform(.{0, 4, 0}, bar.bone_matrices[1]), .{-3, 1, 0}), "the matrix of the upper bone");
    check(near(vector3_transform(.{0, 4, 0}, bar.bone_matrices[0]), .{0, 4, 0}), "the matrix of the lower bone");
}

check_scaled_bones :: (bar: Model) {
    stretched := animation(upper_only(at_place(JOINT, scale = .{2, 1, 1})), upper_only(at_place(JOINT, QUARTER_TURN, .{2, 1, 1})), upper_only(at_place(.{0, 2, 0}, scale = .{0, 0, 0})));
    accept(#code update_model_animation(bar, stretched, 0));
    expect_place(bar, .UPPER, 2, .{2, 4, 0});
    expect_normal(bar, .UPPER, 3, .{0.4472136, 0.8944272, 0});
    accept(#code update_model_animation(bar, stretched, 1));
    expect_place(bar, .UPPER, 2, .{-3, 3, 0});
    expect_normal(bar, .UPPER, 3, .{-0.8944272, 0.4472136, 0});
    accept(#code update_model_animation(bar, stretched, 2));
    expect_place(bar, .UPPER, 2, .{0, 2, 0});
    expect_normal(bar, .UPPER, 3, .{HALF_ROOT, HALF_ROOT, 0});

    bar.skeleton.bind_pose[1] = at_place(.{1, 2, 0}, QUARTER_TURN, .{2, 2, 2});
    accept(#code update_model_animation(bar, animation(upper_only(at_place(.{10, 0, 0}))), 0));
    expect_place(bar, .UPPER, 2, .{11, 0, 0});
    expect_place(bar, .UPPER, 1, .{9.5, 0, 0});
    bar.skeleton.bind_pose[1] = at_place(JOINT);
}

check_frames :: (bar: Model) {
    TIP :: 3;
    moved_to :: (x: float32) -> [2] Transform {
        return upper_only(at_place(.{x, 1, 0}));
    }
    walk := animation(moved_to(0), moved_to(10), moved_to(40));
    Case :: struct { frame, x: float32; }
    for Case.[.{0, 0}, .{1, 10}, .{0.25, 2.5}, .{1.5, 25}, .{2, 40}, .{2.5, 20}, .{2.75, 10}, .{3, 0}, .{4.5, 25}, .{302, 40},
              .{-1, 40}, .{-0.5, 20}, .{-2, 10}, .{-3, 0}, .{-301, 40}] {
        accept(#code update_model_animation(bar, walk, it.frame));
        expect_place(bar, .UPPER, TIP, .{it.x, 4, 0});
    }
    accept(#code update_model_animation(bar, walk, -1.0e-30));
    expect_place(bar, .UPPER, TIP, .{0, 4, 0});
    accept(#code update_model_animation(bar, animation(moved_to(7)), 5.5));
    expect_place(bar, .UPPER, TIP, .{7, 4, 0});

    turn := animation(BIND_POSE, upper_only(at_place(JOINT, QUARTER_TURN, .{1, 3, 1})));
    accept(#code update_model_animation(bar, turn, 0.5));
    SIX_ROOT_HALVES :: 6 * HALF_ROOT;
    expect_place(bar, .UPPER, TIP, .{-SIX_ROOT_HALVES, 1 + SIX_ROOT_HALVES, 0});

    rise := animation(upper_only(at_place(.{0, 11, 0})), upper_only(at_place(.{0, 21, 0})));
    for Case.[.{0, 10}, .{0.5, 5}, .{1, 0}] {
        accept(#code update_model_animation(bar, walk, 1, rise, 0.5, it.frame));
        expect_place(bar, .UPPER, TIP, .{it.x, 4 + 15 * it.frame, 0});
    }
    accept(#code update_model_animation(bar, animation(BIND_POSE), 0, turn, 1, 0.5));
    expect_place(bar, .UPPER, TIP, .{-SIX_ROOT_HALVES, 1 + SIX_ROOT_HALVES, 0});
}

draw_bar :: (bar: Model, x: int, y: int) {
    accept(#code draw_model(bar, at(xx x, xx y, FAR_AWAY), SCALE));
}

paint_units :: (x: int, y: int, left: int, bottom: int, width: int, height: int, color: Color) {
    paint(*expected, x + left * SCALE, y - (bottom + height) * SCALE, width * SCALE, height * SCALE, color);
}

check_moments_in_one_frame :: (bar: Model) {
    bend := animation(BIND_POSE, upper_only(at_place(JOINT, QUARTER_TURN)), upper_only(at_place(.{0, 2, 0}, scale = .{1, 2, 1})));
    paint_lower_and_still :: (x: int, y: int) {
        paint_units(x, y, 0, 0, 1, 1, LOWER_COLOR);
        paint_units(x, y, 2, 0, 1, 1, STILL_COLOR);
    }
    copy := bar;
    start_frame();
    begin_view();
    accept(#code update_model_animation(bar, bend, 0));
    draw_bar(bar, 50, 100);
    accept(#code update_model_animation(copy, bend, 1));
    draw_bar(bar, 150, 100);
    accept(#code update_model_animation(bar, bend, 2));
    draw_bar(copy, 250, 100);
    accept(#code update_model_animation(bar, bend, 1));
    draw_bar(bar, 350, 100);
    end_view();
    for int.[50, 150, 250, 350] paint_lower_and_still(it, 100);
    paint_units(50, 100, 0, 1, 1, 3, UPPER_COLOR);
    paint_units(150, 100, -3, 1, 3, 1, UPPER_COLOR);
    paint_units(250, 100, 0, 2, 1, 6, UPPER_COLOR);
    paint_units(350, 100, -3, 1, 3, 1, UPPER_COLOR);
    show("moments-in-one-frame");

    start_frame();
    begin_view();
    draw_bar(copy, 200, 150);
    end_view();
    paint_lower_and_still(200, 150);
    paint_units(200, 150, -3, 1, 3, 1, UPPER_COLOR);
    show("the-last-moment-stays");
}

check_refused_first_update :: (bar: Model) {
    far := animation(upper_only(at_place(.{1.0e38, 0, 0}, scale = .{1.0e38, 1.0e38, 1.0e38})));
    refuse("meshes[1]: The animation moves a vertex to a place that is not a finite number.", #code update_model_animation(bar, far, 0));
    for bar.meshes check(!it.anim_vertices && !it.anim_normals, "a refused first update leaves the arrays empty");
}

check_valid_animations :: (bar: Model) {
    unplayed := animation(BIND_POSE);
    check(is_model_animation_valid(bar, unplayed), "two bones fit two bones");
    check(is_model_animation_valid(bar, .{bone_count = 2}), "an animation without frames fits");
    check(!is_model_animation_valid(bar, .{bone_count = 3}), "three bones do not fit two bones");
    plain_model := Model.{skeleton = .{bones = bar.skeleton.bones}};
    check(is_model_animation_valid(plain_model, unplayed), "a model that only has bones fits");
    check(!is_model_animation_valid(.{}, unplayed), "a model without bones does not fit two bones");

    guys, error := load_model_animations("assets/models/guy/guyanim.iqm");
    check(!error, error);
    guy := Model.{skeleton = .{bones = NewArray(guys[0].bone_count, BoneInfo, allocator = temp)}};
    jump := guys[0];
    check(is_model_animation_valid(guy, jump), "a loaded animation fits");
    accept(#code unload_model_animations(guys));
    check(!is_model_animation_valid(guy, jump), "an unloaded animation does not fit");
}

check_refused_updates :: (bar: Model) {
    tip :: (bar: Model) -> Vector3 {
        return vector_at(bar.meshes[Part.UPPER].anim_vertices, 3);
    }
    bend := animation(BIND_POSE, upper_only(at_place(JOINT, QUARTER_TURN)));
    accept(#code update_model_animation(bar, bend, 1));

    FINITE :: "The frame must be a finite number.";
    for float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
        refuse(FINITE, #code update_model_animation(bar, bend, it));
        refuse(FINITE, #code update_model_animation(bar, bend, 0, bend, it, 0));
    }
    for float32.[-0.01, 1.01, FLOAT32_NAN] refuse("The blend must be a number from 0 to 1.", #code update_model_animation(bar, bend, 0, bend, 0, it));

    without_bones := bar;
    without_bones.skeleton = .{};
    refuse("This model has no bones.", #code update_model_animation(without_bones, bend, 0));

    empty := ModelAnimation.{bone_count = 2};
    refuse("The animation has no frames.", #code update_model_animation(bar, empty, 0));

    three := bend;
    three.bone_count = 3;
    refuse("The animation is for 3 bones, but the model has 2.", #code update_model_animation(bar, three, 0));
    refuse("The animation is for 3 bones, but the model has 2.", #code update_model_animation(bar, bend, 0, three, 0, 0.5));

    short := animation(BIND_POSE, BIND_POSE);
    short.keyframe_poses[1].count = 1;
    refuse("Frame 1 of the animation has 1 bones instead of 2.", #code update_model_animation(bar, short, 0));

    for 0..2 {
        broken := bar;
        if it == 0 broken.skeleton.bind_pose.count = 1;
        if it == 1 broken.current_pose.count = 1;
        if it == 2 broken.bone_matrices.count = 1;
        refuse("Model.skeleton.bind_pose, Model.current_pose and Model.bone_matrices need one entry for each bone.", #code update_model_animation(broken, bend, 0));
    }

    far := animation(upper_only(at_place(.{1.0e38, 0, 0}, scale = .{1.0e38, 1.0e38, 1.0e38})));
    refuse("meshes[1]: The animation moves a vertex to a place that is not a finite number.", #code update_model_animation(bar, far, 0));

    check_refused_meshes(bar, bend);
    check(near(tip(bar), .{-3, 1, 0}) && near(vector3_transform(.{0, 4, 0}, bar.bone_matrices[1]), .{-3, 1, 0}), "a refused update changes nothing");
}

check_refused_meshes :: (bar: Model, bend: ModelAnimation) {
    refuse_mesh :: (bar: Model, bend: ModelAnimation, reason: string, change: Code) #expand {
        broken := bar;
        broken.meshes = keep(bar.meshes);
        mesh := *broken.meshes[1];
        #insert,scope() change;
        refuse(tprint("meshes[1]: %", reason), #code update_model_animation(broken, bend, 0));
    }
    BONES :: "Mesh.bone_indices and Mesh.bone_weights need 4 numbers for each vertex.";
    refuse_mesh(bar, bend, "Mesh.vertices needs 3 numbers for each vertex.", #code mesh.vertices.count -= 1);
    refuse_mesh(bar, bend, BONES, #code mesh.bone_indices.count -= 1);
    refuse_mesh(bar, bend, BONES, #code mesh.bone_weights.count -= 1);
    refuse_mesh(bar, bend, "Mesh.normals needs 3 numbers for each vertex, already in upload_mesh().", #code mesh.normals.count -= 1);
    refuse_mesh(bar, bend, "Mesh.anim_vertices needs 3 numbers for each vertex.", #code mesh.anim_vertices.count -= 1);
    refuse_mesh(bar, bend, "Mesh.anim_normals needs 3 numbers for each vertex.", #code mesh.anim_normals.count -= 1);
    refuse_mesh(bar, bend, "Mesh.vertex_count has changed since the upload.", #code mesh.vertex_count -= 1);
    refuse_mesh(bar, bend, "Provide an uploaded mesh. This one is empty or already unloaded.", #code mesh.id = 0);
    refuse_mesh(bar, bend, "Vertex 7 hangs on the bone 200, but the model has only 2.", #code { mesh.bone_weights = keep(mesh.bone_weights); mesh.bone_weights[4 * UNUSED_BONE_200] = 0.1; });
}

check_twenty_models :: () {
    rounds :: () {
        auto_release_temp();
        for 1..20 {
            model, error := load_model_from_mesh(uploaded(skinned(UPPER_VERTICES)));
            check(!error, error);
            model.skeleton = .{bones = keep(BoneInfo.[.{}, .{}]), bind_pose = keep(BIND_POSE)};
            model.current_pose, model.bone_matrices = keep(BIND_POSE), keep(Matrix.[matrix_identity(), matrix_identity()]);
            bend := animation(BIND_POSE, upper_only(at_place(JOINT, QUARTER_TURN)));
            accept(#code update_model_animation(model, bend, 1));
            accept(#code update_model_animation(model, bend, 0));
            accept(#code unload_model(model));
            refuse("This model is already unloaded.", #code update_model_animation(model, bend, 0));
            check(!is_model_animation_valid(model, bend), "an unloaded model has no valid animation");
        }
    }
    rounds();
    allocations_before_this_call_will_not_be_considered_leaks();
    rounds();
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries check(false, tprint("% arrays with % bytes were never released", it.count, it.bytes));
}

uploaded :: (mesh: Mesh) -> Mesh {
    result := mesh;
    accept(#code upload_mesh(*result, false));
    return result;
}

check_refusal_on_direct3d12 :: (bar: Model) {
    bend := animation(BIND_POSE, upper_only(at_place(JOINT, QUARTER_TURN)));
    refuse("update_model_animation() needs the Vulkan renderer. Direct3D 12 does not support it yet.", #code update_model_animation(bar, bend, 1));
    check(!bar.meshes[Part.UPPER].anim_vertices, "a refused update changes nothing");
    start_frame();
    begin_view();
    draw_bar(bar, 200, 150);
    end_view();
    paint_units(200, 150, 0, 0, 1, 1, LOWER_COLOR);
    paint_units(200, 150, 0, 1, 1, 3, UPPER_COLOR);
    paint_units(200, 150, 2, 0, 1, 1, STILL_COLOR);
    show("still-on-direct3d12");
}

check_all :: (name: string) {
    round = name;
    bar := new_bar();
    check_valid_animations(bar);
    if VULKAN {
        check_refused_first_update(bar);
        check_bent_bar(bar);
        check_scaled_bones(bar);
        check_frames(bar);
        check_moments_in_one_frame(bar);
        check_refused_updates(bar);
    } else {
        check_refusal_on_direct3d12(bar);
    }
    unload_bar(bar);
    reset_temporary_storage();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: animation.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("first");
    check_renderer(DRAWING_RENDERER, renderer_info());
    if VULKAN check_twenty_models();
    close_window();
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("reopened");
    close_window();
    array_free(expected.pixels);
    print("PASS animations\n");
}
