#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "model_checks.jai";
Deflate :: #import "Extensions/Deflate";
mrknlib :: #import "mrknlib";

NAMES :: "flag\0CC0\0tester\0\0cloth\0wood\0wind\0weave\0bark\0root\0arm\0wave\0lift\0still\0nothing\0gone\0../bark\0";

RED   :: Color.{200, 30, 40, 255};
GREEN :: Color.{10, 220, 90, 128};
NONE  :: -1;
SCALE :: 2;

Sizes :: struct {
    coordinate := 4;
    vertex := 1;
    name := 1;
    color := 1;
    texcoord := 1;
    bone := 1;
    weights := 2;
    skin := 1;
    changes := 1;
    block := 1;
    voxel := 1;
}

Vertex :: struct {
    x, y, z, w: float64;
    color: s64;
    skin: s64;
}

VERTICES :: Vertex.[
    .{-1, -1, 0, 1, 1, 0},
    .{1, -1, 0, 1, 2, 1},
    .{1, 1, 0, 1, 0, 2},
    .{-1, 1, 0, 1, 1, NONE},
    .{0, 0, 1, 0, 0, NONE},
    .{0, 0, 0, 1, 0, NONE},
    .{0, 1, 0, 1, 0, NONE},
    .{-1, -1, 1, 1, 1, 9},
    .{0, 0, NEARLY_HALF_ROOT, NEARLY_HALF_ROOT, 0, NONE},
];
NEARLY_HALF_ROOT :: 90.0 / 127;
COLORS :: Color.[BLANK, RED, GREEN];

FORWARD      :: 4;
ORIGIN       :: 5;
UPWARD       :: 6;
QUARTER_TURN :: 8;

put :: (bytes: *[..] u8, value: $T) {
    copy := value;
    array_add(bytes, ..[] u8.{size_of(T), xx *copy});
}

put_number :: (bytes: *[..] u8, number: s64, size: s64) {
    copy := number;
    array_add(bytes, ..[] u8.{size, xx *copy});
}

put_name :: (bytes: *[..] u8, name: string, size: s64) {
    at := ifx name then find_index_from_left(NAMES, tprint("\0%\0", name)) + 1;
    require(!name || at > 0, "the sample has no name %", name);
    put_number(bytes, at, size);
}

put_coordinate :: (bytes: *[..] u8, value: float64, size: s64) {
    if size == {
        case 1; put(bytes, cast(s8) floor(value * 127 + 0.5));
        case 2; put(bytes, cast(s16) floor(value * 32767 + 0.5));
        case 4; put(bytes, cast(float32) value);
        case 8; put(bytes, value);
    }
}

put_color :: (bytes: *[..] u8, number: s64, size: s64) {
    if size == 4 put(bytes, COLORS[number]);
    else put_number(bytes, number, size);
}

part :: (name: string, content: [] u8) -> [] u8 {
    bytes: [..] u8;
    array_add(*bytes, ..cast([] u8) name);
    put(*bytes, cast(u32) (content.count + 8));
    array_add(*bytes, ..content);
    return bytes;
}

joined :: (parts: .. [] u8) -> [] u8 {
    bytes: [..] u8;
    for parts array_add(*bytes, ..it);
    return bytes;
}

header_part :: (sizes: Sizes, scale: float32 = SCALE) -> [] u8 {
    exponent :: (size: s64) -> u32 {
        if !size return 3;
        for 0..3 if 1 << it == size return xx it;
        return 0;
    }
    types: u32;
    for s64.[sizes.coordinate, sizes.vertex, sizes.name, sizes.color, sizes.texcoord, sizes.bone, sizes.weights, sizes.skin, sizes.changes, 1, 1, sizes.block, sizes.voxel] {
        types |= exponent(it) << cast(u32) (2 * it_index);
    }
    content: [..] u8;
    put(*content, scale);
    put(*content, types);
    array_add(*content, ..cast([] u8) NAMES);
    return part("HEAD", content);
}

color_part :: () -> [] u8 {
    colors := COLORS;
    return part("CMAP", as_bytes(colors));
}

texcoord_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    for s64.[0, 0, 1, 0, 1, 1, 0, 1] {
        if sizes.coordinate == {
            case 1; put(*content, cast(u8) (it * 255));
            case 2; put(*content, cast(u16) (it * 65535));
            case; put_coordinate(*content, xx it, sizes.coordinate);
        }
    }
    return part("TMAP", content);
}

vertex_part :: (sizes: Sizes, vertices: [] Vertex = VERTICES) -> [] u8 {
    content: [..] u8;
    for vertices {
        for value: float64.[it.x, it.y, it.z, it.w] put_coordinate(*content, value, sizes.coordinate);
        put_color(*content, it.color, sizes.color);
        put_number(*content, it.skin, sizes.skin);
    }
    return part("VRTS", content);
}

bone_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_number(*content, 2, sizes.bone);
    put_number(*content, 3, sizes.skin);
    for string.["root", "arm"] {
        put_number(*content, it_index - 1, sizes.bone);
        put_name(*content, it, sizes.name);
        put_number(*content, UPWARD, sizes.vertex);
        put_number(*content, ifx it_index then ORIGIN else QUARTER_TURN, sizes.vertex);
    }
    for weights: ([2] u8).[.[255, 0], .[51, 204], .[0, 255]] {
        if sizes.weights == 1 {
            put_number(*content, xx (it_index > 0), sizes.bone);
            continue;
        }
        for 0..sizes.weights - 1 put(*content, ifx it < 2 then weights[it] else cast(u8) 0);
        for weights if it put_number(*content, it_index, sizes.bone);
    }
    return part("BONE", content);
}

cloth_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_name(*content, "cloth", sizes.name);
    for u8.[0, 1, 2, 4, 5] {
        put(*content, it);
        put_color(*content, ifx it == 0 || it == 5 then 1 else 2, sizes.color);
    }
    Value :: struct { property: u8; value: float32; }
    for Value.[.{3, 2.5}, .{6, 1.5}, .{7, 0.5}, .{64, 0.25}, .{65, 0.75}, .{66, 3}, .{67, 1}, .{68, 1}] {
        put(*content, it.property);
        put(*content, it.value);
    }
    array_add(*content, 8, 2);
    for u8.[128, 136] {
        put(*content, it);
        put_name(*content, "weave", sizes.name);
    }
    return part("MTRL", content);
}

wood_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_name(*content, "wood", sizes.name);
    for string.["gone", "bark"] {
        put(*content, cast(u8) 128);
        put_name(*content, it, sizes.name);
    }
    return part("MTRL", content);
}

Corner :: struct {
    vertex: s64;
    texcoord := NONE;
    normal := NONE;
}

put_face :: (content: *[..] u8, sizes: Sizes, extras: u8, corners: .. Corner) {
    put(content, cast(u8) (corners.count << 4) | extras);
    for corners {
        put_number(content, it.vertex, sizes.vertex);
        if extras & 1 put_number(content, it.texcoord, sizes.texcoord);
        if extras & 2 put_number(content, it.normal, sizes.vertex);
        if extras & 4 put_number(content, 0, sizes.vertex);
    }
}

put_material :: (content: *[..] u8, sizes: Sizes, name: string) {
    put(content, cast(u8) 0);
    put_name(content, name, sizes.name);
}

mesh_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_material(*content, sizes, "cloth");
    put_face(*content, sizes, 3, .{0, 0, FORWARD}, .{1, 1, FORWARD}, .{2, 2, FORWARD});
    put_face(*content, sizes, 3, .{vertex = 0}, .{vertex = 2}, .{vertex = 3});
    put_material(*content, sizes, "wood");
    put_face(*content, sizes, 4, .{vertex = 0}, .{vertex = 3}, .{vertex = 7});
    put(*content, cast(u8) 1);
    put_name(*content, "wind", sizes.name);
    put_material(*content, sizes, "");
    put_face(*content, sizes, 0, .{vertex = 1}, .{vertex = 0}, .{vertex = 2});
    return part("MESH", content);
}

second_mesh_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_face(*content, sizes, 2, .{vertex = 3, normal = UPWARD}, .{vertex = 2, normal = UPWARD}, .{vertex = 4, normal = UPWARD});
    return part("MESH", content);
}

Change :: struct {
    bone, place, rotation: s64;
}

put_keyframe :: (content: *[..] u8, sizes: Sizes, milliseconds: u32, changes: .. Change) {
    put(content, milliseconds);
    put_number(content, changes.count, sizes.changes);
    for changes {
        put_number(content, it.bone, sizes.bone);
        put_number(content, it.place, sizes.vertex);
        put_number(content, it.rotation, sizes.vertex);
    }
}

action_start :: (sizes: Sizes, name: string, keyframes: u16, milliseconds: u32) -> [..] u8 {
    content: [..] u8;
    put_name(*content, name, sizes.name);
    put(*content, keyframes);
    put(*content, milliseconds);
    return content;
}

wave_part :: (sizes: Sizes) -> [] u8 {
    content := action_start(sizes, "wave", 2, 70);
    put_keyframe(*content, sizes, 0, .{0, ORIGIN, ORIGIN});
    put_keyframe(*content, sizes, 34, .{0, UPWARD, QUARTER_TURN});
    return part("ACTN", content);
}

lift_part :: (sizes: Sizes) -> [] u8 {
    content := action_start(sizes, "lift", 1, 40);
    put_keyframe(*content, sizes, 34, .{1, FORWARD, ORIGIN});
    return part("ACTN", content);
}

still_part :: (sizes: Sizes) -> [] u8 {
    content := action_start(sizes, "still", 1, 0);
    put_keyframe(*content, sizes, 0);
    return part("ACTN", content);
}

picture_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_name(*content, "weave", sizes.name);
    array_add(*content, ..png(2, RED, GREEN));
    return part("ASET", content);
}

m3d :: (parts: .. [] u8) -> [] u8 {
    return part("3DMO", joined(joined(..parts), cast([] u8) "OMD3"));
}

packed :: (bytes: [] u8, preview := false) -> [] u8 {
    content := Deflate.deflate(array_view(bytes, 8), .ZLIB);
    return part("3DMO", ifx preview then joined(part("PRVW", .[1, 2, 3, 4, 5]), content) else content);
}

sample :: (sizes := Sizes.{}) -> [] u8 {
    return m3d(header_part(sizes), color_part(), texcoord_part(sizes), vertex_part(sizes), bone_part(sizes), cloth_part(sizes), wood_part(sizes), mesh_part(sizes),
        second_mesh_part(sizes), wave_part(sizes), lift_part(sizes), part("ACTN", action_start(sizes, "nothing", 0, 9)), still_part(sizes), picture_part(sizes));
}

voxel_types_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    for 1..2 {
        put_color(*content, it, sizes.color);
        put_name(*content, "wood", sizes.name);
        array_add(*content, 0, 0, xx (it - 1));
        put_number(*content, NONE, sizes.skin);
        if it == 2 {
            put(*content, cast(u16) 7);
            put_name(*content, "bark", sizes.name);
        }
    }
    return part("VOXT", content);
}

Run :: struct {
    count: s64;
    cells: [] s64;
}

block_part :: (sizes: Sizes, place: [3] s64, size: [3] s64, runs: .. Run) -> [] u8 {
    content: [..] u8;
    put_name(*content, "", sizes.name);
    for place put_number(*content, it, sizes.block);
    for size put_number(*content, it, sizes.block);
    array_add(*content, 0, 0);
    for run: runs {
        repeated: u8 = ifx run.cells.count < run.count then 0x80;
        put(*content, repeated | cast(u8) (run.count - 1));
        for run.cells put_number(*content, it, sizes.voxel);
    }
    return part("VOXD", content);
}

voxel_sample :: (sizes := Sizes.{}) -> [] u8 {
    return m3d(header_part(sizes), color_part(), vertex_part(sizes), voxel_types_part(sizes),
        block_part(sizes, .[-1, 0, 0], .[2, 1, 1], .{2, .[0, 1]}),
        block_part(sizes, .[0, 2, 1], .[1, 2, 2], .{2, .[1]}, .{2, .[NONE, 0]}));
}

open :: (file: *mrknlib.M3d_File, bytes: [] u8, file_name := "sample.m3d") -> error: string {
    return mrknlib.open_m3d(file, bytes, file_name);
}

model_from :: (bytes: [] u8, allowance := mrknlib.Allowance.{}) -> Model, error: string {
    push_allocator(counting);
    file := mrknlib.M3d_File.{allowance = allowance};
    defer mrknlib.close_m3d(*file);
    model: Model;
    error := open(*file, bytes);
    if !error model, error = mrknlib.m3d_model(*file);
    return model, error;
}

animations_from :: (bytes: [] u8, allowance := mrknlib.Allowance.{}) -> [] ModelAnimation, error: string {
    push_allocator(counting);
    file := mrknlib.M3d_File.{allowance = allowance};
    defer mrknlib.close_m3d(*file);
    animations: [] ModelAnimation;
    error := open(*file, bytes);
    if !error animations, error = mrknlib.m3d_animations(*file);
    return animations, error;
}

free_animations :: (animations: [] ModelAnimation) {
    push_allocator(counting);
    for animations {
        free(it.name);
        for pose: it.keyframe_poses array_free(pose);
        array_free(it.keyframe_poses);
    }
    array_free(animations);
}

expect_model :: (name: string, bytes: [] u8) -> Model {
    model, error := model_from(place_before_guard_page(bytes));
    require(!error, "%: %", name, error);
    return model;
}

expect_place :: (name: string, actual: Transform, x: float32, y: float32, z: float32, quarter_turns: float32) {
    half := quarter_turns * PI / 4;
    expect_transform(name, actual, .{translation = .{x, y, z}, rotation = .{0, 0, sin(half), cos(half)}});
}

expect_colors :: (name: string, actual: [] u8, expected: .. Color) {
    expect_same(name, actual, ..as_bytes(expected));
}

expect_bones :: (name: string, mesh: Mesh, sizes: Sizes, vertices: .. s64) {
    require(mesh.bone_count == 3 && mesh.bone_indices.count == 4 * vertices.count, "% has % bones and % bone numbers", name, mesh.bone_count, mesh.bone_indices.count);
    single := sizes.weights == 1;
    for vertices {
        bones: [4] u8;
        weights: [4] float32;
        if it == {
            case 0; weights = .[1, 0, 0, 0];
            case 1;
                bones = ifx single then u8.[1, 0, 0, 0] else u8.[0, 1, 0, 0];
                weights = ifx single then float32.[1, 0, 0, 0] else float32.[0.2, 0.8, 0, 0];
            case 2;
                bones = ifx single then u8.[1, 0, 0, 0] else u8.[0, 1, 0, 0];
                weights = ifx single then float32.[1, 0, 0, 0] else float32.[0, 1, 0, 0];
            case;
                bones = .[2, 0, 0, 0];
                weights = .[1, 0, 0, 0];
        }
        vertex := tprint("vertex % of %", it, name);
        expect_same(tprint("the bones of %", vertex), array_view(mesh.bone_indices, 4 * it_index, 4), ..bones);
        expect_floats(tprint("the weights of %", vertex), array_view(mesh.bone_weights, 4 * it_index, 4), ..weights);
    }
}

check_meshes :: (name: string, bytes: [] u8, sizes: Sizes) {
    model := expect_model(name, bytes);
    require(model.meshes.count == 3 && !model.id, "% has % meshes", name, model.meshes.count);
    expect_same("the materials of the meshes", model.mesh_material, 1, 2, 0);
    cloth, wood, plain := model.meshes[0], model.meshes[1], model.meshes[2];
    for model.meshes require(it.vertex_count == 3 * it.triangle_count && !it.indices && !it.tangents, "mesh % has % vertices for % triangles", it_index, it.vertex_count, it.triangle_count);
    HALF_X_HALF_Z :: HALF_ROOT;
    expect_floats("the positions of the cloth", cloth.vertices, -2, -2, 0, 2, -2, 0, 2, 2, 0, -2, -2, 0, 2, 2, 0, -2, 2, 0);
    expect_floats("the normals of the cloth", cloth.normals, 0, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0, HALF_X_HALF_Z, 0, HALF_X_HALF_Z);
    expect_floats("the texture coordinates of the cloth", cloth.texcoords, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0);
    expect_floats("the positions of the wood", wood.vertices, -2, -2, 0, -2, 2, 0, -2, -2, 2);
    expect_floats("the normals of the wood", wood.normals, 1, 0, 0, HALF_X_HALF_Z, 0, HALF_X_HALF_Z, 1, 0, 0);
    expect_floats("the positions of the plain mesh", plain.vertices, 2, -2, 0, -2, -2, 0, 2, 2, 0, -2, 2, 0, 2, 2, 0, 0, 0, 2);
    expect_floats("the normals of the plain mesh", plain.normals, 0, 0, -1, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0);
    require(!wood.texcoords && !plain.texcoords && !wood.colors, "the wood or the plain mesh has values that the file does not have");
    if sizes.color {
        expect_colors("the colors of the cloth", cloth.colors, RED, GREEN, WHITE, RED, WHITE, RED);
        expect_colors("the colors of the plain mesh", plain.colors, GREEN, RED, WHITE, RED, WHITE, WHITE);
    } else require(!cloth.colors && !plain.colors, "% has colors", name);
    expect_bones("the cloth", cloth, sizes, 0, 1, 2, 0, 2, 3);
    expect_bones("the wood", wood, sizes, 0, 3, 7);
    expect_bones("the plain mesh", plain, sizes, 1, 0, 2, 3, 2, 4);

    require(model.materials.count == 3, "% has % materials", name, model.materials.count);
    maps := model.materials[1].maps;
    red, green := ifx sizes.color then RED else BLANK, ifx sizes.color then GREEN else BLANK;
    require(maps[MaterialMapIndex.DIFFUSE].color == red && maps[MaterialMapIndex.SPECULAR].color == green && maps[MaterialMapIndex.EMISSION].color == green, "the colors of the cloth are %", maps);
    require(maps[MaterialMapIndex.METALNESS].value == 0.75 && maps[MaterialMapIndex.ROUGHNESS].value == 0.25, "the cloth is % metal and % rough", maps[MaterialMapIndex.METALNESS].value, maps[MaterialMapIndex.ROUGHNESS].value);
    require(maps[MaterialMapIndex.NORMAL].color == WHITE && maps[MaterialMapIndex.NORMAL].value == 3, "the sheen of the cloth is %", maps[MaterialMapIndex.NORMAL]);
    for s64.[0, 2] require(model.materials[it].maps[MaterialMapIndex.DIFFUSE].color == WHITE, "material % is not white", it);

    bones := model.skeleton.bones;
    require(bones.count == 3 && bones[0].name == "root" && bones[1].name == "arm" && bones[2].name == "NO BONE", "the bones are %", bones);
    require(bones[0].parent == -1 && bones[1].parent == 0 && bones[2].parent == -1, "the bones have wrong parents: %", bones);
    for pose: ModelAnimPose.[model.skeleton.bind_pose, model.current_pose] {
        expect_place("the root", pose[0], 0, 2, 0, 1);
        expect_place("the arm", pose[1], -2, 2, 0, 1);
        expect_place("no bone", pose[2], 0, 0, 0, 0);
    }
    require(model.bone_matrices.count == 3, "% has % bone matrices", name, model.bone_matrices.count);
    for model.bone_matrices require(it == Matrix4_Identity, "a bone starts with the matrix %", it);
    free_model(model);
}

check_animations :: (name: string, bytes: [] u8) {
    animations, error := animations_from(place_before_guard_page(bytes));
    require(!error && animations.count == 3, "% gives % animations and the error \"%\"", name, animations.count, error);
    wave, lift, still := animations[0], animations[1], animations[2];
    require(wave.name == "wave" && lift.name == "lift" && still.name == "still", "the animations are %, % and %", wave.name, lift.name, still.name);
    require(wave.keyframe_poses.count == 4 && lift.keyframe_poses.count == 2 && still.keyframe_poses.count == 1, "the animations have %, % and % frames",
        wave.keyframe_poses.count, lift.keyframe_poses.count, still.keyframe_poses.count);
    for animations {
        require(it.bone_count == 3, "% has % bones", it.name, it.bone_count);
        for it.keyframe_poses expect_place("no bone", it[2], 0, 0, 0, 0);
    }
    ROOT_OF_2 :: 1.4142136;
    expect_place("the root at 0 ms", wave.keyframe_poses[0][0], 0, 0, 0, 0);
    expect_place("the arm at 0 ms", wave.keyframe_poses[0][1], 0, 2, 0, 0);
    expect_place("the root at 17 of 34 ms", wave.keyframe_poses[1][0], 0, 1, 0, 0.5);
    expect_place("the arm at 17 of 34 ms", wave.keyframe_poses[1][1], -ROOT_OF_2, 1 + ROOT_OF_2, 0, 0.5);
    expect_place("the root at 34 ms", wave.keyframe_poses[2][0], 0, 2, 0, 1);
    expect_place("the arm at 34 ms", wave.keyframe_poses[2][1], -2, 2, 0, 1);
    expect_place("the root after the last keyframe", wave.keyframe_poses[3][0], 0, 0, 0, 0);
    expect_place("the arm after the last keyframe", wave.keyframe_poses[3][1], 0, 2, 0, 0);
    expect_place("the arm before the first keyframe", lift.keyframe_poses[0][1], -2, 2, 0, 1);
    expect_place("the arm on the way to the first keyframe", lift.keyframe_poses[1][1], -1, 2, 1, 1);
    expect_place("the root that does not lift", lift.keyframe_poses[1][0], 0, 2, 0, 1);
    expect_place("the arm that stands still", still.keyframe_poses[0][1], -2, 2, 0, 1);
    free_animations(animations);
}

check_every_size :: () {
    count := 0;
    for coordinate: s64.[1, 2, 4, 8] for index: s64.[1, 2, 4] for color: s64.[0, 1, 2, 4] {
        weights := s64.[1, 2, 4, 8][count % 4];
        sizes := Sizes.{coordinate, index, index, color, index, index, weights, index, index, index, 1};
        name := tprint("a file with the sizes %", sizes);
        bytes := sample(sizes);
        for variant: ([] u8).[bytes, packed(bytes), packed(bytes, preview = true)] {
            check_meshes(name, variant, sizes);
            check_animations(name, variant);
        }
        count += 1;
        reset_temporary_storage();
        forget_messages();
    }
    print("% sizes of the numbers, each plain, packed and with a preview\n", count);
}

Stored_Coordinate :: struct {
    size: s64;
    places: [3] s64;
    texcoord: s64;
    expected: [4] float32;
}

check_fractions :: () {
    for Stored_Coordinate.[
        .{1, .[64, -32, 127], 51, .[1.007874, -0.503937, 2, 0.2]},
        .{2, .[16384, -8192, 32767], 13107, .[1.0000305, -0.50001526, 2, 0.2]},
        .{4, .[0x3f00_0000, 0xbe80_0000, 0x3f80_0000], 0x3e4c_cccd, .[1, -0.5, 2, 0.2]},
        .{8, .[0x3fe0_0000_0000_0000, 0xbfd0_0000_0000_0000, 0x3ff0_0000_0000_0000], 0x3fc9_9999_9999_999a, .[1, -0.5, 2, 0.2]},
    ] {
        stored := it;
        sizes := Sizes.{coordinate = stored.size, color = 0, skin = 0};
        vertices, texcoords, faces: [..] u8;
        for stored.places put_number(*vertices, it, stored.size);
        put_number(*vertices, 0, stored.size);
        for 1..2 put_number(*texcoords, stored.texcoord, stored.size);
        put_face(*faces, sizes, 1, .{0, 0, NONE}, .{0, 0, NONE}, .{0, 0, NONE});
        model := expect_model("stored fractions", m3d(header_part(sizes), part("TMAP", texcoords), part("VRTS", vertices), part("MESH", faces)));
        mesh := model.meshes[0];
        u := stored.expected[3];
        expect_floats(tprint("fractions in % bytes", stored.size), array_view(mesh.vertices, 0, 3), stored.expected[0], stored.expected[1], stored.expected[2]);
        expect_floats(tprint("texture coordinates in % bytes", stored.size), array_view(mesh.texcoords, 0, 2), u, 1 - u);
        expect_floats("the normals of a triangle without area", mesh.normals, 0, 0, 0, 0, 0, 0, 0, 0, 0);
        require(!mesh.colors && !mesh.bone_indices && !mesh.bone_count && !model.skeleton.bones, "a triangle alone has colors or bones");
        free_model(model);
    }
}

triangle_part :: (sizes: Sizes) -> [] u8 {
    content: [..] u8;
    put_face(*content, sizes, 0, .{vertex = 0}, .{vertex = 1}, .{vertex = 2});
    return part("MESH", content);
}

check_many_vertices :: () {
    for s64.[1, 2] {
        sizes := Sizes.{coordinate = 1, vertex = it, color = 0, skin = 0};
        last := ifx it == 1 then 253 else 65533;
        middle := last / 2 + 2;
        vertices, faces: [..] u8;
        for 0..last array_add(*vertices, xx ifx it == last then 127, xx ifx it == middle then 127, xx ifx it == 0 then 127, 0);
        put_face(*faces, sizes, 0, .{vertex = last}, .{vertex = middle}, .{vertex = 0});
        model, error := model_from(m3d(header_part(sizes, 1), part("VRTS", vertices), part("MESH", faces)));
        require(!error, "% vertices: %", last + 1, error);
        expect_floats(tprint("three of % vertices", last + 1), model.meshes[0].vertices, 1, 0, 0, 0, 1, 0, 0, 0, 1);
        free_model(model);
        reset_temporary_storage();
        forget_messages();
    }
}

check_turn_below_a_turn :: () {
    sizes := Sizes.{coordinate = 8};
    vertices := Vertex.[.{0, 1, 0, 1, 0, NONE}, .{HALF_ROOT, 0, 0, HALF_ROOT, 0, NONE}, .{0, 0, HALF_ROOT, HALF_ROOT, 0, NONE}];
    bones := part("BONE", .[2, 0, 255, 0, 0, 1, 0, 0, 0, 2]);
    bytes := m3d(header_part(sizes, 1), vertex_part(.{coordinate = 8, color = 1}, vertices), bones, triangle_part(sizes), still_part(sizes));
    model := expect_model("a turn below a turn", bytes);
    animations, error := animations_from(bytes);
    require(!error, "a turn below a turn: %", error);
    for Transform.[model.skeleton.bind_pose[1], animations[0].keyframe_poses[0][1]] {
        expect_transform("an arm turned about Z on a root turned about X", it, .{translation = .{0, 1, 1}, rotation = .{0.5, -0.5, 0.5, 0.5}});
    }
    free_animations(animations);
    free_model(model);
}

check_transparent_colors :: () {
    sizes := Sizes.{color = 4, skin = 0};
    vertices: [..] u8;
    for color, x: Color.[RED, GREEN, .{0, 0, 255, 0}] {
        for float32.[xx x, xx (x * x), 0, 1] put(*vertices, it);
        put(*vertices, color);
    }
    for material: string.["wood", ""] {
        faces: [..] u8;
        put_material(*faces, sizes, material);
        put_face(*faces, sizes, 0, .{vertex = 0}, .{vertex = 1}, .{vertex = 2});
        model := expect_model("a blue vertex with the alpha 0", m3d(header_part(sizes), part("VRTS", vertices), wood_part(sizes), part("MESH", faces)));
        colors := model.meshes[0].colors;
        if material require(!colors, "a mesh with a material and three colors, one with the alpha 0, has the colors %", colors);
        else expect_colors("the colors of a mesh without a material", colors, RED, GREEN, WHITE);
        free_model(model);
    }
}

check_scale :: () {
    sizes := Sizes.{};
    for float32.[0, -3, 1] {
        model := expect_model("a scale", m3d(header_part(sizes, it), color_part(), vertex_part(sizes), triangle_part(sizes)));
        expect_floats(tprint("the vertices with the scale %", it), array_view(model.meshes[0].vertices, 0, 6), -1, -1, 0, 1, -1, 0);
        free_model(model);
    }
}

check_skins :: () {
    Skin :: struct { size: s64; stored: [] u8; bones: [4] u8; weights: [4] float32; }
    for Skin.[
        .{8, .[51, 51, 51, 51, 51, 0, 0, 0, 1, 0, 1, 0, 1], .[1, 0, 1, 0], .[0.25, 0.25, 0.25, 0.25]},
        .{8, .[0, 0, 0, 0, 255, 0, 0, 0, 1, 0, 0, 0, 0], .[2, 0, 0, 0], .[1, 0, 0, 0]},
        .{4, .[10, 0, 30, 0, 1, 0], .[1, 0, 0, 0], .[0.25, 0, 0.75, 0]},
        .{4, .[0, 0, 0, 0], .[2, 0, 0, 0], .[1, 0, 0, 0]},
        .{2, .[1, 0, 1], .[1, 0, 0, 0], .[1, 0, 0, 0]},
    ] {
        sizes := Sizes.{weights = it.size};
        bones := joined(u8.[2, 1, 255, 0, UPWARD, ORIGIN, 0, 0, UPWARD, ORIGIN], it.stored);
        model := expect_model("a skin", m3d(header_part(sizes), color_part(), vertex_part(sizes), part("BONE", bones), triangle_part(sizes)));
        expect_same(tprint("the bones of the skin %", it.stored), array_view(model.meshes[0].bone_indices, 0, 4), ..it.bones);
        expect_floats(tprint("the weights of the skin %", it.stored), array_view(model.meshes[0].bone_weights, 0, 4), ..it.weights);
        free_model(model);
    }
}

check_many_bones :: () {
    for bones: s64.[255, 256] {
        sizes := Sizes.{bone = 2, weights = 1};
        content: [..] u8;
        put_number(*content, bones, sizes.bone);
        put_number(*content, 1, sizes.skin);
        for 0..bones - 1 {
            put_number(*content, it - 1, sizes.bone);
            put_name(*content, "arm", sizes.name);
            put_number(*content, UPWARD, sizes.vertex);
            put_number(*content, ORIGIN, sizes.vertex);
        }
        put_number(*content, 254, sizes.bone);
        bytes := m3d(header_part(sizes), color_part(), vertex_part(sizes), part("BONE", content), triangle_part(sizes), still_part(sizes));
        model := expect_model(tprint("% bones", bones), bytes);
        animations, error := animations_from(bytes);
        mesh := model.meshes[0];
        if bones == 255 {
            require(!error && animations[0].bone_count == 256 && model.skeleton.bones.count == 256, "255 bones give the error \"%\" and % bones", error, model.skeleton.bones.count);
            expect_same("the bones of the triangle", mesh.bone_indices, 254, 0, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0);
            expect_place("the last bone", model.skeleton.bind_pose[254], 0, 510, 0, 0);
        } else {
            require(contains(error, "more than 255 bones") && !animations, "256 bones give the error \"%\"", error);
            require(!model.skeleton.bones && !mesh.bone_indices && !mesh.bone_count, "a model with too many bones has some");
            require(messages.count == 1 && contains(messages[0], "It has more than 255 bones. The model stands still."), "the messages are %", messages);
        }
        free_animations(animations);
        free_model(model);
        forget_messages();
    }
}

check_cut_blocks :: () {
    sizes := Sizes.{};
    block := block_part(sizes, .[0, 0, 0], .[2, 1, 1], .{2, .[0, 0]});
    content := array_view(block, 8);
    for 0..content.count {
        bytes := m3d(header_part(sizes), color_part(), vertex_part(sizes), voxel_types_part(sizes), part("VOXD", array_view(content, 0, it)), triangle_part(sizes));
        model, error := model_from(bytes);
        require(ifx it < content.count then contains(error, "part \"VOXD\" is cut off") else !error, "a block with % of % bytes gives the error \"%\"", it, content.count, error);
        if !error free_model(model);
    }
}

check_voxels :: () {
    SIDE :: 0.5;
    for size: s64.[1, 2, 4] for voxel: s64.[1, 2] {
        sizes := Sizes.{block = size, voxel = voxel};
        name := tprint("voxels with the sizes % and %", size, voxel);
        model := expect_model(name, voxel_sample(sizes));
        mesh := model.meshes[0];
        require(model.meshes.count == 1 && mesh.vertex_count == 24 * 6 && !model.mesh_material[0], "% have % meshes with % vertices", name, model.meshes.count, mesh.vertex_count);
        expect_floats("the first side", array_view(mesh.vertices, 0, 18), -0.5, 0, 0, 0, 0, 0, -0.5, 0, 0.5, -0.5, 0, 0.5, 0, 0, 0, 0, 0, 0.5);
        area: float64;
        facing: [3] [2] s64;
        low, high := Vector3.{10, 10, 10}, Vector3.{-10, -10, -10};
        for triangle: 0..mesh.triangle_count - 1 {
            corners: [3] Vector3;
            for * corners {
                it.* = (cast(*Vector3) *mesh.vertices[9 * triangle + 3 * it_index]).*;
                for axis: 0..2 low.component[axis], high.component[axis] = min(low.component[axis], it.component[axis]), max(high.component[axis], it.component[axis]);
            }
            normal := (cast(*Vector3) *mesh.normals[9 * triangle]).*;
            front := cross(corners[1] - corners[0], corners[2] - corners[0]);
            require(dot(front, normal) > 0 && length(normal) == 1, "triangle % of the voxels shows its back", triangle);
            area += length(front) / 2;
            for normal.component if it facing[it_index][cast(s64) (it > 0)] += 1;
            in_first_block := corners[0].y <= SIDE && corners[1].y <= SIDE && corners[2].y <= SIDE;
            center := (corners[0] + corners[1] + corners[2]) / 3 - normal * 0.01;
            is_red := ifx in_first_block then center.x < 0 else center.y > 1.5;
            color := (cast(*Color) *mesh.colors[12 * triangle]).*;
            require(color == ifx is_red then RED else GREEN, "triangle % of the voxels has the color %", triangle, color);
        }
        require(abs(area - 24 * SIDE * SIDE) < 0.0001 && low == .{-0.5, 0, 0} && high == .{0.5, 2, 1.5}, "% cover % from % to %", name, area, low, high);
        for facing require(it[0] == 8 && it[1] == 8, "% triangles face each way along axis %", it, it_index);
        free_model(model);
    }

    sizes := Sizes.{};
    mixed := m3d(header_part(sizes), color_part(), vertex_part(sizes), voxel_types_part(sizes), block_part(sizes, .[0, 0, 0], .[1, 1, 1], .{1, .[0]}), triangle_part(sizes));
    model := expect_model("a triangle and a voxel", mixed);
    require(model.meshes.count == 1 && model.meshes[0].triangle_count == 13, "a triangle and a voxel make % meshes", model.meshes.count);
    expect_floats("the triangle before the voxel", array_view(model.meshes[0].vertices, 0, 9), -2, -2, 0, 2, -2, 0, 2, 2, 0);
    free_model(model);
}

check_left_out_parts :: () {
    sizes := Sizes.{};
    start := joined(header_part(sizes), color_part(), vertex_part(sizes));
    again := expect_model("a material three times", m3d(start, wood_part(sizes), wood_part(sizes), wood_part(sizes), triangle_part(sizes)));
    require(messages.count == 1 && contains(messages[0], "2 materials have the name of an earlier one") && contains(messages[0], "\"wood\""), "the messages are %", messages);
    require(again.materials.count == 2, "a material that comes three times makes % materials", again.materials.count);
    free_model(again);
    forget_messages();

    faces: [..] u8;
    put_material(*faces, sizes, "gone");
    put_face(*faces, sizes, 0, .{vertex = 0}, .{vertex = 1}, .{vertex = 2});
    unknown := expect_model("a missing material", m3d(start, part("MESH", faces)));
    require(messages.count == 1 && contains(messages[0], "1 materials that it does not have") && unknown.mesh_material[0] == 0, "the messages are %", messages);
    free_model(unknown);
    forget_messages();

    strange: [2] [..] u8;
    for string.["wood", "wind"] {
        put_name(*strange[it_index], it, 1);
        array_add(*strange[it_index], 0, 1, xx (99 + it_index), 1, 2, 3);
    }
    model := expect_model("two unknown properties", m3d(start, part("MTRL", strange[0]), part("MTRL", strange[1]), part("SHPE", .[1]), part("PROC", .[1]), part("LBLS", .[1]), part("what", .[]), triangle_part(sizes)));
    require(messages.count == 3 && contains(messages[0], "2 materials have an unknown property. The first is the property 99.") && contains(messages[1], "mathematical shapes") && contains(messages[2], "calculated surfaces"), "the messages are %", messages);
    require(model.materials[1].maps[MaterialMapIndex.DIFFUSE].color == RED, "the properties before the unknown one are lost");
    free_model(model);
    forget_messages();

    _, error := model_from(m3d(start));
    require(contains(error, "no mesh"), "a file without faces gives the error \"%\"", error);
    _, error = animations_from(m3d(start, still_part(sizes)));
    require(contains(error, "no bones"), "an animation without bones gives the error \"%\"", error);
    animations:, error = animations_from(m3d(start, bone_part(sizes)));
    require(!error && !animations, "a file without animations gives % and the error \"%\"", animations.count, error);
}

Expected_Picture :: struct {
    name: string;
    colors: [] Color;
    error: string;
}

check_pictures :: () {
    push_allocator(counting);
    save_file_data(in_folder("bark.png"), png(1, GREEN,, allocator = temp));
    bytes := sample(,, allocator = temp);
    file: mrknlib.M3d_File;
    defer mrknlib.close_m3d(*file);
    error := open(*file, bytes, in_folder("flag.m3d"));
    model: Model;
    if !error model, error = mrknlib.m3d_model(*file);
    require(!error, "the sample: %", error);
    pictures := file.pictures;
    require(pictures.count == 2 && pictures[0].name == "weave" && pictures[1].name == "bark", "the pictures are %", pictures);
    for pictures require(it.uses.count == 1 && it.uses[0].material == it_index + 1 && it.uses[0].map == .DIFFUSE, "picture % belongs to %", it_index, it.uses);
    for Expected_Picture.[
        .{"weave", .[RED, GREEN], ""},
        .{"bark", .[GREEN], ""},
        .{"bark.png", .[GREEN], ""},
        .{"gone", .[], "gone"},
        .{"../bark", .[], "outside the folder"},
    ] {
        image:, error = mrknlib.m3d_image(*file, it.name);
        require(ifx it.error then contains(error, it.error) && !image.data else !error, "the picture % gives the error \"%\"", it.name, error);
        for color, x: it.colors require(get_image_color(image, x, 0) == color, "pixel % of % is %", x, it.name, get_image_color(image, x, 0));
        unload_image(image);
    }

    long_name := NewArray(60000, u8,, temp);
    for * long_name it.* = #char "x";
    image:, error = mrknlib.m3d_image(*file, cast(string) long_name);
    require(contains(error, "longer than 1024 bytes") && error.count < 200, "a picture with a name of 60000 letters gives an error with % letters", error.count);

    for Too_Large.[.{4000, 8 << 20, "more than 4 GiB"}, .{23000, mrknlib.MOST_PICTURE_BYTES, "more than 1 GiB"}] {
        save_file_data(in_folder("cloth.png"), png_that_promises(it.side,, temp));
        file.allowance.picture_bytes = it.room;
        largest_request = 0;
        image, error = mrknlib.m3d_image(*file, "cloth");
        require(contains(error, it.error) && !image.data, "a picture that promises % pixels a side gives the error \"%\"", it.side, error);
        require(largest_request < 4 << 20, "a picture that promises % pixels a side asks for % bytes", it.side, largest_request);
    }
    file.allowance.picture_bytes = 0;
    image, error = mrknlib.m3d_image(*file, "weave");
    require(contains(error, "4 GiB") && !image.data, "a picture past the limit gives the error \"%\"", error);
    free_model(model);
}

Too_Large :: struct {
    side: s64;
    room: s64;
    error: string;
}

png_that_promises :: (side: s64) -> [] u8 {
    MOST_BYTES_FROM_ONE :: 1032;
    header := png_with_header(png(1, RED), side, side, 8, 6);
    return joined(header, NewArray(side * side * size_of(Color) / MOST_BYTES_FROM_ONE + side, u8));
}

check_shared_pictures :: () {
    sizes := Sizes.{};
    file: mrknlib.M3d_File;
    defer mrknlib.close_m3d(*file);
    materials: [] u8;
    for string.["cloth", "wood", "wind"] {
        content: [..] u8;
        put_name(*content, it, sizes.name);
        for string.["weave", "gone"] {
            put(*content, u8.[128, 130][it_index]);
            put_name(*content, it, sizes.name);
        }
        materials = joined(materials, part("MTRL", content));
    }
    bytes := m3d(header_part(sizes), color_part(), vertex_part(sizes), materials, triangle_part(sizes), picture_part(sizes));
    model: Model;
    error := open(*file, bytes,, counting);
    if !error model, error = mrknlib.m3d_model(*file,, counting);
    require(!error && file.pictures.count == 2, "three materials with the same two pictures give % pictures and the error \"%\"", file.pictures.count, error);
    for picture, number: file.pictures {
        map := MaterialMapIndex.[.DIFFUSE, .SPECULAR][number];
        require(picture.name == string.["weave", "gone"][number] && picture.uses.count == 3, "picture % is % with % uses", number, picture.name, picture.uses.count);
        for picture.uses require(it.material == it_index + 1 && it.map == map, "use % of % is %", it_index, picture.name, it);
    }
    free_model(model);
}

Damage :: struct {
    part: string;
    place: s64;
    size: s64;
    value: s64;
    in_model: string;
    in_animations: string;
}

LENGTH :: -4;
INFINITY_BITS :: 0x7f80_0000;

DAMAGES :: Damage.[
    .{"3DMO", LENGTH, 4, 0, "promises 0 bytes", "promises 0 bytes"},
    .{"3DMO", LENGTH, 4, 0xffff_ffff, "promises 4294967295 bytes", "promises 4294967295 bytes"},
    .{"HEAD", LENGTH, 4, 7, "part \"HEAD\" promises 7 bytes", "part \"HEAD\" promises 7 bytes"},
    .{"HEAD", LENGTH, 4, 15, "part \"HEAD\" is cut off", "part \"HEAD\" is cut off"},
    .{"HEAD", LENGTH, 4, 0xffff_ffff, "part \"HEAD\" promises", "part \"HEAD\" promises"},
    .{"HEAD", 0, 4, INFINITY_BITS, "scale is not a finite number", "scale is not a finite number"},
    .{"HEAD", 4, 1, 0b0000_1110, "names a size that M3D does not have", "names a size that M3D does not have"},
    .{"HEAD", 4, 1, 0b0011_0010, "names a size that M3D does not have", "names a size that M3D does not have"},
    .{"HEAD", 7, 1, 0b0000_0010, "names a size that M3D does not have", "names a size that M3D does not have"},
    .{"CMAP", LENGTH, 4, 0, "part \"CMAP\" promises 0 bytes", "part \"CMAP\" promises 0 bytes"},
    .{"VRTS", LENGTH, 4, 0x7fff_ffff, "part \"VRTS\" promises", "part \"VRTS\" promises"},
    .{"TMAP", 12, 4, INFINITY_BITS, "texture coordinates 1 are not finite", ""},
    .{"VRTS", 22, 4, INFINITY_BITS, "vertices[1]: Its place is not a finite number", "vertices[1]: Its place is not a finite number"},
    .{"VRTS", 16, 1, 3, "vertices[0]: It uses the color 3, but there are only 3", "vertices[0]: It uses the color 3, but there are only 3"},
    .{"BONE", 0, 1, 3, "bones[2]: It uses the vertex 51, but there are only 9", "bones[2]: It uses the vertex 51, but there are only 9"},
    .{"BONE", 1, 1, 255, "part \"BONE\" is cut off", "part \"BONE\" is cut off"},
    .{"BONE", 1, 1, 6, "part \"BONE\" is cut off", "part \"BONE\" is cut off"},
    .{"BONE", 2, 1, 0, "bones[0]: Its parent 0 does not come before it", "bones[0]: Its parent 0 does not come before it"},
    .{"BONE", 6, 1, 1, "bones[1]: Its parent 1 does not come before it", "bones[1]: Its parent 1 does not come before it"},
    .{"BONE", 3, 1, 250, "bones[0]: One of its names starts at byte 250", "bones[0]: One of its names starts at byte 250"},
    .{"BONE", 4, 1, 9, "bones[0]: It uses the vertex 9, but there are only 9", "bones[0]: It uses the vertex 9, but there are only 9"},
    .{"BONE", 5, 1, 255, "bones[0]: It uses the vertex -1", "bones[0]: It uses the vertex -1"},
    .{"BONE", 12, 1, 2, "skins[0]: It uses the bone 2, but there are only 2", "skins[0]: It uses the bone 2, but there are only 2"},
    .{"BONE", 12, 1, 255, "skins[0]: It uses the bone -1", "skins[0]: It uses the bone -1"},
    .{"MTRL", 0, 1, 250, "One of its names starts at byte 250", ""},
    .{"MTRL", 2, 1, 3, "materials[1]: It uses the color 3", ""},
    .{"MTRL", 12, 4, INFINITY_BITS, "materials[1]: It has a value that is not a finite number", ""},
    .{"MTRL", 54, 1, 250, "materials[1]: One of its names starts at byte 250", ""},
    .{"MTRL", 55, 1, 64, "materials[1]: Its part \"MTRL\" is cut off", ""},
    .{"MESH", 1, 1, 250, "One of its names starts at byte 250", ""},
    .{"MESH", 3, 1, 9, "faces[0]: It uses the vertex 9, but there are only 9", ""},
    .{"MESH", 3, 1, 255, "faces[0]: It uses the vertex -1", ""},
    .{"MESH", 4, 1, 4, "faces[0]: It uses the texture coordinates 4, but there are only 4", ""},
    .{"MESH", 7, 1, 255, "faces[0]: It uses the texture coordinates -1", ""},
    .{"MESH", 5, 1, 9, "faces[0]: It uses the normal 9, but there are only 9", ""},
    .{"MESH", 11, 1, 255, "faces[0]: It uses the normal -1", ""},
    .{"MESH", 2, 1, 0x43, "a face with 4 corners", ""},
    .{"MESH", 35, 1, 0x37, "part \"MESH\" is cut off", ""},
    .{"ACTN", 0, 1, 250, "", "animations[0]: One of its names starts at byte 250"},
    .{"ACTN", 1, 2, 3, "", "animations[0]: keyframes[2]: Its part \"ACTN\" is cut off"},
    .{"ACTN", 3, 4, 0xffff_ffff, "", "animations[0]: Its animations have more than 1,048,576 frames"},
    .{"ACTN", 11, 1, 250, "", "animations[0]: keyframes[0]: Its part \"ACTN\" is cut off"},
    .{"ACTN", 12, 1, 2, "", "animations[0]: keyframes[0]: It uses the bone 2, but there are only 2"},
    .{"ACTN", 12, 1, 255, "", "animations[0]: keyframes[0]: It uses the bone -1"},
    .{"ACTN", 21, 1, 9, "", "animations[0]: keyframes[1]: It uses the vertex 9, but there are only 9"},
    .{"ASET", LENGTH, 4, 8, "promises 436866375 bytes", "promises 436866375 bytes"},
    .{"ASET", 0, 1, 250, "One of its names starts at byte 250", "One of its names starts at byte 250"},
];

VOXEL_DAMAGES :: Damage.[
    .{"VOXT", 0, 1, 3, "It uses the color 3", ""},
    .{"VOXT", 10, 1, 255, "part \"VOXT\" is cut off", ""},
    .{"VOXD", 4, 1, 3, "part \"VOXD\" is cut off", ""},
    .{"VOXD", 9, 1, 0, "part \"VOXD\" is cut off", ""},
    .{"HEAD", 6, 1, 0b1100_0000, "names no size for their numbers", ""},
];

expect_errors :: (name: string, bytes: [] u8, in_model: string, in_animations: string) {
    before := live_allocations;
    largest_request = 0;
    placed := place_before_guard_page(bytes);
    model, model_error := model_from(placed);
    if in_model require(contains(model_error, in_model) && !model.meshes, "%: the model gives the error \"%\" instead of \"%\"", name, model_error, in_model);
    else require(!model_error, "%: the model gives the error \"%\"", name, model_error);
    if !model_error free_model(model);
    animations, error := animations_from(placed);
    if in_animations require(contains(error, in_animations) && !animations, "%: the animations give the error \"%\" instead of \"%\"", name, error, in_animations);
    else require(!error, "%: the animations give the error \"%\"", name, error);
    if !error free_animations(animations);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
    require(largest_request <= 1 << 17, "% allocated % bytes", name, largest_request);
    reset_temporary_storage();
    forget_messages();
}

check_damaged_numbers :: () {
    damage :: (bytes: [] u8, change: Damage) {
        at := find_index_from_left(cast(string) bytes, change.part);
        copy := change.value;
        memcpy(*bytes[at + 8 + change.place], *copy, change.size);
        expect_errors(tprint("% bytes at % of % set to %", change.size, change.place, change.part, change.value), bytes, change.in_model, change.in_animations);
    }
    for DAMAGES damage(sample(), it);
    for VOXEL_DAMAGES damage(voxel_sample(), it);
    text := sample();
    memcpy(text.data, "3dmo".data, 4);
    expect_errors("the text form", text, "text form of M3D", "text form of M3D");
    memcpy(text.data, "3DMF".data, 4);
    expect_errors("another file", text, "not an M3D file", "not an M3D file");
}

check_cut_files :: () {
    for whole: ([] u8).[sample(), packed(sample()), packed(sample(), preview = true), voxel_sample()] {
        kept := NewArray(whole.count, u8, allocator = context.default_allocator);
        defer array_free(kept,, allocator = context.default_allocator);
        memcpy(kept.data, whole.data, whole.count);
        for size: 0..kept.count - 1 {
            cut := array_view(kept, 0, size);
            reason := ifx size < 4 then "not an M3D file" else ifx size < 8 then "cut off inside the header" else "Its header promises";
            expect_errors(tprint("a file cut to % bytes", size), cut, reason, reason);
            if size < 8 continue;
            shorter := NewArray(size, u8, allocator = temp);
            memcpy(shorter.data, kept.data, size);
            memcpy(*shorter[4], *cast(u32) size, 4);
            before := live_allocations;
            model, model_error := model_from(place_before_guard_page(shorter));
            _, error := animations_from(place_before_guard_page(shorter));
            require(model_error && error && !model.meshes, "a file cut to % bytes with the right size gives a model", size);
            require(live_allocations == before, "a file cut to % bytes with the right size left memory behind", size);
            reset_temporary_storage();
        }
    }
}

check_changed_bits :: () {
    samples := ([] u8).[sample(), voxel_sample(), packed(sample(), preview = true)];
    for * samples {
        kept := NewArray(it.count, u8, allocator = context.default_allocator);
        memcpy(kept.data, it.data, it.count);
        it.* = kept;
    }
    accepted, refused: s64;
    before := live_allocations;
    for whole, number: samples for index: 0..whole.count - 1 for bit: 0..7 {
        damaged := place_before_guard_page(whole);
        damaged[index] ^= cast(u8) (1 << bit);
        model, model_error := model_from(damaged);
        for model.meshes {
            require(it.vertices.count == 3 * it.vertex_count && it.normals.count == 3 * it.vertex_count, "byte % of sample % gave a mesh without its vertices", index, number);
            for bone: it.bone_indices require(bone < model.skeleton.bones.count, "byte % of sample % gave a bone past the last one", index, number);
        }
        for model.mesh_material require(it >= 0 && it < model.materials.count, "byte % of sample % gave a material past the last one", index, number);
        if !model_error free_model(model);
        animations, error := animations_from(damaged);
        if !error free_animations(animations);
        if model_error || error refused += 1; else accepted += 1;
        require(live_allocations == before, "sample % with byte % damaged left memory behind", number, index);
        reset_temporary_storage();
        forget_messages();
    }
    print("% changed bits refused, % still a model\n", refused, accepted);
}

check_limits :: () {
    before := live_allocations;
    FRAMES :: 7;
    BONES :: 2;
    STEPS_OF_A_BONE :: 8;
    STEPS_OF_A_LETTER :: 2;
    LETTERS :: "root arm weave wave lift nothing still".count - 6;
    STEPS :: FRAMES * BONES * STEPS_OF_A_BONE + LETTERS * STEPS_OF_A_LETTER;
    for s64.[FRAMES - 1, FRAMES] {
        animations, error := animations_from(sample(), .{frames = it});
        require(ifx it < FRAMES then contains(error, "1,048,576 frames") else !error, "room for % frames gives the error \"%\"", it, error);
        free_animations(animations);
    }
    for s64.[STEPS - 1, STEPS] {
        animations, error := animations_from(sample(), .{steps = it});
        require(ifx it < STEPS then contains(error, "134,217,728 steps") else !error, "% steps give the error \"%\"", it, error);
        free_animations(animations);
    }
    CELLS :: 6;
    STEPS_OF_VOXELS :: CELLS + "woodwoodbark".count * STEPS_OF_A_LETTER;
    for s64.[STEPS_OF_VOXELS - 1, STEPS_OF_VOXELS] {
        model, error := model_from(voxel_sample(), .{steps = it});
        require(ifx it < STEPS_OF_VOXELS then contains(error, "134,217,728 steps") else !error, "% steps give the error \"%\" for voxels", it, error);
        if !error free_model(model);
    }

    sizes := Sizes.{block = 4};
    start := joined(header_part(sizes), color_part(), vertex_part(sizes), voxel_types_part(sizes));
    for size: ([3] s64).[.[0xffff_ffff, 0xffff_ffff, 0xffff_ffff], .[1 << 20, 1 << 20, 1 << 24], .[1024, 1024, 127]] {
        cost := cost_so_far();
        _, error := model_from(m3d(start, block_part(sizes, .[0, 0, 0], size, .{128, .[0]})));
        whole := size[0] == 1024;
        require(contains(error, ifx whole then "part \"VOXD\" is cut off" else "134,217,728 steps"), "a block of % voxels gives the error \"%\"", size, error);
        expect_small_cost(tprint("a block of % voxels", size), cost);
    }
    for side: 0..2 {
        empty := s64.[0xffff_ffff, 0xffff_ffff, 0xffff_ffff];
        empty[side] = 0;
        cost := cost_so_far();
        model, error := model_from(m3d(start, block_part(sizes, .[9, 9, 9], empty), block_part(sizes, .[0, 0, 0], .[1, 1, 1], .{1, .[0]})));
        require(!error, "a block of % voxels gives the error \"%\"", empty, error);
        require(model.meshes[0].triangle_count == 12, "a voxel beside an empty block has % triangles", model.meshes[0].triangle_count);
        free_model(model);
        expect_small_cost(tprint("a block of % voxels", empty), cost);
    }

    ROOM_FOR_MESHES :: 1 << 14;
    for s64.[ROOM_FOR_MESHES - 400, ROOM_FOR_MESHES] {
        turns: [..] u8;
        for 1..it {
            put_material(*turns, .{}, ifx it & 1 then "wood" else "");
            put_face(*turns, .{}, 0, .{vertex = 0}, .{vertex = 1}, .{vertex = 2});
        }
        cost := cost_so_far();
        model, error := model_from(m3d(header_part(.{}), color_part(), vertex_part(.{}), wood_part(.{}), part("MESH", turns)));
        fits := it < ROOM_FOR_MESHES;
        require(ifx fits then !error && model.meshes.count == it else contains(error, "1 GiB"), "% changes of the material give % meshes and the error \"%\"", it, model.meshes.count, error);
        if !error free_model(model);
        expect_small_cost(tprint("% changes of the material", it), cost);
    }

    long_name := NewArray(60000, u8);
    for * long_name it.* = #char "x";
    faces := NewArray(3 * 50000, u8);
    for * faces it.* = ifx it_index % 3 == 1 then 1 else 0;
    wide := Sizes.{name = 2};
    header := joined(cast([] u8) "HEAD", as_bytes(u32.[xx (16 + 1 + long_name.count + 1)]), array_view(header_part(wide), 8, 8), u8.[0], long_name, u8.[0]);
    cost := cost_so_far();
    _, error := model_from(m3d(header, vertex_part(.{color = 0, skin = 0}), part("MESH", faces)));
    require(contains(error, "134,217,728 steps"), "a name of 60000 bytes that is used 50000 times gives the error \"%\"", error);
    expect_small_cost("a name of 60000 bytes that is used 50000 times", cost);
    forget_messages();
    material := part("MTRL", .[1, 0]);
    crowd, _ := model_from(m3d(header, vertex_part(wide), material, material, triangle_part(wide)));
    require(messages.count == 1 && messages[0].count < 300, "two materials with a name of 60000 bytes give % messages, the first with % letters", messages.count, messages[0].count);
    free_model(crowd);

    zeros := NewArray(64 << 20, u8);
    bomb := part("3DMO", Deflate.deflate(zeros, .ZLIB));
    cost = cost_so_far();
    _, error = model_from(bomb, .{bytes = 1 << 20});
    require(contains(error, "compressed content is damaged"), "% bytes that unpack to 64 MiB give the error \"%\"", bomb.count, error);
    expect_small_cost("a file that unpacks to 64 MiB where 1 MiB is allowed", cost);

    ROOM_FOR_SMALL_THINGS :: 1 << 18;
    room := 64;
    limited := true;
    while limited {
        requested := requested_bytes;
        model, model_error := model_from(packed(sample()), .{bytes = room});
        for_model := requested_bytes - requested;
        animations, error := animations_from(voxel_sample(), .{bytes = room});
        for string.[model_error, error] require(!it || contains(it, "1 GiB") || contains(it, "compressed content"), "room for % bytes gives the error \"%\"", room, it);
        require(for_model < room + ROOM_FOR_SMALL_THINGS, "% bytes were requested where % are allowed", for_model, room);
        limited = !!model_error;
        if !model_error free_model(model);
        free_animations(animations);
        require(live_allocations == before, "room for % bytes leaves % allocations", room, live_allocations - before);
        room += 16;
        reset_temporary_storage();
        forget_messages();
    }
    require(room > 4096, "% bytes are enough for the sample", room);
}

write_samples :: (folder: string) {
    write :: (folder: string, name: string, bytes: [] u8) {
        ok, error := save_file_data(tprint("%/%.m3d", folder, name), bytes);
        require(ok, "%", error);
    }
    for coordinate: s64.[1, 2, 4, 8] {
        index := min(coordinate, 4);
        sizes := Sizes.{coordinate, index, index, index, index, index, coordinate, index, index, index, min(index, 2)};
        write(folder, tprint("flag-%", 8 * coordinate), ifx coordinate == 2 || coordinate == 8 then packed(sample(sizes), preview = coordinate == 8) else sample(sizes));
        write(folder, tprint("voxels-%", 8 * coordinate), voxel_sample(sizes));
    }
    ok, error := save_file_data(tprint("%/bark.png", folder), png(2, RED, GREEN, GREEN, RED));
    require(ok, "%", error);
}

main :: () {
    heap := context.default_allocator;
    counting = .{count_allocations, *heap};
    context.allocator = temp;
    forget_messages();
    set_trace_log_callback(keep_message);
    args := get_command_line_arguments();
    if args.count > 1 {
        write_samples(args[1]);
        return;
    }

    check_every_size();
    check_fractions();
    check_many_vertices();
    check_turn_below_a_turn();
    check_transparent_colors();
    check_scale();
    check_skins();
    check_many_bones();
    check_voxels();
    check_cut_blocks();
    check_left_out_parts();
    check_shared_pictures();
    make_folder("mrknlib-m3d");
    check_pictures();
    remove_folder();
    before_exit = () {};
    check_damaged_numbers();
    check_cut_files();
    check_changed_bits();
    check_limits();
    require(!live_allocations, "% allocations are left", live_allocations);
    print("PASS M3D models\n");
}
